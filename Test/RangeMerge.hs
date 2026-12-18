{-# OPTIONS_GHC -fno-warn-orphans #-}
-- This is only okay in test classes

module Test.RangeMerge
   ( rangeMergeTestCases
   ) where

import Test.Framework (Test, testGroup)
import Test.QuickCheck
import Test.Framework.Providers.QuickCheck2

import Control.Monad (liftM, replicateM)
import Data.List (sortBy)
import Data.Maybe (fromMaybe)
import System.Random

import Data.Range.Data
import Data.Range.RangeInternal
import Data.Range.Util (compareLower)
import Data.List (subsequences)
import qualified Data.Range.Algebra as Alg
import qualified Data.Ranges as R

instance (Num a, Integral a, Ord a, Random a) => Arbitrary (RangeMerge a) where
   shrink = fmap (foldr unionRangeMerges emptyRangeMerge) . init . subsequences . unmergeRM

   arbitrary = do
      upperBound <- maybeNumber
      possibleSpanStart <- arbitrarySizedIntegral
      spans <- generateSpanList (fromMaybe possibleSpanStart upperBound)
      lowerBound <- oneof
         [ fmap Just $ fmap ((+) $ maxMaybe (fmap (boundValue . snd) $ lastMaybe spans) $ maxMaybe upperBound possibleSpanStart) $ choose (2, 100)
         , return Nothing
         ]
      return RM
         { largestUpperBound = fmap (\x -> Bound x Inclusive) $ upperBound
         , largestLowerBound = fmap (\x -> Bound x Inclusive) $ lowerBound
         , spanRanges = spans
         }
      where
         maybeNumber = oneof [liftM Just arbitrarySizedIntegral, return Nothing]

         maybeBound = do
            isInclusive <- arbitrary
            return (if isInclusive then Inclusive else Exclusive)

         lastMaybe :: [a] -> Maybe a
         lastMaybe [] = Nothing
         lastMaybe xs = Just . last $ xs

         maxMaybe :: Ord a => Maybe a -> a -> a
         maxMaybe Nothing x = x
         maxMaybe (Just y) x = max x y

         generateSpanList :: (Num a, Ord a, Random a) => a -> Gen [(Bound a, Bound a)]
         generateSpanList start = do
            count <- choose (0, 10)
            helper count start
            where
               helper :: (Num a, Ord a, Random a) => Integer -> a -> Gen [(Bound a, Bound a)]
               helper 0 _ = return []
               helper x hStart = do
                  first <- fmap (+hStart) $ choose (2, 100)
                  firstBound <- maybeBound
                  second <- fmap (+first) $ choose (2, 100)
                  secondBound <- maybeBound
                  remainder <- helper (x - 1) second
                  return $ (Bound first firstBound, Bound second secondBound) : remainder

prop_export_load_is_identity :: RangeMerge Integer -> Bool
prop_export_load_is_identity x = loadRanges (exportRangeMerge x) == x

prop_load_infinite_absorbs_undefined_tail :: Bool
prop_load_infinite_absorbs_undefined_tail =
   loadRanges (InfiniteRange : (undefined :: [Range Integer])) == IRM

prop_load_infinite_absorbs_undefined_tail_after_pair :: Bool
prop_load_infinite_absorbs_undefined_tail_after_pair =
   loadRanges (SingletonRange 1 : SingletonRange 2 : InfiniteRange : (undefined :: [Range Integer])) == IRM

prop_load_infinite_absorbs_undefined_tail_after_spans :: Bool
prop_load_infinite_absorbs_undefined_tail_after_spans =
   loadRanges
      ( SpanRange (Bound 1 Inclusive) (Bound 3 Exclusive)
      : SpanRange (Bound 4 Inclusive) (Bound 8 Inclusive)
      : InfiniteRange
      : (undefined :: [Range Integer])
      ) == IRM

prop_load_undefined_singleton_then_infinite_absorbs_tail :: Bool
prop_load_undefined_singleton_then_infinite_absorbs_tail =
   loadRanges (SingletonRange (undefined :: Integer) : InfiniteRange : undefined) == IRM

prop_load_infinite_absorbs_finite_tail :: Bool
prop_load_infinite_absorbs_finite_tail =
   loadRanges [InfiniteRange, SingletonRange (1 :: Integer)] == IRM

prop_load_infinite_absorbs_infinite_tail :: Property
prop_load_infinite_absorbs_infinite_tail = within 1000000 $
   loadRanges (InfiniteRange : repeat (SingletonRange (1 :: Integer))) == IRM

test_loadRM :: Test
test_loadRM = testGroup "loadRanges function"
   [ testProperty "loading export results in identity" prop_export_load_is_identity
   , testProperty "infinite range absorbs an undefined tail" prop_load_infinite_absorbs_undefined_tail
   , testProperty "infinite range absorbs an undefined tail after a pair" prop_load_infinite_absorbs_undefined_tail_after_pair
   , testProperty "infinite range absorbs an undefined tail after ordered spans" prop_load_infinite_absorbs_undefined_tail_after_spans
   , testProperty "undefined singleton before infinite still absorbs tail" prop_load_undefined_singleton_then_infinite_absorbs_tail
   , testProperty "infinite range absorbs a finite tail" prop_load_infinite_absorbs_finite_tail
   , testProperty "infinite range absorbs an infinite tail" prop_load_infinite_absorbs_infinite_tail
   ]

referenceLoadRanges :: Ord a => [Range a] -> RangeMerge a
referenceLoadRanges ranges = case ranges of
   InfiniteRange:_ -> IRM
   _ -> unionRangeMerges emptyRangeMerge (go (map storeRange ranges))
   where
      go [] = emptyRangeMerge
      go (IRM:_) = IRM
      go [r] = r
      go rs = go (pairs rs)

      pairs (IRM:_) = [IRM]
      pairs (a:b:rs) = unionRangeMerges a b : pairs rs
      pairs rs = rs

prop_ordered_loader_matches_balanced_reference :: Bool
prop_ordered_loader_matches_balanced_reference = all agrees cases
   where
      cases =
         [ [ SpanRange (Bound 1 Inclusive) (Bound 4 Exclusive)
           , SpanRange (Bound 4 Inclusive) (Bound 7 Inclusive)
           , SingletonRange 8
           ]
         , [ SpanRange (Bound 1 Exclusive) (Bound 5 Exclusive)
           , SpanRange (Bound 5 Exclusive) (Bound 9 Inclusive)
           ]
         , [ SpanRange (Bound 1 Inclusive) (Bound 4 Inclusive)
           , SpanRange (Bound 1 Exclusive) (Bound 10 Exclusive)
           , SpanRange (Bound 1 Inclusive) (Bound 2 Inclusive)
           ]
         , [ SpanRange (Bound 9 Inclusive) (Bound 3 Exclusive)
           , SpanRange (Bound 4 Exclusive) (Bound 4 Exclusive)
           , SpanRange (Bound 5 Inclusive) (Bound 8 Inclusive)
           ]
         , [ SingletonRange 1
           , SpanRange (Bound 2 Exclusive) (Bound 2 Inclusive)
           , SpanRange (Bound 3 Inclusive) (Bound 6 Exclusive)
           ]
         , [ SpanRange (Bound 1 Inclusive) (Bound 10 Inclusive)
           , SpanRange (Bound 2 Inclusive) (Bound 3 Inclusive)
           , SingletonRange 0
           ]
         , [ UpperBoundRange (Bound 2 Exclusive)
           , SpanRange (Bound 4 Inclusive) (Bound 8 Inclusive)
           , LowerBoundRange (Bound 10 Exclusive)
           ]
         ] :: [[Range Integer]]
      agrees ranges = loadRanges ranges == referenceLoadRanges ranges

prop_equal_endpoint_inclusivity_matches_exact_internal_output :: Bool
prop_equal_endpoint_inclusivity_matches_exact_internal_output = all agrees
   [ (lowerType, upperType)
   | lowerType <- [Inclusive, Exclusive]
   , upperType <- [Inclusive, Exclusive]
   ]
   where
      agrees (lowerType, upperType) =
         let actual = loadRanges
               [SpanRange (Bound (5 :: Integer) lowerType) (Bound 5 upperType)]
             expected = case (lowerType, upperType) of
               (Exclusive, Exclusive) -> RM Nothing Nothing []
               _ -> RM Nothing Nothing [(Bound 5 Inclusive, Bound 5 Inclusive)]
         in actual == expected

test_ordered_loader :: Test
test_ordered_loader = testGroup "ordered range loader"
   [ testProperty "ordered sweep matches balanced merge semantics" prop_ordered_loader_matches_balanced_reference
   , testProperty "generated ordered finite ranges match balanced merge" prop_generated_ordered_loader_matches_balanced_reference
   , testProperty "equal endpoint inclusivity has exact normalized output" prop_equal_endpoint_inclusivity_matches_exact_internal_output
   ]

genOrderedFiniteRanges :: Gen [Range Integer]
genOrderedFiniteRanges = do
   count <- choose (0, 30) :: Gen Int
   ranges <- replicateM count genFiniteRange
   return $ sortBy compareRangeLower ranges
   where
      genFiniteRange = frequency
         [ (2, SingletonRange <$> choose (-20, 20))
         , (8, do
               first <- choose (-20, 20)
               width <- choose (-3, 8)
               firstType <- elements [Inclusive, Exclusive]
               secondType <- elements [Inclusive, Exclusive]
               return $ SpanRange (Bound first firstType) (Bound (first + width) secondType)
           )
         ]

      lowerForOrdering range = case storeRange range of
         RM _ _ ((lower, _):_) -> Just lower
         _ -> Nothing

      compareRangeLower a b = case (lowerForOrdering a, lowerForOrdering b) of
         (Just x, Just y) -> compareLower x y
         (Nothing, Nothing) -> EQ
         (Nothing, _) -> LT
         (_, Nothing) -> GT

prop_generated_ordered_loader_matches_balanced_reference :: Property
prop_generated_ordered_loader_matches_balanced_reference =
   forAll genOrderedFiniteRanges $ \ranges ->
      loadRanges ranges === referenceLoadRanges ranges

prop_invert_twice_is_identity :: RangeMerge Integer -> Bool
prop_invert_twice_is_identity x = (invertRM . invertRM $ x) == x

test_invertRM :: Test
test_invertRM = testGroup "invertRM function"
   [ testProperty "inverting twice results in identity" prop_invert_twice_is_identity
   ]

prop_union_with_empty_is_self :: RangeMerge Integer -> Bool
prop_union_with_empty_is_self rm = (rm `unionRangeMerges` emptyRangeMerge) == rm

prop_union_with_infinite_is_infinite :: RangeMerge Integer -> Bool
prop_union_with_infinite_is_infinite rm = (rm `unionRangeMerges` IRM) == IRM

test_unionRM :: Test
test_unionRM = testGroup "unionRangeMerges function"
   [ testProperty "Union with empty is self" prop_union_with_empty_is_self
   , testProperty "Union with infinite is infinite" prop_union_with_infinite_is_infinite
   ]

prop_intersection_with_empty_is_empty :: RangeMerge Integer -> Bool
prop_intersection_with_empty_is_empty rm =
   (rm `intersectionRangeMerges` emptyRangeMerge) == emptyRangeMerge

prop_intersection_with_infinite_is_self :: RangeMerge Integer -> Bool
prop_intersection_with_infinite_is_self rm =
   (rm `intersectionRangeMerges` IRM) == rm

test_intersectionRM :: Test
test_intersectionRM = testGroup "intersectionRangeMerges function"
   [ testProperty "Intersection with empty is empty" prop_intersection_with_empty_is_empty
   , testProperty "Intersection with infinite is self" prop_intersection_with_infinite_is_self
   ]

-- Focused checks for the public RangeMerge-to-Ranges construction path.
-- Compare values and all three cached queries against the prior list
-- normalization route, including inputs whose raw spelling is tricky.
legacyUnion :: R.Ranges Integer -> R.Ranges Integer -> R.Ranges Integer
legacyUnion a b = R.mergeRanges (R.unRanges a ++ R.unRanges b)

prop_union_direct_matches_normalization :: Bool
prop_union_direct_matches_normalization = all agrees cases
   where
      reversed = SpanRange (Bound 9 Inclusive) (Bound 3 Exclusive)
      empty = SpanRange (Bound 4 Exclusive) (Bound 4 Exclusive)
      cases =
         [ (1 R.+=* 5, 5 R.+=+ 9) :: (R.Ranges Integer, R.Ranges Integer) -- mixed inclusivity at a shared endpoint
         , (R.ubi 2, 5 R.+=+ 9) -- finite spans with a semi-infinite tail
         , (R.lbe 2, R.ube 8) -- opposite semi-infinite bounds
         , (R.inf, 3 R.+=* 7) -- infinite absorption
         , (R.mergeRanges [reversed, empty], R.mergeRanges [SingletonRange 6])
         ]

      agrees (a, b) =
         let actual = R.union a b
             expected = legacyUnion a b
             points = [-12 .. 12]
         in R.unRanges actual == R.unRanges expected
            && all (\x -> R.inRanges actual x == R.inRanges expected x) points
            && all (\x -> R.aboveRanges actual x == R.aboveRanges expected x) points
            && all (\x -> R.belowRanges actual x == R.belowRanges expected x) points

prop_mergeRanges_direct_construction_matches_legacy :: Bool
prop_mergeRanges_direct_construction_matches_legacy = all agrees cases
   where
      reversed = SpanRange (Bound 9 Inclusive) (Bound 3 Exclusive)
      empty = SpanRange (Bound 4 Exclusive) (Bound 4 Exclusive)
      cases =
         [ [reversed, empty]
         , [SpanRange (Bound 1 Inclusive) (Bound 5 Exclusive), SpanRange (Bound 5 Inclusive) (Bound 9 Inclusive)]
         , [UpperBoundRange (Bound 2 Exclusive), SpanRange (Bound 5 Exclusive) (Bound 8 Inclusive), LowerBoundRange (Bound 10 Exclusive)]
         , [InfiniteRange, SingletonRange 6]
         ] :: [[Range Integer]]

      agrees raw =
         let actual = R.mergeRanges raw
             legacyCanonical = Alg.eval $ Alg.union (Alg.const []) (Alg.const raw)
             points = [-12 .. 12]
         in R.unRanges actual == legacyCanonical
            && all (\x -> R.inRanges actual x == any (\r -> R.inRange r x) legacyCanonical) points
            && all (\x -> R.aboveRanges actual x == all (\r -> R.aboveRange r x) legacyCanonical) points
            && all (\x -> R.belowRanges actual x == all (\r -> R.belowRange r x) legacyCanonical) points

prop_semigroup_union_matches_function :: Bool
prop_semigroup_union_matches_function = all agrees cases
   where
      cases =
         [ (1 R.+=* 5, 5 R.+=+ 9) :: (R.Ranges Integer, R.Ranges Integer)
         , (R.ubi 2, 5 R.+=+ 9)
         , (R.lbe 2, R.ube 8)
         , (R.inf, 3 R.+=* 7)
         ]
      agrees (a, b) = (a <> b) == R.union a b

prop_intersection_and_difference_keep_normalized_results :: Bool
prop_intersection_and_difference_keep_normalized_results = all agrees cases
   where
      cases =
         [ (1 R.+=* 5, 5 R.+=+ 9) :: (R.Ranges Integer, R.Ranges Integer)
         , (R.ubi 2, 5 R.+=+ 9)
         , (R.lbe 2, R.ube 8)
         , (R.inf, 3 R.+=* 7)
         ]
      agrees (a, b) =
         let aRanges = R.unRanges a
             bRanges = R.unRanges b
             expectedIntersection = R.mergeRanges $ Alg.eval $
               Alg.intersection (Alg.const aRanges) (Alg.const bRanges)
             expectedDifference = R.mergeRanges $ Alg.eval $
               Alg.difference (Alg.const aRanges) (Alg.const bRanges)
         in R.intersection a b == expectedIntersection
            && R.difference a b == expectedDifference

test_ranges_direct_construction :: Test
test_ranges_direct_construction = testGroup "direct RangeMerge construction"
   [ testProperty "mergeRanges matches legacy normalization and cached queries" prop_mergeRanges_direct_construction_matches_legacy
   , testProperty "union matches legacy normalization and cached queries" prop_union_direct_matches_normalization
   , testProperty "Semigroup union agrees with union" prop_semigroup_union_matches_function
   , testProperty "intersection and difference retain normalized output" prop_intersection_and_difference_keep_normalized_results
   ]

legacyInvert :: R.Ranges Integer -> R.Ranges Integer
legacyInvert ranges = R.mergeRanges $ Alg.eval $
   Alg.invert (Alg.const (R.unRanges ranges))

legacyJoin :: R.Ranges Integer -> R.Ranges Integer
legacyJoin ranges = R.mergeRanges $
   exportRangeMerge (joinRM (loadRanges (R.unRanges ranges)))

prop_direct_invert_matches_legacy :: Bool
prop_direct_invert_matches_legacy = all agrees cases
   where
      exclusiveTouch = R.mergeRanges
         [ SpanRange (Bound 1 Inclusive) (Bound 3 Exclusive)
         , SpanRange (Bound 3 Exclusive) (Bound 5 Inclusive)
         ]
      updated = (mempty :: R.Ranges Integer)
         { R.unRanges =
            [ SpanRange (Bound 1 Inclusive) (Bound 2 Inclusive)
            , SpanRange (Bound 5 Inclusive) (Bound 6 Inclusive)
            ]
         }
      cases =
         [ exclusiveTouch
         , R.mergeRanges
            [ SpanRange (Bound 1 Exclusive) (Bound 2 Inclusive)
            , SpanRange (Bound 5 Exclusive) (Bound 7 Exclusive)
            ]
         , (mempty :: R.Ranges Integer)
         , R.inf
         , R.ubi 1 <> R.lbi 5
         , updated
         ] :: [R.Ranges Integer]
      agrees input =
         let actual = R.invert input
             expected = legacyInvert input
             points = [-10 .. 10]
             exactTouchComplement =
               [ UpperBoundRange (Bound 1 Exclusive)
               , SingletonRange 3
               , LowerBoundRange (Bound 5 Exclusive)
               ]
         in R.unRanges actual == R.unRanges expected
            && all (\x -> R.inRanges actual x == R.inRanges expected x) points
            && all (\x -> R.aboveRanges actual x == R.aboveRanges expected x) points
            && all (\x -> R.belowRanges actual x == R.belowRanges expected x) points
            && (input /= exclusiveTouch || R.unRanges actual == exactTouchComplement)

prop_direct_join_matches_legacy_and_orders_gaps :: Property
prop_direct_join_matches_legacy_and_orders_gaps = conjoin (map agrees cases)
   where
      adjacent = R.mergeRanges
         [ SpanRange (Bound 0 Inclusive) (Bound 1 Inclusive)
         , SpanRange (Bound 2 Inclusive) (Bound 3 Inclusive)
         , SpanRange (Bound 4 Inclusive) (Bound 5 Inclusive)
         ]
      gapped = R.mergeRanges
         [ SpanRange (Bound 1 Inclusive) (Bound 2 Inclusive)
         , SpanRange (Bound 5 Inclusive) (Bound 6 Inclusive)
         , SpanRange (Bound 9 Inclusive) (Bound 10 Inclusive)
         ]
      updated = (mempty :: R.Ranges Integer)
         { R.unRanges =
            [ SpanRange (Bound 9 Inclusive) (Bound 10 Inclusive)
            , SpanRange (Bound 1 Inclusive) (Bound 2 Inclusive)
            ]
         }
      cases = [adjacent, gapped, (mempty :: R.Ranges Integer), R.ubi 1 <> R.lbi 5, updated]
      agrees input =
         let actual = R.joinRanges input
             expected = legacyJoin input
             valid =
               R.unRanges actual == R.unRanges expected
               && all (\x -> R.inRanges actual x == R.inRanges expected x) [-10 .. 20]
               && (input /= adjacent || R.unRanges actual ==
                    [SpanRange (Bound 0 Inclusive) (Bound 5 Inclusive)])
               && (input /= gapped || R.unRanges actual ==
                    [ SpanRange (Bound 1 Inclusive) (Bound 2 Inclusive)
                    , SpanRange (Bound 5 Inclusive) (Bound 6 Inclusive)
                    , SpanRange (Bound 9 Inclusive) (Bound 10 Inclusive)
                    ])
         in counterexample (show (input, actual, expected)) valid

test_direct_invert_join :: Test
test_direct_invert_join = testGroup "direct inversion and finite join"
   [ testProperty "finite inversion preserves complement inclusivity and fallbacks" prop_direct_invert_matches_legacy
   , testProperty "finite join preserves adjacency and ascending gapped spans" prop_direct_join_matches_legacy_and_orders_gaps
   ]

prop_demorgans_law_one :: (RangeMerge Integer, RangeMerge Integer) -> Bool
prop_demorgans_law_one (a, b) =
   (invertRM (a `unionRangeMerges` b)) == ((invertRM a) `intersectionRangeMerges` (invertRM b))

prop_demorgans_law_two :: (RangeMerge Integer, RangeMerge Integer) -> Bool
prop_demorgans_law_two (a, b) =
   (invertRM (a `intersectionRangeMerges` b)) == ((invertRM a) `unionRangeMerges` (invertRM b))

test_complex_laws :: Test
test_complex_laws = testGroup "complex set theory rules"
   [ testProperty "DeMorgan Part 1: not (a or b) == (not a) and (not b)" (verboseShrinking (withMaxSuccess 10000 prop_demorgans_law_one))
   , testProperty "DeMorgan Part 2: not (a and b) == (not a) or (not b)" (verboseShrinking (withMaxSuccess 10000 prop_demorgans_law_two))
   ]

rangeMergeTestCases :: [Test]
rangeMergeTestCases =
   [ test_loadRM
   , test_ordered_loader
   , test_invertRM
   , test_unionRM
   , test_intersectionRM
   , test_ranges_direct_construction
   , test_direct_invert_join
   , test_complex_laws
   ]
