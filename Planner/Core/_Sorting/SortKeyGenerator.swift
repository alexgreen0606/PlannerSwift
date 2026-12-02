//
//  SortKeyGenerator.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

/// The range a list's sort keys live in, and how they're spaced.
struct SortKeySpace {
    /// Neighbors closer than this trigger normalization of the whole list.
    static let DEFAULT_MINIMUM_GAP: Double = 0.0001

    /// Every key is placed above this bound.
    let lowerBound: Double
    /// Every key is placed below this bound. Nil when the space is unbounded above.
    let upperBound: Double?
    /// The gap between consecutive keys when appending to, or normalizing, an unbounded space.
    let spacing: Double
    let minimumGap: Double

    /// A finite space (ex: the seconds of a day). Keys are spread evenly across it.
    static func bounded(
        _ lowerBound: Double,
        _ upperBound: Double,
        minimumGap: Double = DEFAULT_MINIMUM_GAP
    ) -> SortKeySpace {
        SortKeySpace(
            lowerBound: lowerBound,
            upperBound: upperBound,
            spacing: 0,
            minimumGap: minimumGap
        )
    }

    /// An open-ended space (ex: a checklist). Appended keys step up by `spacing`.
    static func unbounded(
        from lowerBound: Double,
        spacing: Double,
        minimumGap: Double = DEFAULT_MINIMUM_GAP
    ) -> SortKeySpace {
        SortKeySpace(
            lowerBound: lowerBound,
            upperBound: nil,
            spacing: spacing,
            minimumGap: minimumGap
        )
    }
}

/// Generates sort keys that place elements between their neighbors in a sorted list.
///
/// New keys evenly divide the gap at the insertion index. When that gap is too small, every element in
/// the list is re-spaced first, so neighbors are only rewritten when necessary.
enum SortKeyGenerator {
    /// Returns `count` ascending keys for elements inserted together at `index`.
    @MainActor
    static func keys<Element>(
        count: Int,
        at index: Int,
        /// Should not contain the elements being placed (a single moved element is fine).
        in sortedElements: [Element],
        space: SortKeySpace,
        getKey: @MainActor (Element) -> Double,
        setKey: @MainActor (Element, Double) -> Void
    ) -> [Double] {
        guard count > 0 else { return [] }

        let index = min(max(index, 0), sortedElements.count)
        let isAppending = index == sortedElements.count

        if isAppending, space.upperBound == nil {
            // Step past the last element (or start fresh in an empty list).
            let base = sortedElements.last.map(getKey) ?? space.lowerBound
            return (1...count).map { base + space.spacing * Double($0) }
        }

        func bounds() -> (lower: Double, upper: Double) {
            let lower = index == 0 ? space.lowerBound : getKey(sortedElements[index - 1])
            let upper =
                isAppending
                // Note: Only a bounded space reaches here when appending.
                ? space.upperBound ?? lower
                : getKey(sortedElements[index])
            return (lower, upper)
        }

        var (lower, upper) = bounds()
        var interval = (upper - lower) / Double(count + 1)

        if interval < space.minimumGap {
            normalize(sortedElements, space: space, setKey: setKey)

            (lower, upper) = bounds()
            interval = (upper - lower) / Double(count + 1)
        }

        return (1...count).map { lower + interval * Double($0) }
    }

    // MARK: - Helpers

    /// Re-spaces every element evenly, preserving their order.
    @MainActor
    private static func normalize<Element>(
        _ sortedElements: [Element],
        space: SortKeySpace,
        setKey: @MainActor (Element, Double) -> Void
    ) {
        let increment =
            space.upperBound.map {
                ($0 - space.lowerBound) / Double(sortedElements.count + 1)
            } ?? space.spacing

        for (i, element) in sortedElements.enumerated() {
            setKey(element, space.lowerBound + increment * Double(i + 1))
        }
    }
}
