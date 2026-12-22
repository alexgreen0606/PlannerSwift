//
//  DemoDataSeeder.swift
//  Planner
//
//  Seeds rich demo data for App Store screenshots and the onboarding demo videos.
//  DEBUG only. Runs when the app launches with the `-seedDemoData` argument (plus an optional `-demoScene <name>`).
//

#if DEBUG

import Contacts
import CoreLocation
import EventKit
import Foundation
import SwiftData
import SwiftDate
import SwiftUI

nonisolated enum DemoData {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-seedDemoData")
            || ProcessInfo.processInfo.arguments.contains("-demoMode")
    }

    static var shouldSeed: Bool {
        ProcessInfo.processInfo.arguments.contains("-seedDemoData")
    }

    /// Hides the status bar, so recorded demo videos show the app right up to the top edge.
    static var hidesStatusBar: Bool {
        ProcessInfo.processInfo.arguments.contains("-hideStatusBar")
    }

    /// Which data set to seed. Pass `-demoScene <name>` alongside `-seedDemoData`.
    /// Note: The non-full scenes seed only what their onboarding demo video needs.
    enum Scene: String {
        case full
        case calendar
        case contacts
        case location
    }

    static var scene: Scene {
        let args = ProcessInfo.processInfo.arguments
        guard
            let index = args.firstIndex(of: "-demoScene"),
            index + 1 < args.count
        else { return .full }
        return Scene(rawValue: args[index + 1]) ?? .full
    }

    /// Slows the demo's scripted animations by this factor. Pass `-demoTimeScale <n>`.
    /// Note: Recording slowed down and speeding the video back up keeps it smooth, since the
    /// simulator recorder drops frames.
    static var timeScale: Double {
        let args = ProcessInfo.processInfo.arguments
        guard
            let index = args.firstIndex(of: "-demoTimeScale"),
            index + 1 < args.count,
            let value = Double(args[index + 1]),
            value > 0
        else { return 1 }
        return value
    }

    /// The calendar demo video shows only the calendar and its month header, without the toolbar buttons.
    static var hidesToolbar: Bool {
        scene == .calendar
    }

    /// The contacts and location demo videos show only their chip, centered on an empty screen.
    static var showsChipStage: Bool {
        scene == .contacts || scene == .location
    }

    static let home = (
        name: "Austin", subtitle: "Texas, United States",
        lat: 30.2672, lon: -97.7431, tz: "America/Chicago"
    )
    static let aspen = (
        name: "Aspen", subtitle: "Colorado, United States",
        lat: 39.1911, lon: -106.8175, tz: "America/Denver"
    )
    static let chicago = (
        name: "Chicago", subtitle: "Illinois, United States",
        lat: 41.8781, lon: -87.6298, tz: "America/Chicago"
    )
    static let tokyo = (
        name: "Tokyo", subtitle: "Japan",
        lat: 35.6762, lon: 139.6503, tz: "Asia/Tokyo"
    )
    static let madison = (
        name: "Madison", subtitle: "Wisconsin, United States",
        lat: 43.0731, lon: -89.4012, tz: "America/Chicago"
    )
}

// MARK: - Seeder

@MainActor
enum DemoDataSeeder {

    private static let calendarSpecs: [(title: String, hex: String, icon: String)] = [
        ("Work", "#0A84FF", "briefcase.fill"),
        ("Personal", "#BF5AF2", "person.fill"),
        ("Fitness", "#40CBE0", "figure.run"),
        ("Family", "#FF9F0A", "house.fill"),
        ("Social", "#FF375F", "party.popper.fill"),
        ("Finance", "#30D158", "dollarsign"),
        ("Holidays", "#5E5CE6", "globe.americas.fill"),
    ]

    static func seed(context: ModelContext) {
        let scene = DemoData.scene
        print("DEMO: Seeding demo data (\(scene.rawValue))…")

        wipe(context: context)

        let region = Region(
            calendar: Calendar.current,
            zone: TimeZone(identifier: DemoData.home.tz)!,
            locale: Locale.current
        )
        let today = DateInRegion(Date(), region: region).dateAtStartOf(.day)

        // MARK: Settings

        let settings = Settings()
        let homeLocation = makeLocation(DemoData.home)
        context.insert(homeLocation)
        settings.homeLocation = homeLocation
        context.insert(settings)

        // MARK: Calendar Events

        let store = EKEventStore()
        let calendars = seedCalendars(store: store, settings: settings)

        removeSampleContacts()
        restoreStashedBirthday()
        applyContactPhotoIfRequested()

        // MARK: Scenes

        if scene != .full {
            seedScene(scene, context: context, store: store, calendars: calendars,
                      settings: settings, today: today)
            return
        }

        // Today's birthday is Emma's, the same contact the onboarding videos show.
        moveBirthdayToToday(today: today)

        let birthdayCalendars = store.calendars(for: .event).filter { $0.type == .birthday }
        let birthdays = store.events(matching: store.predicateForEvents(
            withStart: today.date, end: (today + 40.days).date, calendars: birthdayCalendars
        ))
        for e in birthdays {
            print("DEMO birthday: \(e.title ?? "") \(String(describing: e.startDate)) contact=\(e.birthdayContactIdentifier ?? "nil")")
        }

        // MARK: Builder

        let builder = DemoBuilder(
            context: context,
            store: store,
            calendars: calendars,
            today: today
        )

        seedRoutines(builder)
        seedTrips(builder)
        seedDays(builder)
        seedMonth(builder)
        seedChecklists(context: context)

        builder.finalize()

        do {
            try context.save()
            try store.commit()
            print("DEMO: Done.")
        } catch {
            print("DEMO ERROR: \(error)")
        }
    }

    // MARK: - Contacts

    /// Deletes the simulator's built-in sample contacts (they have no photo).
    private static func removeSampleContacts() {
        let contactStore = CNContactStore()
        guard let contacts = try? contactStore.unifiedContacts(
            matching: NSPredicate(value: true),
            keysToFetch: [CNContactThumbnailImageDataKey] as [CNKeyDescriptor]
        ) else { return }

        let request = CNSaveRequest()
        var count = 0
        for contact in contacts where contact.thumbnailImageData == nil {
            if let mutable = contact.mutableCopy() as? CNMutableContact {
                request.delete(mutable)
                count += 1
            }
        }
        guard count > 0 else { return }
        do {
            try contactStore.execute(request)
            print("DEMO: Removed \(count) sample contacts.")
        } catch {
            print("DEMO ERROR removing contacts: \(error)")
        }
    }

    // MARK: - Onboarding Video Scenes

    private static func seedScene(
        _ scene: DemoData.Scene,
        context: ModelContext,
        store: EKEventStore,
        calendars: [String: EKCalendar],
        settings: Settings,
        today: DateInRegion
    ) {
        let builder = DemoBuilder(
            context: context,
            store: store,
            calendars: calendars,
            today: today
        )

        // The calendar video opens on the calendar page, and the others open Today from the list.
        // Note: The calendar video hides the toolbar, so its mode toggle can't be tapped.
        UserDefaults.standard.set(
            scene == .calendar ? "calendar" : "list",
            forKey: "plannerTabMode"
        )

        switch scene {
        case .calendar:
            // Calendar events only: no planner events, routines, trips or birthdays.
            hideBirthdayCalendars(store: store, settings: settings)
            seedCalendarScene(builder)
        case .contacts:
            // Today holds a single birthday and nothing else.
            moveBirthdayToToday(today: today)
        case .location:
            // Today is empty, and its planner location is Madison.
            hideBirthdayCalendars(store: store, settings: settings)
            let madison = makeLocation(DemoData.madison)
            context.insert(madison)
            builder.planner(0).location = madison
        case .full:
            break
        }

        builder.finalize()

        do {
            try context.save()
            try store.commit()
            print("DEMO: Done.")
        } catch {
            print("DEMO ERROR: \(error)")
        }
    }

    private static func hideBirthdayCalendars(store: EKEventStore, settings: Settings) {
        for calendar in store.calendars(for: .event) where calendar.type == .birthday {
            settings.hiddenCalendarIds.insert(calendar.calendarIdentifier)
        }
    }

    /// Fills this month and next with calendar events for the scrolling calendar demo.
    private static func seedCalendarScene(_ b: DemoBuilder) {
        let thisMonth = b.today.dateAtStartOf(.month)
        let nextMonth = (b.today + 1.months).dateAtStartOf(.month)

        typealias Spec = (day: Int, title: String, calendar: String, start: (Int, Int)?)

        let thisMonthSpecs: [Spec] = [
            (1, "Climbing gym", "Fitness", (18, 0)),
            (3, "Book club", "Social", (19, 0)),
            (5, "Brunch with Ava", "Social", (11, 0)),
            (7, "Payday", "Finance", nil),
            (7, "v4.0 launch review", "Work", (10, 30)),
            (7, "Hot yoga", "Fitness", (17, 30)),
            (8, "Farmers market", "Personal", (9, 0)),
            (9, "Call Mom", "Family", (10, 0)),
            (10, "Sprint planning", "Work", (10, 0)),
            (11, "Holiday party", "Work", (18, 30)),
            (12, "Spin class", "Fitness", (18, 0)),
            (14, "Dentist", "Personal", (15, 0)),
            (15, "Ski lesson", "Fitness", (10, 0)),
            (16, "Concert", "Social", (20, 0)),
            (18, "Sprint demo", "Work", (15, 0)),
            (19, "Gingerbread night", "Family", (18, 30)),
            (21, "Rent due", "Finance", nil),
            (22, "Flight to Chicago", "Personal", (9, 0)),
            (24, "Christmas Eve", "Holidays", nil),
            (25, "Christmas Day", "Holidays", nil),
            (25, "Christmas dinner", "Family", (17, 0)),
            (27, "Flight home", "Personal", (13, 0)),
            (29, "Hot yoga", "Fitness", (17, 30)),
            (31, "New Year's Eve", "Holidays", nil),
            (31, "NYE party", "Social", (21, 0)),
        ]

        let nextMonthSpecs: [Spec] = [
            (1, "New Year's Day", "Holidays", nil),
            (3, "Long run", "Fitness", (8, 0)),
            (5, "Q1 kickoff", "Work", (9, 30)),
            (7, "Payday", "Finance", nil),
            (8, "Dinner with Marcus", "Social", (19, 30)),
            (10, "Call Mom", "Family", (10, 0)),
            (12, "1:1 with Priya", "Work", (11, 0)),
            (14, "Spin class", "Fitness", (18, 0)),
            (16, "Game night", "Social", (19, 0)),
            (18, "Haircut", "Personal", (12, 0)),
            (20, "Design review", "Work", (14, 0)),
            (21, "Pay credit card", "Finance", nil),
            (23, "Brunch with Jake", "Social", (11, 0)),
            (25, "Hot yoga", "Fitness", (17, 30)),
            (27, "Sprint demo", "Work", (15, 0)),
            (29, "Date night", "Social", (19, 30)),
            (31, "Climbing gym", "Fitness", (18, 0)),
        ]

        for (month, specs) in [(thisMonth, thisMonthSpecs), (nextMonth, nextMonthSpecs)] {
            for spec in specs where spec.day <= month.monthDays {
                let date = month + (spec.day - 1).days
                let offset = Int((date.date.timeIntervalSince(b.today.date) / 86_400).rounded())
                if let start = spec.start {
                    b.ek(spec.title, calendar: spec.calendar, day: offset, start: start, minutes: 60)
                } else {
                    b.allDay(spec.title, calendar: spec.calendar, day: offset)
                }
            }
        }
    }

    // MARK: - Birthday Stash

    /// Holds a contact's real birthday while the contacts scene moves it to today.
    private static let birthdayStashKey = "demoBirthdayStash"

    /// Fictional details added to the contact while the contacts scene runs, so its card is long
    /// enough to scroll. They're matched by value and removed when the birthday is restored.
    private static let demoPhone = CNPhoneNumber(stringValue: "(608) 555-0142")
    private static let demoEmail = "emma.walsh@example.com" as NSString
    private static let demoAddress: CNPostalAddress = {
        let address = CNMutablePostalAddress()
        address.street = "123 State St"
        address.city = "Madison"
        address.state = "WI"
        address.postalCode = "53703"
        return address
    }()

    private static let contactDetailKeys = [
        CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactPostalAddressesKey,
    ] as [CNKeyDescriptor]

    /// Moves the first photographed contact's birthday to today, stashing the original.
    private static func moveBirthdayToToday(today: DateInRegion) {
        let contactStore = CNContactStore()
        let keys = [
            CNContactBirthdayKey, CNContactThumbnailImageDataKey,
            CNContactGivenNameKey, CNContactFamilyNameKey,
        ] as [CNKeyDescriptor] + contactDetailKeys

        guard
            let contact = (try? contactStore.unifiedContacts(
                matching: NSPredicate(value: true), keysToFetch: keys
            ))?
            .sorted(by: { $0.givenName < $1.givenName })
            .first(where: { $0.thumbnailImageData != nil && $0.birthday != nil }),
            let original = contact.birthday,
            let mutable = contact.mutableCopy() as? CNMutableContact
        else {
            print("DEMO ERROR: No contact with a photo and birthday.")
            return
        }

        UserDefaults.standard.set(
            [
                "id": contact.identifier,
                "year": original.year ?? 0,
                "month": original.month ?? 1,
                "day": original.day ?? 1,
            ],
            forKey: birthdayStashKey
        )

        var birthday = DateComponents()
        birthday.year = original.year
        birthday.month = today.month
        birthday.day = today.day
        mutable.birthday = birthday

        mutable.phoneNumbers.append(
            CNLabeledValue(label: CNLabelPhoneNumberMobile, value: demoPhone)
        )
        mutable.emailAddresses.append(
            CNLabeledValue(label: CNLabelHome, value: demoEmail)
        )
        mutable.postalAddresses.append(
            CNLabeledValue(label: CNLabelHome, value: demoAddress)
        )

        let request = CNSaveRequest()
        request.update(mutable)
        do {
            try contactStore.execute(request)
            print("DEMO: Moved \(contact.givenName)'s birthday to today.")
        } catch {
            print("DEMO ERROR moving birthday: \(error)")
        }
    }

    /// Replaces the birthday contact's photo with the image at `-demoContactPhoto <path>`, if passed.
    /// Note: Permanent. It's for giving the demo device's contact a nicer photo once.
    private static func applyContactPhotoIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard
            let index = args.firstIndex(of: "-demoContactPhoto"),
            index + 1 < args.count
        else { return }

        guard let imageData = FileManager.default.contents(atPath: args[index + 1]) else {
            print("DEMO ERROR: No image at \(args[index + 1]).")
            return
        }

        let contactStore = CNContactStore()
        let keys = [
            CNContactBirthdayKey, CNContactThumbnailImageDataKey, CNContactImageDataKey,
            CNContactGivenNameKey,
        ] as [CNKeyDescriptor]

        // Note: The same contact `moveBirthdayToToday` picks.
        guard
            let contact = (try? contactStore.unifiedContacts(
                matching: NSPredicate(value: true), keysToFetch: keys
            ))?
            .sorted(by: { $0.givenName < $1.givenName })
            .first(where: { $0.thumbnailImageData != nil && $0.birthday != nil }),
            let mutable = contact.mutableCopy() as? CNMutableContact
        else {
            print("DEMO ERROR: No contact with a photo and birthday.")
            return
        }

        mutable.imageData = imageData

        let request = CNSaveRequest()
        request.update(mutable)
        do {
            try contactStore.execute(request)
            print("DEMO: Set \(contact.givenName)'s photo.")
        } catch {
            print("DEMO ERROR setting contact photo: \(error)")
        }
    }

    /// Puts back the birthday the contacts scene moved, if any.
    private static func restoreStashedBirthday() {
        guard
            let stash = UserDefaults.standard.dictionary(forKey: birthdayStashKey),
            let id = stash["id"] as? String,
            let month = stash["month"] as? Int,
            let day = stash["day"] as? Int
        else { return }

        let contactStore = CNContactStore()
        guard
            let contact = try? contactStore.unifiedContact(
                withIdentifier: id,
                keysToFetch: [CNContactBirthdayKey] as [CNKeyDescriptor]
                    + contactDetailKeys
            ),
            let mutable = contact.mutableCopy() as? CNMutableContact
        else { return }

        var birthday = DateComponents()
        let year = stash["year"] as? Int ?? 0
        birthday.year = year == 0 ? nil : year
        birthday.month = month
        birthday.day = day
        mutable.birthday = birthday

        mutable.phoneNumbers.removeAll { $0.value == demoPhone }
        mutable.emailAddresses.removeAll { $0.value == demoEmail }
        mutable.postalAddresses.removeAll { $0.value == demoAddress }

        let request = CNSaveRequest()
        request.update(mutable)
        do {
            try contactStore.execute(request)
            UserDefaults.standard.removeObject(forKey: birthdayStashKey)
        } catch {
            print("DEMO ERROR restoring birthday: \(error)")
        }
    }

    // MARK: - Wipe

    private static func wipe(context: ModelContext) {
        try? context.delete(model: PlannerEvent.self)
        try? context.delete(model: PlannerWeather.self)
        try? context.delete(model: RoutineEventPlannerState.self)
        try? context.delete(model: RoutineEventPlacement.self)
        try? context.delete(model: RoutineEventVersion.self)
        try? context.delete(model: RoutineEventSeries.self)
        try? context.delete(model: EkEventPlannerState.self)
        try? context.delete(model: ChecklistItem.self)
        try? context.delete(model: Trip.self)
        try? context.delete(model: Planner.self)
        try? context.delete(model: Settings.self)
        try? context.delete(model: Location.self)
        try? context.save()
    }

    // MARK: - Calendars

    private static func seedCalendars(
        store: EKEventStore,
        settings: Settings
    ) -> [String: EKCalendar] {
        let titles = Set(calendarSpecs.map(\.title))

        // Remove previous demo calendars, and hide the empty default one.
        for calendar in store.calendars(for: .event) {
            if titles.contains(calendar.title) {
                try? store.removeCalendar(calendar, commit: true)
            } else if calendar.type != .birthday {
                // Remove the simulator's default calendars, or hide them if they can't be removed.
                do {
                    try store.removeCalendar(calendar, commit: true)
                } catch {
                    settings.hiddenCalendarIds.insert(calendar.calendarIdentifier)
                }
            }
        }

        guard
            let source = store.sources.first(where: { $0.sourceType == .local })
                ?? store.defaultCalendarForNewEvents?.source
        else {
            print("DEMO ERROR: No calendar source.")
            return [:]
        }

        var result: [String: EKCalendar] = [:]

        for spec in calendarSpecs {
            let calendar = EKCalendar(for: .event, eventStore: store)
            calendar.title = spec.title
            calendar.source = source
            calendar.cgColor = UIColor(hex: spec.hex).cgColor

            do {
                try store.saveCalendar(calendar, commit: true)
                settings.calendarIconMap[calendar.calendarIdentifier] = spec.icon
                result[spec.title] = calendar
            } catch {
                print("DEMO ERROR saving calendar \(spec.title): \(error)")
            }
        }

        for calendar in store.calendars(for: .event)
        where calendar.type == .birthday {
            settings.calendarIconMap[calendar.calendarIdentifier] =
                "birthday.cake.fill"
        }

        return result
    }

    // MARK: - Routines

    private static func seedRoutines(_ b: DemoBuilder) {
        let all = Set(Weekday.allCases)
        let weeknights: Set<Weekday> = [.Monday, .Tuesday, .Wednesday, .Thursday]

        b.routine("Morning run", time: (6, 30), days: [.Monday, .Wednesday, .Friday], order: 0)
        b.routine("Strength training", time: (6, 30), days: [.Tuesday, .Thursday], order: 1)
        b.routine("Take vitamins", time: (7, 0), days: [.Monday, .Wednesday], order: 2)
        b.routine("Journal & coffee", time: (7, 15), days: all, order: 3)
        b.routine("Plan the week", time: (8, 0), days: [.Monday], order: 4)
        b.routine("Water the plants", time: nil, days: [.Monday, .Thursday], order: 5)
        b.routine("Meal prep", time: (16, 0), days: [.Sunday], order: 6)
        b.routine("Walk Biscuit", time: (17, 30), days: [.Monday, .Wednesday], order: 7)
        b.routine("Weekly review", time: (18, 0), days: [.Sunday], order: 8)
        b.routine("Read 20 pages", time: (21, 30), days: weeknights, order: 9)
    }

    // MARK: - Trips

    private static func seedTrips(_ b: DemoBuilder) {
        b.trip("Aspen Ski Trip", location: DemoData.aspen, startOffset: 7, days: 4)
        b.trip("Christmas in Chicago", location: DemoData.chicago, startOffset: 19, days: 5)

        // Tokyo next spring.
        let tokyoStart = DateInRegion(
            year: b.today.year + 1, month: 3, day: 26,
            region: b.today.region
        )
        let offset = Int(
            (tokyoStart.date.timeIntervalSince(b.today.date) / 86_400).rounded()
        )
        b.trip("Tokyo Cherry Blossoms", location: DemoData.tokyo, startOffset: offset, days: 10)

        func offsetTo(_ month: Int, _ day: Int) -> Int {
            let date = DateInRegion(year: b.today.year + 1, month: month, day: day, region: b.today.region)
            return Int((date.date.timeIntervalSince(b.today.date) / 86_400).rounded())
        }
        b.trip("Nashville Weekend", location: (name: "Nashville", subtitle: "Tennessee, United States", lat: 36.1627, lon: -86.7816, tz: "America/Chicago"), startOffset: offsetTo(2, 12), days: 3)
        b.trip("Big Sur Road Trip", location: (name: "Big Sur", subtitle: "California, United States", lat: 36.2704, lon: -121.8081, tz: "America/Los_Angeles"), startOffset: offsetTo(5, 21), days: 5)
        b.trip("Lisbon & Porto", location: (name: "Lisbon", subtitle: "Portugal", lat: 38.7223, lon: -9.1393, tz: "Europe/Lisbon"), startOffset: offsetTo(6, 18), days: 8)
    }

    // MARK: - Days (Detailed)

    private static func seedDays(_ b: DemoBuilder) {
        // MARK: Today
        let d0 = 0
        b.allDay("Payday", calendar: "Finance", day: d0)
        b.completeRoutine("Morning run", day: d0)
        b.completeRoutine("Journal & coffee", day: d0)
        b.ek("v4.0 launch review", calendar: "Work", day: d0, start: (10, 30), minutes: 60,
             location: "Studio 3B")
        b.event("Lunch with Emma", day: d0, time: (12, 0),
                location: ("Uchi", "801 S Lamar Blvd, Austin, TX", 30.2569, -97.7631),
                notes: "Reservation for two. Bring her gift.")
        b.event("Book flights for Tokyo", day: d0, slot: (13, 0), flagged: true)
        b.ek("Dentist appointment", calendar: "Personal", day: d0, start: (15, 0), minutes: 45,
             location: "Lamar Dental")
        b.event("Pick up dry cleaning", day: d0, slot: (16, 0))
        b.ek("Hot yoga", calendar: "Fitness", day: d0, start: (17, 30), minutes: 60)
        b.ek("Dinner with Marcus & Jake", calendar: "Social", day: d0, start: (19, 30), minutes: 120,
             location: "Suerte")

        // MARK: Sat
        b.routineSlot("Journal & coffee", day: 1)
        b.ek("Farmers market", calendar: "Personal", day: 1, start: (9, 0), minutes: 90)
        b.ek("Marcus's birthday brunch", calendar: "Social", day: 1, start: (11, 30), minutes: 120)
        b.ek("Trail of Lights", calendar: "Social", day: 1, start: (19, 0), minutes: 150)

        // MARK: Sun
        b.routineSlot("Journal & coffee", day: 2)
        b.ek("Call Mom", calendar: "Family", day: 2, start: (10, 0), minutes: 30)
        b.routineSlot("Meal prep", day: 2)
        b.routineSlot("Weekly review", day: 2)

        // MARK: Mon
        for title in ["Morning run", "Take vitamins", "Journal & coffee", "Plan the week"] {
            b.routineSlot(title, day: 3)
        }
        b.ek("Sprint planning", calendar: "Work", day: 3, start: (10, 0), minutes: 60)
        for title in ["Water the plants", "Walk Biscuit", "Read 20 pages"] {
            b.routineSlot(title, day: 3, slot: title == "Water the plants" ? (13, 0) : nil)
        }

        // MARK: Tue
        b.routineSlot("Strength training", day: 4)
        b.routineSlot("Journal & coffee", day: 4)
        b.event("Order Linda's flowers", day: 4, slot: (12, 0), flagged: true)
        b.ek("Holiday party", calendar: "Work", day: 4, start: (18, 30), minutes: 180)
        b.routineSlot("Read 20 pages", day: 4)

        // MARK: Wed
        for title in ["Morning run", "Take vitamins", "Journal & coffee"] {
            b.routineSlot(title, day: 5)
        }
        b.ek("Spin class", calendar: "Fitness", day: 5, start: (18, 0), minutes: 45)
        b.routineSlot("Walk Biscuit", day: 5)
        b.routineSlot("Read 20 pages", day: 5)

        // MARK: Thu
        b.routineSlot("Strength training", day: 6)
        b.routineSlot("Journal & coffee", day: 6)
        b.routineSlot("Water the plants", day: 6, slot: (12, 0))
        b.event("Pack for Aspen", day: 6, slot: (16, 0))
        b.routineSlot("Read 20 pages", day: 6)

        // MARK: Aspen (d7 - d10). Routines are excluded on trips.
        let ase = DemoData.aspen.tz
        b.ek("Flight to Aspen", calendar: "Personal", day: 7, start: (8, 15), minutes: 195, timeZone: ase)
        b.ek("Après-ski", calendar: "Social", day: 7, start: (16, 30), minutes: 90, timeZone: ase)
        b.ek("Sushi dinner", calendar: "Social", day: 7, start: (19, 30), minutes: 90, timeZone: ase)

        b.event("First chair", day: 8, time: (8, 30), timeZone: ase)
        b.ek("Ski lesson", calendar: "Fitness", day: 8, start: (10, 0), minutes: 120, timeZone: ase)
        b.event("Fondue lunch", day: 8, time: (12, 30), timeZone: ase)

        b.ek("Ski Snowmass", calendar: "Fitness", day: 9, start: (9, 0), minutes: 300, timeZone: ase)
        b.event("Hot springs", day: 9, time: (15, 0), timeZone: ase)

        b.event("Brunch at Jimmy's", day: 10, time: (10, 0), timeZone: ase)
        b.ek("Flight home", calendar: "Personal", day: 10, start: (14, 40), minutes: 180, timeZone: ase)
    }

    // MARK: - Month (Calendar Fill)

    /// Sparse on purpose, so the calendar has open days.
    private static func seedMonth(_ b: DemoBuilder) {
        let monthStart = b.today.dateAtStartOf(.month)
        let pastDays = b.today.day - monthStart.day

        let fills: [(Int, String, String, (Int, Int))] = [
            (-2, "Climbing gym", "Fitness", (18, 0)),
            (-1, "Book club", "Social", (19, 0)),
            (11, "Sprint demo", "Work", (15, 0)),
            (13, "Concert", "Social", (20, 0)),
            (15, "Gingerbread night", "Family", (18, 30)),
            (19, "Flight to Chicago", "Personal", (9, 0)),
            (21, "Christmas dinner", "Family", (17, 0)),
            (23, "Flight home", "Personal", (13, 0)),
            (27, "NYE party", "Social", (21, 0)),
        ]

        for (offset, title, calendar, start) in fills
        where offset >= -pastDays {
            b.ek(title, calendar: calendar, day: offset, start: start, minutes: 60)
        }

        // Holidays.
        let monthDays = b.today.monthDays
        for (dayNumber, title) in [(24, "Christmas Eve"), (25, "Christmas Day"), (31, "New Year's Eve")]
        where dayNumber <= monthDays {
            let offset = dayNumber - b.today.day
            b.allDay(title, calendar: "Holidays", day: offset)
        }
    }

    // MARK: - Checklists

    private static func seedChecklists(context: ModelContext) {
        let root = ChecklistItem(title: "Checklists", type: .folder)
        context.insert(root)

        var rootIndex = 0
        func next(_ counter: inout Int) -> Double {
            counter += 1
            return Double(counter) * ChecklistsData.SORT_INDEX_SPACING
        }

        func make(
            _ title: String,
            _ type: ChecklistItemType,
            _ color: ChecklistItemColor = .cyan,
            parent: ChecklistItem,
            counter: inout Int
        ) -> ChecklistItem {
            let item = ChecklistItem(
                title: title,
                type: type,
                sortIndex: next(&counter),
                parent: parent
            )
            item.color = color
            context.insert(item)
            return item
        }

        func items(
            _ list: ChecklistItem,
            _ specs: [(String, Decimal, Bool, (Int, Int)?)]
        ) {
            var counter = 0
            let year = Date().year
            for (title, value, done, date) in specs {
                let item = make(title, .item, parent: list, counter: &counter)
                item.value = value
                item.isCompleted = done
                if let date {
                    item.month = date.0
                    item.day = date.1
                    item.year = date.0 < 6 ? year + 1 : year
                }
            }
        }

        // MARK: Holidays
        let holidays = make("Wish List", .folder, .red, parent: root, counter: &rootIndex)
        var h = 0
        let gifts = make("Gift Budget", .checklist, .orange, parent: holidays, counter: &h)
        gifts.financeVariant = .progressDown
        items(gifts, [
            ("Holiday budget", 1000, false, nil),
            ("Sofia — pottery class", -95, false, (12, 4)),
            ("Marcus — record player", -189, false, (12, 5)),
            ("Linda — cashmere scarf", -128, false, (12, 9)),
            ("Jake — climbing shoes", -140, false, (12, 15)),
            ("Mai — candle set", -48, false, (12, 19)),
        ])
        let party = make("Holiday Party Prep", .checklist, .green, parent: holidays, counter: &h)
        items(party, [
            ("Buy string lights", 0, true, nil),
            ("Send invites", 0, true, nil),
            ("Order the cake", 0, false, (12, 12)),
            ("Make playlist", 0, false, nil),
            ("Borrow extra chairs", 0, false, nil),
        ])
        let cards = make("Christmas Cards", .checklist, .purple, parent: holidays, counter: &h)
        items(cards, [
            ("Grandma & Grandpa", 0, true, nil),
            ("The Nguyens", 0, false, nil),
            ("Aunt Rosa", 0, false, nil),
            ("Coach Davis", 0, false, nil),
        ])

        // MARK: Travel
        let travel = make("Travel", .folder, .cyan, parent: root, counter: &rootIndex)
        var t = 0
        let tokyoBudget = make("Tokyo Budget", .checklist, .accent, parent: travel, counter: &t)
        tokyoBudget.financeVariant = .progressDown
        items(tokyoBudget, [
            ("Trip savings", 5200, false, nil),
            ("Round-trip flights", -1284, false, nil),
            ("Hotel in Shinjuku", -1650, false, nil),
            ("JR Pass", -420, false, nil),
            ("teamLab Planets", -64, false, (3, 28)),
            ("Ramen & sushi fund", -600, false, nil),
        ])
        let packing = make("Aspen Packing List", .checklist, .indigo, parent: travel, counter: &t)
        packing.showCompleted = true
        items(packing, [
            ("Ski jacket & bibs", 0, true, nil),
            ("Goggles", 0, true, nil),
            ("Wool socks ×4", 0, false, nil),
            ("Hand warmers", 0, false, nil),
            ("Sunscreen", 0, false, nil),
            ("Phone charger", 0, false, nil),
        ])
        let tokyoList = make("Tokyo Must-Dos", .checklist, .purple, parent: travel, counter: &t)
        items(tokyoList, [
            ("Shinjuku Gyoen at sunrise", 0, false, nil),
            ("Tsukiji outer market", 0, false, nil),
            ("Day trip to Hakone", 0, false, nil),
            ("Golden Gai", 0, false, nil),
        ])

        // MARK: Home
        let home = make("Home", .folder, .orange, parent: root, counter: &rootIndex)
        var ho = 0
        let projects = make("Home Projects", .checklist, .orange, parent: home, counter: &ho)
        projects.financeVariant = .sum
        items(projects, [
            ("Paint the guest room", -180, false, nil),
            ("New patio string lights", -65, false, nil),
            ("Fix the leaky faucet", -24, true, nil),
            ("Sell old bike", 220, false, nil),
        ])
        let chores = make("Weekend Chores", .checklist, .yellow, parent: home, counter: &ho)
        items(chores, [
            ("Laundry", 0, false, nil),
            ("Vacuum", 0, false, nil),
            ("Change HVAC filter", 0, false, (12, 6)),
        ])

        // MARK: Work
        let work = make("Work", .folder, .indigo, parent: root, counter: &rootIndex)
        var w = 0
        let launch = make("v4.0 Launch", .checklist, .indigo, parent: work, counter: &w)
        items(launch, [
            ("Final QA pass", 0, true, nil),
            ("App Store screenshots", 0, false, (12, 4)),
            ("Release notes", 0, false, (12, 7)),
            ("Submit for review", 0, false, (12, 8)),
            ("Launch day tweet", 0, false, nil),
        ])
        let oneOnOne = make("1:1 Topics", .checklist, .cyan, parent: work, counter: &w)
        items(oneOnOne, [
            ("Q1 roadmap", 0, false, nil),
            ("Conference budget", 0, false, nil),
        ])

        // MARK: Finance
        let finance = make("Finance", .folder, .yellow, parent: root, counter: &rootIndex)
        var f = 0
        let savings = make("Emergency Fund", .checklist, .green, parent: finance, counter: &f)
        savings.financeVariant = .progressUp
        items(savings, [
            ("Goal", -10000, false, nil),
            ("September", 1500, false, nil),
            ("October", 1500, false, nil),
            ("November", 1750, false, nil),
            ("December", 1250, false, (12, 15)),
        ])
        let subscriptions = make("Subscriptions", .checklist, .yellow, parent: finance, counter: &f)
        subscriptions.financeVariant = .sum
        items(subscriptions, [
            ("Spotify", -11.99, false, nil),
            ("iCloud+", -2.99, false, nil),
            ("Netflix", -15.49, false, nil),
            ("Gym membership", -45, false, nil),
        ])

        // MARK: Root checklists
        let groceries = make("Groceries", .checklist, .green, parent: root, counter: &rootIndex)
        items(groceries, [
            ("Avocados", 0, false, nil),
            ("Oat milk", 0, false, nil),
            ("Sourdough", 0, false, nil),
            ("Blueberries", 0, false, nil),
            ("Coffee beans", 0, false, nil),
            ("Eggs", 0, false, nil),
            ("Spinach", 0, false, nil),
        ])
        let books = make("Books to Read", .checklist, .brown, parent: root, counter: &rootIndex)
        items(books, [
            ("Tomorrow, and Tomorrow, and Tomorrow", 0, false, nil),
            ("Project Hail Mary", 0, false, nil),
            ("The Midnight Library", 0, false, nil),
            ("Atomic Habits", 0, false, nil),
        ])
    }

    // MARK: - Helpers

    fileprivate static func makeLocation(
        _ spec: (name: String, subtitle: String, lat: Double, lon: Double, tz: String)
    ) -> Location {
        Location(
            name: spec.name,
            subtitle: spec.subtitle,
            latitude: spec.lat,
            longitude: spec.lon,
            timeZoneIdentifier: spec.tz
        )
    }
}

// MARK: - Builder

@MainActor
private final class DemoBuilder {
    let context: ModelContext
    let store: EKEventStore
    let calendars: [String: EKCalendar]
    let today: DateInRegion

    private var planners: [Int: Planner] = [:]
    private var series: [String: (RoutineEventSeries, RoutineEventVersion, Weekday)] = [:]
    private var pendingEkStates: [(EKEvent, String, Date, Bool)] = []

    init(
        context: ModelContext,
        store: EKEventStore,
        calendars: [String: EKCalendar],
        today: DateInRegion
    ) {
        self.context = context
        self.store = store
        self.calendars = calendars
        self.today = today
    }

    private func day(_ offset: Int, timeZone: String? = nil) -> DateInRegion {
        let dayStart = today + offset.days
        guard let timeZone, let zone = TimeZone(identifier: timeZone) else {
            return dayStart
        }
        let region = Region(calendar: Calendar.current, zone: zone, locale: Locale.current)
        return DateInRegion(
            year: dayStart.year, month: dayStart.month, day: dayStart.day,
            hour: 0, minute: 0, second: 0, region: region
        )
    }

    private func at(_ offset: Int, _ hm: (Int, Int), timeZone: String? = nil) -> Date {
        let d = day(offset, timeZone: timeZone)
        return DateInRegion(
            year: d.year, month: d.month, day: d.day,
            hour: hm.0, minute: hm.1, second: 0, region: d.region
        ).date
    }

    @discardableResult
    func planner(_ offset: Int) -> Planner {
        if let existing = planners[offset] { return existing }
        let planner = Planner(datestamp: day(offset).datestamp)
        context.insert(planner)
        planners[offset] = planner
        return planner
    }

    // MARK: Trips

    func trip(
        _ title: String,
        location spec: (name: String, subtitle: String, lat: Double, lon: Double, tz: String),
        startOffset: Int,
        days: Int
    ) {
        let trip = Trip()
        trip.title = title
        trip.excludeRoutines = true
        let location = DemoDataSeeder.makeLocation(spec)
        context.insert(location)
        trip.location = location
        context.insert(trip)

        for i in 0..<days {
            let p = planner(startOffset + i)
            trip.planners.safeAppend(p)
            p.trip = trip
        }

        let sorted = trip.sortedPlanners
        trip.firstDatestamp = sorted.first?.datestamp ?? ""
        trip.lastDatestamp = sorted.last?.datestamp ?? ""
    }

    // MARK: Routines

    func routine(
        _ title: String,
        time: (Int, Int)?,
        days: Set<Weekday>,
        order: Int,
        notes: String = ""
    ) {
        let s = RoutineEventSeries()
        let utcTime: Date? = time.map {
            DateInRegion(
                year: 2000, month: 1, day: 1, hour: $0.0, minute: $0.1,
                second: 0, region: .UTC
            ).date
        }
        let version = RoutineEventVersion(
            series: s,
            title: title,
            notes: notes,
            time: utcTime,
            weekdays: days,
            startDatestamp: (today - 60.days).datestamp
        )
        for weekday in Weekday.allCases {
            let base = today.dateAtStartOf(.day).date
            _ = RoutineEventPlacement(
                series: s,
                weekday: weekday,
                sortDate: base.addingTimeInterval(Double(order + 1) * 3600)
            )
        }
        context.insert(s)
        series[title] = (s, version, days.first ?? .Monday)
    }

    private func routineState(_ title: String, day offset: Int) -> RoutineEventPlannerState? {
        guard let (s, version, _) = series[title] else {
            print("DEMO ERROR: No routine \(title)")
            return nil
        }
        planner(offset)
        let datestamp = day(offset).datestamp
        let state = RoutineEventPlannerState(series: s, originDatestamp: datestamp)
        let weekday = Weekday.forDatestamp(datestamp) ?? .Monday
        state.placementMoveId = s.placement(for: weekday)?.moveId
        context.insert(state)

        let sortDate = version.date(on: day(offset))
            ?? at(offset, (8, 0))
        state.setSortDate(sortDate, in: datestamp)
        return state
    }

    /// Positions a routine occurrence in its planner at its routine time.
    func routineSlot(_ title: String, day offset: Int, slot: (Int, Int)? = nil) {
        guard let state = routineState(title, day: offset) else { return }
        if let slot {
            state.setSortDate(at(offset, slot), in: day(offset).datestamp)
        }
    }

    func completeRoutine(_ title: String, day offset: Int, slot: (Int, Int)? = nil) {
        guard let state = routineState(title, day: offset),
            let (_, version, _) = series[title]
        else { return }
        if let slot {
            state.setSortDate(at(offset, slot), in: day(offset).datestamp)
        }
        state.customize(from: version, originStartOfDay: day(offset))
        state.isCompleted = true
    }

    // MARK: Planner Events

    func event(
        _ title: String,
        day offset: Int,
        time: (Int, Int)? = nil,
        slot: (Int, Int)? = nil,
        flagged: Bool = false,
        completed: Bool = false,
        timeZone: String? = nil,
        location: (String, String, Double, Double)? = nil,
        notes: String = ""
    ) {
        planner(offset)
        let datestamp = day(offset).datestamp
        let event = PlannerEvent(datestamp: datestamp)
        event.title = title
        event.isFlagged = flagged
        event.isCompleted = completed
        event.notes = notes

        if let time {
            event.time = at(offset, time, timeZone: timeZone)
            event.datestamp = nil
            event.setSortDate(event.time!, in: datestamp)
        } else {
            event.setSortDate(at(offset, slot ?? (12, 0), timeZone: timeZone), in: datestamp)
        }

        if let location {
            let loc = Location(
                name: location.0,
                subtitle: location.1,
                latitude: location.2,
                longitude: location.3,
                timeZoneIdentifier: DemoData.home.tz
            )
            context.insert(loc)
            event.location = loc
        }

        context.insert(event)
    }

    // MARK: Calendar Events

    func ek(
        _ title: String,
        calendar: String,
        day offset: Int,
        start: (Int, Int),
        minutes: Int,
        completed: Bool = false,
        location: String? = nil,
        timeZone: String? = nil
    ) {
        guard let cal = calendars[calendar] else { return }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.calendar = cal
        event.startDate = at(offset, start, timeZone: timeZone)
        event.endDate = event.startDate.addingTimeInterval(Double(minutes) * 60)
        if let timeZone { event.timeZone = TimeZone(identifier: timeZone) }
        event.location = location

        do {
            try store.save(event, span: .thisEvent, commit: false)
            planner(offset)
            pendingEkStates.append((event, day(offset).datestamp, event.startDate, completed))
        } catch {
            print("DEMO ERROR saving event \(title): \(error)")
        }
    }

    func allDay(_ title: String, calendar: String, day offset: Int, days: Int = 1) {
        guard let cal = calendars[calendar] else { return }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.calendar = cal
        event.isAllDay = true
        event.startDate = day(offset).date
        event.endDate = day(offset + days - 1).date.addingTimeInterval(3600 * 12)

        do {
            try store.save(event, span: .thisEvent, commit: false)
        } catch {
            print("DEMO ERROR saving all-day \(title): \(error)")
        }
    }

    /// Creates the planner states for the calendar events once they have identifiers.
    func finalize() {
        do {
            try store.commit()
        } catch {
            print("DEMO ERROR committing events: \(error)")
        }

        for (ekEvent, datestamp, sortDate, completed) in pendingEkStates {
            let state = EkEventPlannerState(ekEvent: ekEvent)
            state.setSortDate(sortDate, in: datestamp)
            state.isCompleted = completed
            context.insert(state)
        }
    }
}

// MARK: - Weather

/// Returns hand-picked forecasts so the screenshots always show weather.
nonisolated struct DemoForecastProvider: DailyForecastProvider {
    func dailyForecast(for location: CLLocation) async throws -> [DailyForecast] {
        let known: [(lat: Double, lon: Double, tz: String, days: [(String, String, Double, Double)])] = [
            (DemoData.home.lat, DemoData.home.lon, DemoData.home.tz, [
                ("sun.max", "Sunny", 74, 52),
                ("cloud.sun", "Partly Cloudy", 71, 50),
                ("sun.max", "Sunny", 68, 47),
                ("cloud.rain", "Rain", 61, 49),
                ("cloud.sun", "Partly Cloudy", 64, 45),
                ("sun.max", "Sunny", 70, 48),
                ("wind", "Breezy", 66, 44),
                ("sun.max", "Sunny", 72, 51),
                ("cloud.sun", "Partly Cloudy", 69, 50),
                ("cloud.bolt.rain", "Thunderstorms", 63, 52),
            ]),
            (DemoData.aspen.lat, DemoData.aspen.lon, DemoData.aspen.tz, [
                ("cloud.snow", "Snow", 28, 12),
                ("snowflake", "Snow", 25, 9),
                ("sun.max", "Sunny", 31, 10),
                ("cloud.snow", "Snow", 27, 14),
                ("sun.max", "Sunny", 33, 11),
                ("cloud.sun", "Partly Cloudy", 30, 12),
                ("cloud.snow", "Snow", 26, 8),
                ("snowflake", "Heavy Snow", 22, 5),
                ("sun.max", "Sunny", 34, 13),
                ("cloud.sun", "Partly Cloudy", 32, 12),
            ]),
        ]

        let match = known.min {
            abs($0.lat - location.coordinate.latitude) + abs($0.lon - location.coordinate.longitude)
                < abs($1.lat - location.coordinate.latitude) + abs($1.lon - location.coordinate.longitude)
        }!

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: match.tz) ?? .current
        let start = calendar.startOfDay(for: Date())

        return match.days.enumerated().map { index, day in
            DailyForecast(
                date: calendar.date(byAdding: .day, value: index, to: start)!,
                symbolName: day.0,
                condition: day.1,
                highTemp: day.2,
                lowTemp: day.3
            )
        }
    }
}

// MARK: - Color

private extension UIColor {
    convenience init(hex: String) {
        var value: UInt64 = 0
        Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&value)
        self.init(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}

#endif
