//
//  UpcomingTrips.swift
//  Planner
//
//  Created by Alex Green on 5/18/26.
//

import SwiftData
import SwiftUI

struct UpcomingTripsView: View {
    @Binding var tripSheetContext: TripSheetContext?
    @Binding var expandedTripIds: Set<PersistentIdentifier>
    let tripsContext: TripsContext
    let settings: Settings
    let namespace: Namespace.ID

    // MARK: - Body

    var body: some View {
        ForEach(
            Array(tripsContext.sortedTripYears.enumerated()),
            id: \.element
        ) {
            index,
            year in
            Section {
                ForEach(tripsContext.sortedTripsByYear[year]!, id: \.id) {
                    trip in
                    TripPreviewView(
                        trip: trip,
                        expandedTripIds: $expandedTripIds,
                        settings: settings,
                        namespace: namespace,
                        openEditSheet: {
                            tripSheetContext = TripSheetContext(
                                trip: trip
                            )
                        }
                    )
                }
            } header: {
                if index != 0 {
                    YearSectionHeader(year)
                        .padding([.horizontal, .bottom])
                }
            }
            .listRowInsets(EdgeInsets())
            .discreetListItem()
        }
    }
}
