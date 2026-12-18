{-# LANGUAGE Safe #-}
{-# LANGUAGE BangPatterns #-}

module Data.Range.RangeInternal where

import Data.Maybe (catMaybes)
import qualified Data.Map.Strict as Map

import Data.Range.Data
import Data.Range.Spans
import Data.Range.Util

import Control.Monad (guard)

{-
 - The following assumptions must be maintained at the beginning of these internal
 - functions so that we can reason about what we are given.
 -
 - RangeMerge assumptions:
 - * The span ranges will never overlap the bounds.
 - * The span ranges are always sorted in ascending order by the first element.
 - * The lower and upper bounds never overlap in such a way to make it an infinite range.
 -}
data RangeMerge a = RM
   { largestLowerBound :: Maybe (Bound a)
   , largestUpperBound :: Maybe (Bound a)
   , spanRanges :: [(Bound a, Bound a)]
   }
   | IRM
   deriving (Show, Eq)

emptyRangeMerge :: RangeMerge a
emptyRangeMerge = RM Nothing Nothing []

storeRange :: (Ord a) => Range a -> RangeMerge a
storeRange InfiniteRange = IRM
storeRange (LowerBoundRange lower) =
   RM { largestLowerBound = Just lower, largestUpperBound = Nothing, spanRanges = [] }
storeRange (UpperBoundRange upper) =
   RM { largestLowerBound = Nothing, largestUpperBound = Just upper, spanRanges = [] }
storeRange (SpanRange x@(Bound xValue xType) y@(Bound yValue yType))
   | xValue == yValue && pointJoinType xType yType == Separate = emptyRangeMerge
   | otherwise =
      RM { largestLowerBound = Nothing, largestUpperBound = Nothing
         , spanRanges = [(minBounds x y, maxBounds x y)] }
storeRange (SingletonRange x) =
   RM { largestLowerBound = Nothing, largestUpperBound = Nothing
      , spanRanges = [(Bound x Inclusive, Bound x Inclusive)] }

storeRanges :: (Ord a) => RangeMerge a -> [Range a] -> RangeMerge a
storeRanges start ranges = case ranges of
   InfiniteRange:_ -> IRM
   _ -> case start of
      RM Nothing Nothing [] -> case orderedSpans ranges of
         Just spans -> RM Nothing Nothing spans
         Nothing -> reduce start ranges
      _ -> reduce start ranges
  where
   reduce :: (Ord a) => RangeMerge a -> [Range a] -> RangeMerge a
   reduce start' ranges' = unionRangeMerges start' (go (map storeRange ranges'))

   -- Normalize and coalesce ordered finite inputs in one sweep. Keep the
   -- previous input lower bound separate from the pending coalesced span so
   -- an absorbed input cannot conceal a later out-of-order span.
   orderedSpans :: (Ord a) => [Range a] -> Maybe [(Bound a, Bound a)]
   orderedSpans = goOrdered Nothing Nothing Nothing []

   goOrdered
      :: (Ord a)
      => Maybe (Bound a)
      -> Maybe (Bound a)
      -> Maybe (Bound a)
      -> [(Bound a, Bound a)]
      -> [Range a]
      -> Maybe [(Bound a, Bound a)]
   goOrdered _ pendingLower pendingUpper acc [] =
      Just (reverse (finishPending pendingLower pendingUpper acc))
   goOrdered previous pendingLower pendingUpper acc (r:rs) = case r of
      SingletonRange x ->
         let point = Bound x Inclusive
         in addOrderedSpan previous pendingLower pendingUpper acc point point rs
      SpanRange (Bound x xType) (Bound y yType) -> case compare x y of
         LT -> addOrderedSpan previous pendingLower pendingUpper acc
            (Bound x xType) (Bound y yType) rs
         GT -> addOrderedSpan previous pendingLower pendingUpper acc
            (Bound y yType) (Bound x xType) rs
         EQ -> case (xType, yType) of
            (Exclusive, Exclusive) -> goOrdered previous pendingLower pendingUpper acc rs
            _ -> let point = Bound x Inclusive
                 in addOrderedSpan previous pendingLower pendingUpper acc point point rs
      _ -> Nothing

   finishPending :: Maybe (Bound a) -> Maybe (Bound a) -> [(Bound a, Bound a)] -> [(Bound a, Bound a)]
   finishPending (Just lower) (Just upper) acc = (lower, upper) : acc
   finishPending _ _ acc = acc

   addOrderedSpan
      :: (Ord a)
      => Maybe (Bound a)
      -> Maybe (Bound a)
      -> Maybe (Bound a)
      -> [(Bound a, Bound a)]
      -> Bound a
      -> Bound a
      -> [Range a]
      -> Maybe [(Bound a, Bound a)]
   addOrderedSpan previous pendingLower pendingUpper acc lower upper remaining
      | maybe False (\p -> compareLower p lower == GT) previous = Nothing
      | otherwise = case (pendingLower, pendingUpper) of
         (Nothing, Nothing) -> goOrdered (Just lower) (Just lower) (Just upper) acc remaining
         (Just currentLower, Just currentUpper) ->
            case compareUpperToLower currentUpper lower of
               LT -> goOrdered (Just lower) (Just lower) (Just upper)
                  ((currentLower, currentUpper):acc) remaining
               _ ->
                  let mergedUpper = case compareHigher currentUpper upper of
                        GT -> currentUpper
                        _ -> upper
                  in goOrdered (Just lower) (Just currentLower) (Just mergedUpper) acc remaining
         _ -> Nothing

   go :: (Ord a) => [RangeMerge a] -> RangeMerge a
   go [] = emptyRangeMerge
   go (IRM:_) = IRM
   go [r] = r
   go rs = go (pairs rs)

   pairs :: (Ord a) => [RangeMerge a] -> [RangeMerge a]
   pairs (IRM:_) = [IRM]
   pairs (a:b:rs) = unionRangeMerges a b : pairs rs
   pairs rs = rs

loadRanges :: (Ord a) => [Range a] -> RangeMerge a
loadRanges = storeRanges emptyRangeMerge
{-# INLINE[0] loadRanges #-}

exportRangeMerge :: (Eq a) => RangeMerge a -> [Range a]
exportRangeMerge IRM = [InfiniteRange]
exportRangeMerge (RM lb up spans) = putUpperBound up ++ putSpans spans ++ putLowerBound lb
   where
      putLowerBound :: Maybe (Bound a) -> [Range a]
      putLowerBound = maybe [] (return . LowerBoundRange)
      putUpperBound :: Maybe (Bound a) -> [Range a]
      putUpperBound = maybe [] (return . UpperBoundRange)
      putSpans = map simplifySpan

      simplifySpan (x@(Bound xv xType), y@(Bound _ yType)) = if (x == y) && (pointJoinType xType yType /= Separate)
         then SingletonRange xv
         else SpanRange x y


intersectSpansRM :: (Ord a) => RangeMerge a -> RangeMerge a -> RangeMerge a
intersectSpansRM one two = RM Nothing Nothing newSpans
   where
      newSpans = intersectSpans (spanRanges one) (spanRanges two)

intersectWith :: (Ord a) => (Bound a -> (Bound a, Bound a) -> Maybe (Bound a, Bound a)) -> Maybe (Bound a) -> [(Bound a, Bound a)] -> [(Bound a, Bound a)]
intersectWith _ Nothing _ = []
intersectWith fix (Just lower) xs = catMaybes $ fmap (fix lower) xs

fixLower :: (Ord a) => Bound a -> (Bound a, Bound a) -> Maybe (Bound a, Bound a)
fixLower lower@(Bound lowerValue _) (x, y@(Bound yValue _)) = do
   guard (lowerValue <= yValue)
   return (maxBoundsIntersection lower x, y)

fixUpper :: (Ord a) => Bound a -> (Bound a, Bound a) -> Maybe (Bound a, Bound a)
fixUpper upper@(Bound upperValue _) (x@(Bound xValue _), y) = do
   guard (xValue <= upperValue)
   return (x, minBoundsIntersection y upper)

intersectionRangeMerges :: (Ord a) => RangeMerge a -> RangeMerge a -> RangeMerge a
intersectionRangeMerges IRM two = two
intersectionRangeMerges one IRM = one
intersectionRangeMerges one two = RM
   { largestLowerBound = newLowerBound
   , largestUpperBound = newUpperBound
   , spanRanges = unionSpans sortedResults
   }
   where
      lowerOneSpans = intersectWith fixLower (largestLowerBound one) (spanRanges two)
      lowerTwoSpans = intersectWith fixLower (largestLowerBound two) (spanRanges one)
      upperOneSpans = intersectWith fixUpper (largestUpperBound one) (spanRanges two)
      upperTwoSpans = intersectWith fixUpper (largestUpperBound two) (spanRanges one)
      intersectedSpans = intersectSpans (spanRanges one) (spanRanges two)

      sortedResults = removeEmptySpans $ foldr1 insertionSortSpans
         [ lowerOneSpans
         , lowerTwoSpans
         , upperOneSpans
         , upperTwoSpans
         , intersectedSpans
         , calculateBoundOverlap one two
         ]

      newLowerBound = calculateNewBound largestLowerBound maxBoundsIntersection one two
      newUpperBound = calculateNewBound largestUpperBound minBoundsIntersection one two

      calculateNewBound
         :: (Ord a)
         => (RangeMerge a -> Maybe (Bound a))
         -> (Bound a -> Bound a -> Bound a)
         -> RangeMerge a -> RangeMerge a -> Maybe (Bound a)
      calculateNewBound ext comp one' two' = case (ext one', ext two') of
         (Just x, Just y) -> Just $ comp x y
         (_, Nothing) -> Nothing
         (Nothing, _) -> Nothing

calculateBoundOverlap :: (Ord a) => RangeMerge a -> RangeMerge a -> [(Bound a, Bound a)]
calculateBoundOverlap one two = catMaybes [oneWay, secondWay]
   where
      oneWay = do
         x <- largestLowerBound one
         y <- largestUpperBound two
         guard (compareLower y x /= LT)
         return (x, y)

      secondWay = do
         x <- largestLowerBound two
         y <- largestUpperBound one
         guard (compareLower y x /= LT)
         return (x, y)

unionRangeMerges :: (Ord a) => RangeMerge a -> RangeMerge a -> RangeMerge a
unionRangeMerges IRM _ = IRM
unionRangeMerges _ IRM = IRM
unionRangeMerges one two = infiniteCheck filterTwo
   where
      filterOne = foldr filterLowerBound boundedRM (unionSpans sortedSpans)
      filterTwo = case filterOne of
         IRM -> IRM
         rm  -> foldr filterUpperBound (rm { spanRanges = [] }) (spanRanges rm)

      infiniteCheck :: (Ord a) => RangeMerge a -> RangeMerge a
      infiniteCheck IRM = IRM
      infiniteCheck rm@(RM (Just lower) (Just upper) _) = if compareUpperToLower upper lower /= LT
         then IRM
         else rm
      infiniteCheck rm = rm

      newLowerBound = calculateNewBound largestLowerBound minBounds one two
      newUpperBound = calculateNewBound largestUpperBound maxBounds one two

      sortedSpans = insertionSortSpans (spanRanges one) (spanRanges two)

      boundedRM = RM
         { largestLowerBound = newLowerBound
         , largestUpperBound = newUpperBound
         , spanRanges = []
         }

      calculateNewBound
         :: (Ord a)
         => (RangeMerge a -> Maybe (Bound a))
         -> (Bound a -> Bound a -> Bound a)
         -> RangeMerge a -> RangeMerge a -> Maybe (Bound a)
      calculateNewBound ext comp one' two' = case (ext one', ext two') of
         (Just x, Just y) -> Just $ comp x y
         (z, Nothing) -> z
         (Nothing, z) -> z

filterLowerBound :: (Ord a) => (Bound a, Bound a) -> RangeMerge a -> RangeMerge a
filterLowerBound _ IRM = IRM
filterLowerBound a rm@(RM Nothing _ _) = rm { spanRanges = a : spanRanges rm }
filterLowerBound s@(lower, _) rm@(RM (Just lowestBound) _ _) =
   case boundCmp lowestBound s of
      GT -> rm { spanRanges = s : spanRanges rm }
      LT -> rm
      EQ -> rm { largestLowerBound = Just $ minBounds lowestBound lower }

filterUpperBound :: (Ord a) => (Bound a, Bound a) -> RangeMerge a -> RangeMerge a
filterUpperBound _ IRM = IRM
filterUpperBound a rm@(RM _ Nothing _) = rm { spanRanges = a : spanRanges rm }
filterUpperBound s@(_, upper) rm@(RM _ (Just upperBound) _) =
   case boundCmp upperBound s of
      LT -> rm { spanRanges = s : spanRanges rm }
      GT -> rm
      EQ -> rm { largestUpperBound = Just $ maxBounds upperBound upper }

invertRM :: (Ord a) => RangeMerge a -> RangeMerge a
invertRM IRM = emptyRangeMerge
invertRM (RM Nothing Nothing []) = IRM
invertRM (RM (Just lower) Nothing []) = RM Nothing (Just . invertBound $ lower) []
invertRM (RM Nothing (Just upper) []) = RM (Just . invertBound $ upper) Nothing []
invertRM (RM (Just lower) (Just upper) []) = RM Nothing Nothing [(invertBound upper, invertBound lower)]
invertRM (RM lb ub spans@(firstSpan : _)) = RM
   { largestUpperBound = newUpperBound
   , largestLowerBound = newLowerBound
   , spanRanges = upperSpan ++ betweenSpans ++ lowerSpan
   }
   where
      newUpperValue = invertBound . fst $ firstSpan
      newLowerValue = invertBound . snd . last $ spans

      newUpperBound = case ub of
         Just _ -> Nothing
         Nothing -> Just newUpperValue

      newLowerBound = case lb of
         Just _ -> Nothing
         Nothing -> Just newLowerValue

      upperSpan = case ub of
         Nothing -> []
         Just upper -> [(invertBound upper, newUpperValue)]
      lowerSpan = case lb of
         Nothing -> []
         Just lower -> [(newLowerValue, invertBound lower)]

      betweenSpans = invertSpans spans

joinRM :: (Eq a, Enum a) => RangeMerge a -> RangeMerge a
joinRM o@(RM _ _ []) = o
joinRM rm = RM lower higher spansAfterHigher
   where
      joinedSpans = joinSpans . spanRanges $ rm

      (lower, spansAfterLower) =
         case (largestLowerBound rm, reverse joinedSpans) of
            o@(Just l, ((xl, xh) : xs)) ->
               if (succ . highestValueInUpperBound $ xh) == lowestValueInLowerBound l
                  then (Just xl, reverse xs)
                  else o
            x -> x

      (higher, spansAfterHigher) =
         case (largestUpperBound rm, spansAfterLower) of
            o@(Just h, ((xl, xh) : xs)) ->
               if highestValueInUpperBound h == (pred . lowestValueInLowerBound $ xl)
                  then (Just xh, xs)
                  else o
            x -> x

updateBound :: Bound a -> a -> Bound a
updateBound (Bound _ aType) b = Bound b aType

unmergeRM :: RangeMerge a -> [RangeMerge a]
unmergeRM IRM = [IRM]
unmergeRM (RM lower upper spans) =
   (maybe [] (\x -> [RM Nothing (Just x) []]) upper) ++
   fmap (\x -> RM Nothing Nothing [x]) spans ++
   (maybe [] (\x -> [RM (Just x) Nothing []]) lower)

-- | Pre-build a 'Data.Map'-backed lookup structure from a canonical span list,
-- returning an O(log n) membership predicate. Build the map once; apply the
-- returned function for every subsequent query.
-- Precondition: spans are sorted and non-overlapping (canonical form).
buildSpanQuery :: Ord a
               => Maybe (Bound a)       -- ^ largest lower bound (semi-infinite tail)
               -> Maybe (Bound a)       -- ^ largest upper bound (semi-infinite tail)
               -> [(Bound a, Bound a)]  -- ^ canonical finite spans
               -> (a -> Bool)
buildSpanQuery lb ub spans =
  let !m = Map.fromList spans
  in \val ->
       let v = Bound val Inclusive
       in maybe False (\b -> Overlap == againstUpperBound v b) ub
          || maybe False (\b -> Overlap == againstLowerBound v b) lb
          || case Map.lookupLE v m of
               Nothing       -> False
               Just (lo, hi) -> Overlap == boundIsBetween v (lo, hi)
