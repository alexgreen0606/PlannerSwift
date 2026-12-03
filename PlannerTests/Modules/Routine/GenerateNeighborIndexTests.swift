//
//  GenerateNeighborIndexTests.swift
//  PlannerTests
//

import Testing

@testable import Planner

/// Covers the outward neighbor search shared by routine event occurrence placement (planners)
/// and series placement (other weekdays' routines). The integration paths are covered in `RoutineTests`.
@Suite("generateNeighborIndex")
struct GenerateNeighborIndexTests {

    /// Places `id` from the source ordering into the destination list.
    func index(of id: String, from source: [String], into destination: [String]) -> Int? {
        generateNeighborIndex(near: id, in: source) { destination.firstIndex(of: $0) }
    }

    // MARK: - Neighbors Found

    @Test("An item is placed below its upper neighbor")
    func belowUpperNeighbor() {
        #expect(index(of: "X", from: ["A", "X", "B"], into: ["Z", "A", "B"]) == 2)
    }

    @Test("The first item is placed above its lower neighbor")
    func firstItemAboveLowerNeighbor() {
        #expect(index(of: "X", from: ["X", "A"], into: ["Z", "A"]) == 1)
    }

    @Test("The last item is placed below its upper neighbor")
    func lastItemBelowUpperNeighbor() {
        #expect(index(of: "X", from: ["A", "X"], into: ["A", "Z"]) == 1)
    }

    @Test("At equal distance, the upper neighbor wins")
    func upperWinsTies() {
        // A and B are both one away. B sits far from A in the destination.
        #expect(index(of: "X", from: ["A", "X", "B"], into: ["B", "Z", "A"]) == 3)
    }

    @Test("A closer lower neighbor beats a farther upper neighbor")
    func closerLowerBeatsFartherUpper() {
        // M (upper, distance 1) is missing. B (lower, distance 1) beats A (upper, distance 2).
        #expect(index(of: "X", from: ["A", "M", "X", "B"], into: ["A", "Z", "B"]) == 2)
    }

    @Test("Neighbors missing from the destination are skipped until one is found")
    func skipsMissingNeighbors() {
        #expect(index(of: "X", from: ["A", "M1", "X", "M2", "M3"], into: ["Z", "A"]) == 2)
        #expect(index(of: "X", from: ["M1", "X", "M2", "M3", "B"], into: ["B", "Z"]) == 0)
    }

    @Test("The destination index is used, not the source index")
    func usesDestinationIndex() {
        #expect(index(of: "X", from: ["A", "X"], into: ["Z1", "Z2", "Z3", "A", "Z4"]) == 4)
    }

    // MARK: - No Neighbor Found

    @Test("Nil when the item isn't in the source ordering")
    func nilWhenNotInSource() {
        #expect(index(of: "X", from: ["A", "B"], into: ["A", "B"]) == nil)
    }

    @Test("Nil when the item has no neighbors")
    func nilWhenAlone() {
        #expect(index(of: "X", from: ["X"], into: ["A"]) == nil)
        #expect(index(of: "X", from: ["X"], into: []) == nil)
    }

    @Test("Nil when none of the item's neighbors are in the destination")
    func nilWhenNoNeighborsInDestination() {
        #expect(index(of: "X", from: ["A", "X", "B"], into: ["Z"]) == nil)
        #expect(index(of: "X", from: ["A", "X", "B"], into: []) == nil)
    }

    @Test("An item never matches itself in the destination")
    func ignoresSelf() {
        #expect(index(of: "X", from: ["X"], into: ["X"]) == nil)
    }
}
