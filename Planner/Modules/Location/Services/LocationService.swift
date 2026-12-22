//
//  LocationService.swift
//  Planner
//
//  Created by Alex Green on 1/2/26.
//

import Combine
import MapKit
import SwiftUI

@MainActor
final class LocationService:
    NSObject,
    ObservableObject,
    CLLocationManagerDelegate
{
    override init() {
        super.init()

        manager.delegate = self

        // Only the city is used (coordinates are rounded to ~1km), and a coarse fix arrives much
        // sooner than a precise one.
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    deinit {
        refreshTask?.cancel()
        retryTask?.cancel()
    }

    /// How many times a failed location request is retried before waiting for the next refresh.
    private let MAX_RETRIES = 4

    private let manager = CLLocationManager()

    private var refreshTask: Task<Void, Never>?

    private var retryTask: Task<Void, Never>?

    private var retryCount = 0

    @AppStorage("deviceLocationName") private var deviceLocationName: String = ""
    @AppStorage("deviceLocationTimeZoneId") private var deviceLocationTimeZoneId: String =
        ""

    @Published private(set) var hasAccess: Bool? = nil

    var locationManager: CLLocationManager {
        manager
    }

    var validDeviceLocationName: String {
        guard deviceLocationTimeZoneId == TimeZone.current.identifier else {
            return ""
        }

        return deviceLocationName
    }

    func loadDeviceLocation() {
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            loadDeviceLocation()
            scheduleRefresh()
            hasAccess = true
            break
        case .notDetermined:
            hasAccess = nil
            break
        case .denied, .restricted:
            refreshTask?.cancel()
            hasAccess = false
            break
        @unknown default:
            break
        }
    }

    func locationManager(
        _: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard let latest = locations.last else { return }

        retryCount = 0

        let roundedCoordinate = CLLocationCoordinate2D(
            latitude: latest.coordinate.latitude.roundDecimals(to: 2),
            longitude: latest.coordinate.longitude.roundDecimals(to: 2)
        )

        let roundedLocation = CLLocation(
            coordinate: roundedCoordinate,
            altitude: latest.altitude,
            horizontalAccuracy: latest.horizontalAccuracy,
            verticalAccuracy: latest.verticalAccuracy,
            timestamp: latest.timestamp
        )

        Task {
            await findDeviceLocationName(
                clLocation: roundedLocation
            )
        }
    }

    func locationManager(
        _: CLLocationManager,
        didFailWithError error: Error
    ) {
        print("ERROR LocationService:", error)

        // A request can time out without a fix (indoors, or right after access is granted).
        // Retry with a growing delay, so the current location still loads soon after.
        guard
            (error as? CLError)?.code != .denied,
            retryCount < MAX_RETRIES
        else {
            return
        }

        retryCount += 1

        let delay = Double(retryCount) * 3

        retryTask?.cancel()
        retryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }

            self?.loadDeviceLocation()
        }
    }

    // MARK: - Helpers

    /// Runs every 10 minutes. Replaces any loop already running, since authorization can be
    /// reported more than once.
    private func scheduleRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(600))
                loadDeviceLocation()
            }
        }
    }

    private func findDeviceLocationName(
        clLocation: CLLocation
    ) async {
        if let request = MKReverseGeocodingRequest(location: clLocation) {
            do {
                let mapItems = try await request.mapItems
                if let item = mapItems.first,
                    let addressInfo = item.addressRepresentations,
                    let city = addressInfo.cityWithContext?.nilIfEmpty
                        ?? addressInfo.cityName,
                   let timeZoneId = item.timeZone?.identifier
                {
                    // Note: `@AppStorage` doesn't publish from an `ObservableObject`, so announce
                    // the change. Otherwise open views, like the location form, never see the name.
                    objectWillChange.send()

                    withAnimation {
                        deviceLocationName = city
                        deviceLocationTimeZoneId = timeZoneId
                    }
                }
            } catch {
                print("ERROR LocationService findDeviceLocationName:", error)
            }
        }
    }
}
