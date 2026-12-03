//
//  generateNeighborIndex.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

import Foundation

/// Finds a position in a destination list that places an item as close as possible to its
/// neighbors in a source ordering. Expands outward from the item's source position, placing it
/// below the nearest upper neighbor or above the nearest lower neighbor found in the destination.
func generateNeighborIndex<ID: Equatable>(
    near id: ID,
    /// The source ordering. Should contain the item.
    in sourceSortedIds: [ID],
    /// The index of an ID in the destination list, or nil when it isn't there.
    destinationIndex: (ID) -> Int?
) -> /// Nil when the item isn't in the source, or none of its neighbors are in the destination.
    Int?
{
    guard let sourceIndex = sourceSortedIds.firstIndex(of: id) else {
        return nil
    }

    for distance in 1..<max(sourceSortedIds.count, 1) {
        // Place below the upper neighbor.
        let upperIndex = sourceIndex - distance
        if upperIndex >= 0,
            let index = destinationIndex(sourceSortedIds[upperIndex])
        {
            return index + 1
        }

        // Place above the lower neighbor.
        let lowerIndex = sourceIndex + distance
        if lowerIndex < sourceSortedIds.count,
            let index = destinationIndex(sourceSortedIds[lowerIndex])
        {
            return index
        }
    }

    return nil
}
