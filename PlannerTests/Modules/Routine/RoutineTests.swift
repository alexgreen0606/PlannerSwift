//
//  RoutineTests.swift
//  PlannerTests
//

import Foundation
import SwiftData
import SwiftDate
import Testing

@testable import Planner

@MainActor
@Suite("Routines")
struct RoutineTests {

    // MARK: - Helpers

    /// Saves the routine event form for a series with the given edits.
    func saveForm(
        _ env: TestEnvironment,
        series: RoutineEventSeries,
        /// The routine the form was opened from.
        sourceSortedItems: [RoutineEventItem] = [],
        edit: (inout DraftRoutineEventSeries) -> Void
    ) {
        var draft = DraftRoutineEventSeries(series: series, todaystamp: env.todaystamp)
        edit(&draft)

        env.context.updateRoutineEventSeries(
            series,
            with: draft,
            sourceSortedItems: sourceSortedItems,
            todayStartOfDay: env.todayStartOfDay,
            ekEventStore: env.ekEventStore
        )
    }

    func setCompleted(_ env: TestEnvironment, _ occurrence: RoutineEventOccurrence, _ isCompleted: Bool) {
        ListItemToggleState<PlannerItem>
            .completion(modelContext: { env.context })
            .setIsToggled(
                PlannerItem(routineEventOccurrence: occurrence, startOfDay: occurrence.originStartOfDay),
                isCompleted
            )
    }

    func seriesCount(_ env: TestEnvironment) -> Int {
        (try? env.context.fetchCount(FetchDescriptor<RoutineEventSeries>())) ?? -1
    }

    // MARK: - Showing Up In Planners

    @Test("A routine event appears only in planners on its weekdays")
    func appearsOnlyOnItsWeekdays() throws {
        let env = try TestEnvironment()
        env.makeSeries(title: "Gym", weekdays: [env.weekday(daysFromToday: 0)])

        #expect(env.routineTitles(daysFromToday: 0) == ["Gym"])
        #expect(env.routineTitles(daysFromToday: 7) == ["Gym"])
        #expect(env.routineTitles(daysFromToday: -7) == ["Gym"])
        #expect(env.routineTitles(daysFromToday: 1).isEmpty)
        #expect(env.routineTitles(daysFromToday: -1).isEmpty)
    }

    @Test("A routine event created today doesn't appear in past planners")
    func newSeriesSkipsPastPlanners() throws {
        let env = try TestEnvironment()
        let weekday = env.weekday(daysFromToday: 0)

        let id = env.context.createRoutineEventSeries(
            at: 0,
            in: [],
            weekday: weekday,
            todaystamp: env.todaystamp
        )

        #expect(env.routineOccurrences(daysFromToday: 0).map(\.series.stableId) == [id])
        #expect(env.routineOccurrences(daysFromToday: 7).map(\.series.stableId) == [id])
        #expect(env.routineOccurrences(daysFromToday: -7).isEmpty)
        #expect(env.routineItems(for: weekday).map(\.id) == [id])
    }

    @Test("A timed routine event keeps its wall-clock time in every time zone")
    func wallClockTimeInEveryTimeZone() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Run", time: env.routineTime(hour: 7, minute: 30))
        let datestamp = env.datestamp(daysFromToday: 1)

        for zone in [Zones.americaNewYork, Zones.asiaTokyo, Zones.gmt] {
            let region = Region(calendar: Calendars.gregorian, zone: zone, locale: Locales.english)
            let startOfDay = datestamp.startOfDay(in: region)

            let occurrence = RoutineEventOccurrence(
                series: series,
                originDatestamp: datestamp,
                originStartOfDay: startOfDay,
                state: nil
            )

            let time = try #require(occurrence.time)
            let local = DateInRegion(time, region: region)
            #expect(local.hour == 7 && local.minute == 30, "Wrong time in \(zone)")
            #expect(local.datestamp == datestamp, "Wrong day in \(zone)")
        }
    }

    @Test("Excluding the routine from a planner hides generic events but keeps edited and completed ones")
    func excludeRoutineKeepsEditedAndCompleted() throws {
        let env = try TestEnvironment()
        env.makeSeries(title: "Generic")
        let edited = env.makeSeries(title: "Edited")
        let completed = env.makeSeries(title: "Completed")

        env.occurrence(of: edited, daysFromToday: 0).ensureCustomizedState().title = "Edited today"
        setCompleted(env, env.occurrence(of: completed, daysFromToday: 0), true)

        #expect(env.routineTitles(daysFromToday: 0, excludeRoutine: true) == ["Edited today", "Completed"])
        #expect(env.routineTitles(daysFromToday: 0) == ["Generic", "Edited today", "Completed"])
    }

    @Test("Deleting a routine event from one planner leaves the routine and other planners alone")
    func removeOccurrenceOnlyAffectsOnePlanner() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Read")

        env.context.removeRoutineEventOccurrence(env.occurrence(of: series, daysFromToday: 0))

        #expect(env.routineTitles(daysFromToday: 0).isEmpty)
        #expect(env.routineTitles(daysFromToday: 1) == ["Read"])
        #expect(env.routineTitles(daysFromToday: -1) == ["Read"])
        #expect(series.safeVersions.count == 1)
        #expect(series.weekdays(on: env.todaystamp) == Set(Weekday.allCases))
    }

    @Test("A routine event converted to a calendar event is hidden from its planner")
    func convertedOccurrenceIsHidden() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Dentist")

        env.occurrence(of: series, daysFromToday: 0).ensureState().ekEventExternalIdentifier = "external-id"

        #expect(env.routineTitles(daysFromToday: 0).isEmpty)
        #expect(env.routineTitles(daysFromToday: 1) == ["Dentist"])
    }

    // MARK: - Editing One Occurrence

    @Test("Editing one routine event in a planner only changes that day")
    func editingOccurrenceOnlyChangesThatDay() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Walk")
        let planner = env.planner(daysFromToday: 0)
        let occurrence = env.occurrence(of: series, daysFromToday: 0)

        var draft = DraftPlannerEvent(routineEventOccurrence: occurrence, planner: planner, settings: env.settings)
        draft.title = "Long walk"

        _ = env.context.updateRoutineEventOccurrence(
            occurrence,
            with: draft,
            destinationDatestamp: planner.datestamp,
            todayService: env.todayService,
            settings: env.settings
        )

        #expect(env.routineTitles(daysFromToday: 0) == ["Long walk"])
        #expect(env.routineTitles(daysFromToday: 1) == ["Walk"])
        #expect(env.routineTitles(daysFromToday: -1) == ["Walk"])
        #expect(series.version(on: env.todaystamp)?.title == "Walk")
        #expect(series.safeVersions.count == 1)
    }

    @Test("Saving a routine event with only a flag change doesn't detach it from the routine")
    func flagOnlyEditStaysGeneric() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Walk")
        let planner = env.planner(daysFromToday: 1)
        let occurrence = env.occurrence(of: series, daysFromToday: 1)

        var draft = DraftPlannerEvent(routineEventOccurrence: occurrence, planner: planner, settings: env.settings)
        draft.isFlagged = true

        _ = env.context.updateRoutineEventOccurrence(
            occurrence,
            with: draft,
            destinationDatestamp: planner.datestamp,
            todayService: env.todayService,
            settings: env.settings
        )

        let state = try #require(series.plannerState(on: env.datestamp(daysFromToday: 1)))
        #expect(state.isFlagged)
        #expect(!state.isCustomized)
    }

    /// Saves the event form for one day's routine event with the given edits.
    func saveEventForm(
        _ env: TestEnvironment,
        _ series: RoutineEventSeries,
        daysFromToday days: Int,
        edit: (inout DraftPlannerEvent) -> Void
    ) {
        let planner = env.planner(daysFromToday: days)
        let occurrence = env.occurrence(of: series, daysFromToday: days)
        var draft = DraftPlannerEvent(routineEventOccurrence: occurrence, planner: planner, settings: env.settings)
        edit(&draft)

        _ = env.context.updateRoutineEventOccurrence(
            occurrence,
            with: draft,
            destinationDatestamp: planner.datestamp,
            todayService: env.todayService,
            settings: env.settings
        )
    }

    /// Edits one day's routine event title inline in the planner list, then commits it.
    func editTitleInline(_ env: TestEnvironment, _ series: RoutineEventSeries, daysFromToday days: Int, to title: String) {
        let planner = env.planner(daysFromToday: days)
        let item = env.item(env.occurrence(of: series, daysFromToday: days), daysFromToday: days)
        let draft = PlannerItemDraft(item: item)
        draft.title = title
        draft.commit(to: item)

        env.context.handlePlannerItemChange(
            item,
            in: planner,
            sortedItems: env.sortedPlannerItems(daysFromToday: days),
            startOfDay: planner.startOfDay(settings: env.settings),
            plannerLocation: nil,
            ekEventStore: env.ekEventStore,
            showToast: env.toastRecorder.showToast,
            todayService: env.todayService,
            showPlannerDay: env.toastRecorder.showPlannerDay,
            settings: env.settings
        )
    }

    @Test("Editing a routine event in the form back to its routine's content makes it follow the routine again")
    func formEditBackToRoutineReverts() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")

        saveEventForm(env, series, daysFromToday: 0) {
            $0.title = "Gym with Sam"
            $0.hasTime = true
        }
        #expect(env.occurrence(of: series, daysFromToday: 0).state?.isCustomized == true)

        saveEventForm(env, series, daysFromToday: 0) {
            $0.title = "Gym"
            $0.hasTime = false
        }

        #expect(env.occurrence(of: series, daysFromToday: 0).state?.isCustomized == false)
        #expect(env.routineTitles(daysFromToday: 0, excludeRoutine: true).isEmpty)

        saveForm(env, series: series) { $0.title = "Swim" }
        #expect(env.routineTitles(daysFromToday: 0) == ["Swim"])
    }

    @Test("Editing a routine event's title inline back to its routine's title makes it follow the routine again")
    func inlineEditBackToRoutineReverts() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")

        editTitleInline(env, series, daysFromToday: 0, to: "Gym with Sam")
        #expect(env.routineTitles(daysFromToday: 0, excludeRoutine: true) == ["Gym with Sam"])

        editTitleInline(env, series, daysFromToday: 0, to: "Gym")

        #expect(env.occurrence(of: series, daysFromToday: 0).state?.isCustomized == false)
        #expect(env.routineTitles(daysFromToday: 0, excludeRoutine: true).isEmpty)
    }

    @Test("A completed routine event edited back to its routine's content stays completed and frozen")
    func completedEditBackStaysFrozen() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")
        saveEventForm(env, series, daysFromToday: 0) { $0.title = "Gym with Sam" }
        setCompleted(env, env.occurrence(of: series, daysFromToday: 0), true)

        saveEventForm(env, series, daysFromToday: 0) { $0.title = "Gym" }

        let state = try #require(series.plannerState(on: env.todaystamp))
        #expect(state.isCompleted)
        #expect(state.isCustomized)
        #expect(env.routineTitles(daysFromToday: 0, excludeRoutine: true) == ["Gym"])
    }

    @Test("A routine event moved to another day stays there even if its content matches the routine")
    func movedOccurrenceDoesNotRevert() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")

        let moved = env.context.shiftRoutineEventOccurrence(
            env.occurrence(of: series, daysFromToday: 0),
            days: 1.days,
            sourceDatestamp: env.todaystamp,
            destinationDatestamp: env.datestamp(daysFromToday: 1),
            todayStartOfDay: env.todayStartOfDay,
            settings: env.settings
        )
        #expect(moved)

        // A flag-only save from its new planner.
        let planner = env.planner(daysFromToday: 1)
        let occurrence = env.occurrence(of: series, daysFromToday: 0)
        var draft = DraftPlannerEvent(routineEventOccurrence: occurrence, planner: planner, settings: env.settings)
        draft.isFlagged = true
        _ = env.context.updateRoutineEventOccurrence(
            occurrence,
            with: draft,
            destinationDatestamp: planner.datestamp,
            todayService: env.todayService,
            settings: env.settings
        )

        let state = try #require(series.plannerState(on: env.todaystamp))
        #expect(state.isCustomized)
        #expect(state.belongs(toPlannerOn: env.todayStartOfDay + 1.days))
        #expect(env.routineOccurrences(daysFromToday: 0).isEmpty)
    }

    @Test("Moving a routine event to another day shows it there instead of its original day")
    func shiftedOccurrenceMovesDays() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Laundry")
        let occurrence = env.occurrence(of: series, daysFromToday: 0)

        let moved = env.context.shiftRoutineEventOccurrence(
            occurrence,
            days: 2.days,
            sourceDatestamp: env.todaystamp,
            destinationDatestamp: env.datestamp(daysFromToday: 2),
            todayStartOfDay: env.todayStartOfDay,
            settings: env.settings
        )

        #expect(moved)
        #expect(env.routineOccurrences(daysFromToday: 0).isEmpty)

        let destinationOrigins = env.routineOccurrences(daysFromToday: 2).map(\.originDatestamp)
        #expect(destinationOrigins.sorted() == [env.todaystamp, env.datestamp(daysFromToday: 2)].sorted())
    }

    // MARK: - Editing The Routine (Past Planners Unaffected)

    @Test("Editing a routine event from the routine form updates today and later, but not past planners")
    func formEditLeavesPastAlone() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym", time: env.routineTime(hour: 6))
        let pastTime = env.occurrence(of: series, daysFromToday: -3).time

        saveForm(env, series: series) {
            $0.title = "Swim"
            $0.date = env.routineTime(hour: 8)
            $0.hasTime = true
        }

        #expect(env.routineTitles(daysFromToday: -3) == ["Gym"])
        #expect(env.occurrence(of: series, daysFromToday: -3).time == pastTime)

        for day in [0, 1, 10] {
            #expect(env.routineTitles(daysFromToday: day) == ["Swim"])
            let time = try #require(env.occurrence(of: series, daysFromToday: day).time)
            #expect(DateInRegion(time, region: env.todayStartOfDay.region).hour == 8)
        }
    }

    @Test("Editing a routine event inline in the routine list leaves past planners alone")
    func inlineEditLeavesPastAlone() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Stretch")
        let item = try #require(env.routineItems(for: env.weekday(daysFromToday: 0)).first)

        let draft = RoutineEventItemDraft(item: item)
        draft.title = "Yoga"
        draft.commit(to: item)

        #expect(env.routineTitles(daysFromToday: -1) == ["Stretch"])
        #expect(env.routineTitles(daysFromToday: 0) == ["Yoga"])
        #expect(env.routineTitles(daysFromToday: 1) == ["Yoga"])
        #expect(series.safeVersions.count == 2)
    }

    @Test("Typing a time into a routine event's title moves it onto the routine event")
    func timeInTitleMovesToSeries() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")
        let item = try #require(env.routineItems(for: env.weekday(daysFromToday: 0)).first)

        let draft = RoutineEventItemDraft(item: item)
        draft.title = "Gym 6 PM"
        draft.commit(to: item)
        env.context.handleRoutineEventItemChange(item)

        let version = try #require(series.version(on: env.todaystamp))
        #expect(version.title == "Gym")
        let time = try #require(version.time)
        #expect(DateInRegion(time, region: .UTC).hour == 18)

        #expect(env.occurrence(of: series, daysFromToday: -1).time == nil)
    }

    @Test("Several edits on the same day don't create extra versions")
    func repeatedEditsSameDayShareVersion() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "A")

        saveForm(env, series: series) { $0.title = "B" }
        saveForm(env, series: series) { $0.title = "C" }

        #expect(series.safeVersions.count == 2)
        #expect(env.routineTitles(daysFromToday: -1) == ["A"])
        #expect(env.routineTitles(daysFromToday: 0) == ["C"])
    }

    @Test("Editing a routine event created today doesn't create a new version")
    func editingNewSeriesDoesNotSplit() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "A", startDaysFromToday: 0)

        saveForm(env, series: series) { $0.title = "B" }

        #expect(series.safeVersions.count == 1)
        #expect(series.version(on: env.todaystamp)?.title == "B")
    }

    @Test("Saving the routine form without changes doesn't create a new version")
    func unchangedFormDoesNotSplit() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "A")

        saveForm(env, series: series) { _ in }

        #expect(series.safeVersions.count == 1)
    }

    @Test("Routine edits don't overwrite a routine event that was edited in its planner")
    func routineEditSkipsEditedOccurrence() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")
        env.occurrence(of: series, daysFromToday: 2).ensureCustomizedState().title = "Gym with Sam"

        saveForm(env, series: series) { $0.title = "Swim" }

        #expect(env.routineTitles(daysFromToday: 2) == ["Gym with Sam"])
        #expect(env.routineTitles(daysFromToday: 3) == ["Swim"])
    }

    @Test("A completed routine event keeps its content when the routine changes later")
    func completedOccurrenceIsFrozen() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")
        setCompleted(env, env.occurrence(of: series, daysFromToday: 0), true)

        saveForm(env, series: series) { $0.title = "Swim" }

        #expect(env.routineTitles(daysFromToday: 0) == ["Gym"])
        #expect(env.routineTitles(daysFromToday: 1) == ["Swim"])
    }

    @Test("Uncompleting an unedited routine event lets it follow the routine again")
    func uncompletingRevertsToRoutine() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")

        setCompleted(env, env.occurrence(of: series, daysFromToday: 0), true)
        setCompleted(env, env.occurrence(of: series, daysFromToday: 0), false)

        let state = try #require(series.plannerState(on: env.todaystamp))
        #expect(!state.isCompleted)
        #expect(!state.isCustomized)

        saveForm(env, series: series) { $0.title = "Swim" }
        #expect(env.routineTitles(daysFromToday: 0) == ["Swim"])
    }

    @Test("Uncompleting an edited routine event keeps the edits")
    func uncompletingKeepsEdits() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")
        env.occurrence(of: series, daysFromToday: 0).ensureCustomizedState().title = "Gym with Sam"

        setCompleted(env, env.occurrence(of: series, daysFromToday: 0), true)
        setCompleted(env, env.occurrence(of: series, daysFromToday: 0), false)

        let state = try #require(series.plannerState(on: env.todaystamp))
        #expect(state.isCustomized)
        #expect(env.routineTitles(daysFromToday: 0) == ["Gym with Sam"])
    }

    // MARK: - Weekdays

    @Test("Removing a weekday clears it from today and later, but past planners keep the event")
    func removingWeekdayLeavesPastAlone() throws {
        let env = try TestEnvironment()
        let todayWeekday = env.weekday(daysFromToday: 0)
        let series = env.makeSeries(title: "Gym")

        // Place the event in a few planners.
        for day in [-7, 0, 1, 7] {
            env.occurrence(of: series, daysFromToday: day).ensureState()
        }

        saveForm(env, series: series) { $0.weekdays.remove(todayWeekday) }

        #expect(env.routineTitles(daysFromToday: -7) == ["Gym"])
        #expect(env.routineTitles(daysFromToday: 0).isEmpty)
        #expect(env.routineTitles(daysFromToday: 7).isEmpty)
        #expect(env.routineTitles(daysFromToday: 1) == ["Gym"])

        let stateDays = Set(env.allPlannerStates().map(\.originDatestamp))
        #expect(stateDays == [env.datestamp(daysFromToday: -7), env.datestamp(daysFromToday: 1)])
        #expect(env.routineItems(for: todayWeekday).isEmpty)
    }

    @Test("Adding a weekday shows the event in that weekday's routine and upcoming planners")
    func addingWeekday() throws {
        let env = try TestEnvironment()
        let today = env.weekday(daysFromToday: 0)
        let tomorrow = env.weekday(daysFromToday: 1)
        let series = env.makeSeries(title: "Gym", weekdays: [today])

        saveForm(env, series: series) { $0.weekdays.insert(tomorrow) }

        #expect(series.placement(for: tomorrow) != nil)
        #expect(env.routineItems(for: tomorrow).map(\.id) == [series.stableId])
        #expect(env.routineTitles(daysFromToday: 1) == ["Gym"])
        #expect(env.routineTitles(daysFromToday: -6).isEmpty)
    }

    @Test("A weekday added to a routine event places it near its source routine neighbors")
    func addedWeekdayPlacedNearSourceNeighbors() throws {
        let env = try TestEnvironment()
        let today = env.weekday(daysFromToday: 0)
        let tomorrow = env.weekday(daysFromToday: 1)
        env.makeSeries(title: "A", weekdays: [today, tomorrow])
        let x = env.makeSeries(title: "X", weekdays: [today])
        env.makeSeries(title: "B", weekdays: [today, tomorrow])

        saveForm(env, series: x, sourceSortedItems: env.routineItems(for: today)) {
            $0.weekdays.insert(tomorrow)
        }

        #expect(env.routineItems(for: tomorrow).map(\.title) == ["A", "X", "B"])
    }

    @Test("A weekday added to a routine event places it by its nearest neighbor in that weekday's routine")
    func addedWeekdayPlacedByNearestSharedNeighbor() throws {
        let env = try TestEnvironment()
        let today = env.weekday(daysFromToday: 0)
        let tomorrow = env.weekday(daysFromToday: 1)
        // Today: A, M, X, B. Tomorrow: A, C, B.
        env.makeSeries(title: "A", weekdays: [today, tomorrow])
        env.makeSeries(title: "C", weekdays: [tomorrow])
        env.makeSeries(title: "M", weekdays: [today])
        let x = env.makeSeries(title: "X", weekdays: [today])
        env.makeSeries(title: "B", weekdays: [today, tomorrow])

        saveForm(env, series: x, sourceSortedItems: env.routineItems(for: today)) {
            $0.weekdays.insert(tomorrow)
        }

        // M isn't in tomorrow's routine, so B (one below) wins over A (two above).
        #expect(env.routineItems(for: tomorrow).map(\.title) == ["A", "C", "X", "B"])
    }

    @Test("A weekday added to a routine event with no shared neighbors places it at the top of that routine")
    func addedWeekdayWithoutSharedNeighborsGoesToTop() throws {
        let env = try TestEnvironment()
        let today = env.weekday(daysFromToday: 0)
        let tomorrow = env.weekday(daysFromToday: 1)
        env.makeSeries(title: "A", weekdays: [today])
        env.makeSeries(title: "C", weekdays: [tomorrow])
        let x = env.makeSeries(title: "X", weekdays: [today])
        env.makeSeries(title: "D", weekdays: [tomorrow])

        saveForm(env, series: x, sourceSortedItems: env.routineItems(for: today)) {
            $0.weekdays.insert(tomorrow)
        }

        #expect(env.routineItems(for: tomorrow).map(\.title) == ["X", "C", "D"])
    }

    @Test("Removing a routine event from one weekday keeps it on its other weekdays")
    func removeFromOneWeekday() throws {
        let env = try TestEnvironment()
        let todayWeekday = env.weekday(daysFromToday: 0)
        let series = env.makeSeries(title: "Gym")

        env.context.removeRoutineEventSeries(
            [series],
            from: todayWeekday,
            todayStartOfDay: env.todayStartOfDay,
            ekEventStore: env.ekEventStore
        )

        #expect(series.weekdays(on: env.todaystamp) == Set(Weekday.allCases).subtracting([todayWeekday]))
        #expect(env.routineTitles(daysFromToday: 0).isEmpty)
        #expect(env.routineTitles(daysFromToday: 1) == ["Gym"])
        #expect(env.routineTitles(daysFromToday: -7) == ["Gym"])
    }

    @Test("Removing a routine event from its only weekday ends it, but past planners keep it")
    func removeFromOnlyWeekdayEndsSeries() throws {
        let env = try TestEnvironment()
        let todayWeekday = env.weekday(daysFromToday: 0)
        let series = env.makeSeries(title: "Gym", weekdays: [todayWeekday])

        env.context.removeRoutineEventSeries(
            [series],
            from: todayWeekday,
            todayStartOfDay: env.todayStartOfDay,
            ekEventStore: env.ekEventStore
        )

        #expect(env.routineTitles(daysFromToday: 0).isEmpty)
        #expect(env.routineTitles(daysFromToday: 7).isEmpty)
        #expect(env.routineTitles(daysFromToday: -7) == ["Gym"])
        #expect(seriesCount(env) == 1)
    }

    // MARK: - Ending & Deleting

    @Test("Ending a routine event removes it from today and later, but past planners keep it")
    func endingLeavesPastAlone() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")

        for day in [-2, -1, 0, 1] {
            env.occurrence(of: series, daysFromToday: day).ensureState()
        }
        setCompleted(env, env.occurrence(of: series, daysFromToday: -1), true)

        env.context.endRoutineEventSeries(
            [series],
            todayStartOfDay: env.todayStartOfDay,
            ekEventStore: env.ekEventStore
        )

        #expect(env.routineTitles(daysFromToday: -2) == ["Gym"])
        #expect(env.routineTitles(daysFromToday: -1) == ["Gym"])
        #expect(env.routineOccurrences(daysFromToday: -1).first?.isCompleted == true)
        #expect(env.routineTitles(daysFromToday: 0).isEmpty)
        #expect(env.routineTitles(daysFromToday: 1).isEmpty)

        let stateDays = Set(env.allPlannerStates().map(\.originDatestamp))
        #expect(stateDays == [env.datestamp(daysFromToday: -2), env.datestamp(daysFromToday: -1)])
        #expect(seriesCount(env) == 1)
        #expect(env.routineItems(for: env.weekday(daysFromToday: 0)).isEmpty)
    }

    @Test("Ending a routine event that never reached a past planner deletes it completely")
    func endingNewSeriesDeletesIt() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym", startDaysFromToday: 0)
        env.occurrence(of: series, daysFromToday: 0).ensureState()

        env.context.endRoutineEventSeries(
            [series],
            todayStartOfDay: env.todayStartOfDay,
            ekEventStore: env.ekEventStore
        )

        #expect(seriesCount(env) == 0)
        #expect((try env.context.fetchCount(FetchDescriptor<RoutineEventVersion>())) == 0)
        #expect((try env.context.fetchCount(FetchDescriptor<RoutineEventPlacement>())) == 0)
        #expect(env.allPlannerStates().isEmpty)
    }

    // MARK: - Placement In Planners

    @Test("Opening a planner places new routine events at the bottom, in routine order")
    func newOccurrencesGoToBottomInRoutineOrder() throws {
        let env = try TestEnvironment()
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"
        env.makeSeries(title: "A")
        env.makeSeries(title: "B")
        env.makeSeries(title: "C")

        env.openPlanner(daysFromToday: 0)

        #expect(env.plannerOrder(daysFromToday: 0) == ["Errand", "A", "B", "C"])
    }

    @Test("A routine event added later is placed next to its routine neighbors")
    func addedSeriesPlacedNearSiblings() throws {
        let env = try TestEnvironment()
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"
        let a = env.makeSeries(title: "A")
        let b = env.makeSeries(title: "B")
        env.openPlanner(daysFromToday: 0)

        // Insert "Between" between A and B in the routine.
        let between = env.makeSeries(title: "Between")
        let weekday = env.weekday(daysFromToday: 0)
        let aDate = try #require(a.placement(for: weekday)?.sortDate)
        let bDate = try #require(b.placement(for: weekday)?.sortDate)
        between.placement(for: weekday)?.move(to: aDate.addingTimeInterval(bDate.timeIntervalSince(aDate) / 2))

        env.openPlanner(daysFromToday: 0)

        #expect(env.plannerOrder(daysFromToday: 0) == ["Errand", "A", "Between", "B"])
    }

    @Test("A routine event added at the top of the routine is placed above its routine neighbor")
    func addedFirstSeriesPlacedAboveLowerSibling() throws {
        let env = try TestEnvironment()
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"
        let a = env.makeSeries(title: "A")
        env.makeSeries(title: "B")
        env.openPlanner(daysFromToday: 0)

        // Insert "First" above A in the routine.
        let first = env.makeSeries(title: "First")
        let weekday = env.weekday(daysFromToday: 0)
        let aDate = try #require(a.placement(for: weekday)?.sortDate)
        first.placement(for: weekday)?.move(to: aDate.addingTimeInterval(-60))

        env.openPlanner(daysFromToday: 0)

        #expect(env.plannerOrder(daysFromToday: 0) == ["Errand", "First", "A", "B"])
    }

    @Test("A routine event added later follows where its neighbor sits in the planner, not the routine")
    func addedSeriesFollowsSiblingPlannerPosition() throws {
        let env = try TestEnvironment()
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"
        env.makeSeries(title: "A")
        let b = env.makeSeries(title: "B")
        env.openPlanner(daysFromToday: 0)

        // The user drags B above the errand.
        let state = try #require(b.plannerState(on: env.todaystamp))
        state.setSortDate(env.time(daysFromToday: 0, hour: 1), in: env.todaystamp)

        // "Last" goes below B in the routine.
        env.makeSeries(title: "Last")

        env.openPlanner(daysFromToday: 0)

        #expect(env.plannerOrder(daysFromToday: 0) == ["B", "Last", "Errand", "A"])
    }

    @Test("Several routine events added later are each placed next to their routine neighbors")
    func severalAddedSeriesPlacedNearSiblings() throws {
        let env = try TestEnvironment()
        let a = env.makeSeries(title: "A")
        let b = env.makeSeries(title: "B")
        env.openPlanner(daysFromToday: 0)

        // Routine becomes: First, A, Middle, B, Last.
        let weekday = env.weekday(daysFromToday: 0)
        let aDate = try #require(a.placement(for: weekday)?.sortDate)
        let bDate = try #require(b.placement(for: weekday)?.sortDate)
        let first = env.makeSeries(title: "First")
        let middle = env.makeSeries(title: "Middle")
        env.makeSeries(title: "Last")
        first.placement(for: weekday)?.move(to: aDate.addingTimeInterval(-60))
        middle.placement(for: weekday)?.move(to: aDate.addingTimeInterval(bDate.timeIntervalSince(aDate) / 2))

        env.openPlanner(daysFromToday: 0)

        #expect(env.plannerOrder(daysFromToday: 0) == ["First", "A", "Middle", "B", "Last"])
    }

    @Test("Opening a planner again doesn't move routine events the user already arranged")
    func placedOccurrencesStayPut() throws {
        let env = try TestEnvironment()
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"
        let a = env.makeSeries(title: "A")
        env.makeSeries(title: "B")
        env.openPlanner(daysFromToday: 0)

        // The user drags A above the errand.
        let state = try #require(a.plannerState(on: env.todaystamp))
        state.setSortDate(env.time(daysFromToday: 0, hour: 1), in: env.todaystamp)

        env.openPlanner(daysFromToday: 0)

        #expect(env.plannerOrder(daysFromToday: 0) == ["A", "Errand", "B"])
    }

    @Test("Reordering the routine re-places upcoming planners but leaves past planners alone")
    func routineMoveOnlyAffectsUpcoming() throws {
        let env = try TestEnvironment()
        env.makeSeries(title: "A")
        env.makeSeries(title: "B")
        env.makeSeries(title: "C")

        env.openPlanner(daysFromToday: -1)
        env.openPlanner(daysFromToday: 0)

        // Drag C to the top of today's weekday routine and yesterday's weekday routine.
        for day in [0, -1] {
            let items = env.routineItems(for: env.weekday(daysFromToday: day))
            env.context.moveRoutineEventItem(from: 2, to: 0, sortedItems: items)
        }

        env.openPlanner(daysFromToday: -1)
        env.openPlanner(daysFromToday: 0)

        #expect(env.plannerOrder(daysFromToday: -1) == ["A", "B", "C"])
        #expect(env.plannerOrder(daysFromToday: 0) == ["C", "A", "B"])
    }

    @Test("Reordering the routine doesn't move completed or edited routine events in upcoming planners")
    func routineMoveSkipsCompletedAndEdited() throws {
        let env = try TestEnvironment()
        let a = env.makeSeries(title: "A")
        let b = env.makeSeries(title: "B")
        env.openPlanner(daysFromToday: 0)

        setCompleted(env, env.occurrence(of: a, daysFromToday: 0), true)
        env.occurrence(of: b, daysFromToday: 0).ensureCustomizedState().title = "B edited"

        let items = env.routineItems(for: env.weekday(daysFromToday: 0))
        env.context.moveRoutineEventItem(from: 1, to: 0, sortedItems: items)

        #expect(!env.occurrence(of: a, daysFromToday: 0).hasMovedInRoutineSincePlaced(todaystamp: env.todaystamp))
        #expect(!env.occurrence(of: b, daysFromToday: 0).hasMovedInRoutineSincePlaced(todaystamp: env.todaystamp))
    }

    // MARK: - Carry Over

    @Test("Flagged, incomplete routine events from past planners are carried to the top of today")
    func carryOverFlaggedRoutineEvents() throws {
        let env = try TestEnvironment()
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"
        let flagged = env.makeSeries(title: "Flagged")
        let completed = env.makeSeries(title: "Completed")
        let future = env.makeSeries(title: "Future")

        env.occurrence(of: flagged, daysFromToday: -2).ensureState().isFlagged = true

        setCompleted(env, env.occurrence(of: completed, daysFromToday: -2), true)
        env.occurrence(of: completed, daysFromToday: -2).ensureState().isFlagged = true

        env.occurrence(of: future, daysFromToday: 2).ensureState().isFlagged = true

        env.context.carryOverFlaggedEvents(todayService: env.todayService, ekEventStore: env.ekEventStore)

        let carried = try #require(flagged.plannerState(on: env.datestamp(daysFromToday: -2)))
        #expect(carried.belongs(toPlannerOn: env.todayStartOfDay))
        // The carried event leaves its past planner. The completed one (and unflagged ones) stay.
        #expect(env.routineTitles(daysFromToday: -2) == ["Completed", "Future"])
        #expect(env.routineTitles(daysFromToday: 2).contains("Future"))
        #expect(env.plannerOrder(daysFromToday: 0).prefix(2) == ["Flagged", "Errand"])
    }
}
