//
//  SortKeyGeneratorTests.swift
//  PlannerTests
//

import Testing

@testable import Planner

/// Covers the unbounded key space used by checklists.
/// The bounded (day) space is covered through `SortDateGeneratorTests`.
@MainActor
@Suite("SortKeyGenerator")
struct SortKeyGeneratorTests {

    final class FakeElement {
        var key: Double
        var setCount = 0

        init(_ key: Double) {
            self.key = key
        }
    }

    let space = SortKeySpace.unbounded(from: 0, spacing: 512)

    func generate(count: Int = 1, at index: Int, in elements: [FakeElement]) -> [Double] {
        SortKeyGenerator.keys(
            count: count,
            at: index,
            in: elements,
            space: space,
            getKey: { $0.key },
            setKey: { element, key in
                element.key = key
                element.setCount += 1
            }
        )
    }

    @Test("An empty list starts at one spacing above the lower bound")
    func emptyList() {
        #expect(generate(count: 2, at: 0, in: []) == [512, 1024])
    }

    @Test("Appending steps past the last element by the spacing, without touching neighbors")
    func append() {
        let elements = [FakeElement(512), FakeElement(4096)]
        #expect(generate(count: 2, at: 2, in: elements) == [4608, 5120])
        #expect(elements.allSatisfy { $0.setCount == 0 })
    }

    @Test("Inserting at the top lands between the lower bound and the first element")
    func insertAtTop() {
        #expect(generate(at: 0, in: [FakeElement(512)]) == [256])
    }

    @Test("Bulk insertion between two elements evenly divides their gap")
    func bulkBetween() {
        let elements = [FakeElement(512), FakeElement(1024)]
        #expect(generate(count: 3, at: 1, in: elements) == [640, 768, 896])
    }

    @Test("A gap below the minimum re-spaces every element by the spacing")
    func normalizes() {
        let elements = [FakeElement(100), FakeElement(100.00005), FakeElement(300)]

        let result = generate(at: 1, in: elements)

        #expect(elements.map(\.key) == [512, 1024, 1536])
        #expect(result == [768])
    }

    @Test("A count of zero returns no keys")
    func zeroCount() {
        #expect(generate(count: 0, at: 0, in: [FakeElement(512)]).isEmpty)
    }
}
