//
//  PlannerItemID.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import Foundation

/// A stable identity for any row rendered in a planner list.
enum PlannerItemID: Hashable {
    case plannerEvent(UUID)
    case ekEvent(EkEventIdentity)
    case routineEvent(seriesId: UUID, originDatestamp: String)
}
