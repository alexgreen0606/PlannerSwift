# Naming Conventions

See `FileOrganization.md` for file names.

## Variables

Use names that describe what the object represents. Avoid generic terms like `event`, `item`, or `record`.

| Preferred | Meaning |
|-----------|---------|
| `plannerEvents` | Planner-owned `PlannerEvent` models |
| `ekEventItems` | `PlannerItem`s backed by EventKit events |
| `routineEventOccurrence` | One generated occurrence of a routine event series |

---

## Functions

Use parameter labels consistently.

| Type | Label |
|------|-------|
| `Weekday` | `for` |
| `Routine` | `for` |
| `DateInRegion` | `on` |

Examples:

```swift
events(for weekday: Weekday)
events(for routine: Routine)
events(on startOfDay: DateInRegion)
```

---

## Type Suffixes

| Suffix | Meaning | Examples |
|---|---|---|
| `View` | A SwiftUI `View`, `ToolbarContent`, or `UIViewRepresentable`. | `TripFormView`, `PlannerSearchToolbarView` |
| `LoaderView` | A view that queries or fetches data and passes the result to a content closure. | `PlannerContextLoaderView`, `TripsContextLoaderView` |
| `Loader` | An `ObservableObject` that fetches data for a loader view. | `PlannerEkEventLoader`, `CalendarMonthEkEventLoader` |
| `Service` | An `ObservableObject` injected through the environment. | `CalendarService`, `PlannerService` |
| `Store` | An observable object that holds shared UI state. | `PlannerCoverStore`, `CalendarMonthStore` |
| `Config` | A value describing how to present something. | `ConfirmationConfig`, `IconConfig` |
| `Layout` | An enum of layout constants, or a computed layout. | `PlannerLayout`, `CalendarMonthLayout` |
| `Data` | An enum of static seed or config data. | `RoutineData`, `ChecklistsData` |
| `Variant` | An enum choosing between variations of one view or value. | `LocationFormVariant`, `ToastPositionVariant`, `ChecklistItemFinanceVariant` |

---

## Context vs Details

Use the suffixes consistently.

### Context

A bundle of real data, as opposed to a protocol. It's used in two ways:

- **Loaded data**: what a loader produces for its content. `PlannerContext`, `PlannerItemContext`, `TripsContext`, `PlannerPreviewContext`.
- **Presentation state**: what a sheet or cover needs to present. `EventSheetContext`, `TripSheetContext`, `PlannerCoverContext`.

Don't use `Context` for new SwiftData models. The legacy models that did (`EKEventContext`, `RoutineEventContext`, `RoutineEventRecordContext`) are in `_Deprecated/`.

### Details

A protocol, or lightweight information described by one. The only `Details` protocols (`EventDetails`, `ListItemDetails`) belong to the legacy routine models and are in `_Deprecated/`.

---

## Drafts

Two kinds of draft use different word orders.

| Pattern | Kind | Used by | Examples |
|---|---|---|---|
| `Draft<Model>` | A `struct` holding a form's in-progress values. It is committed when the form saves. | Forms | `DraftChecklistItem`, `DraftPlannerEvent`, `DraftTrip` |
| `<Item>Draft` | An `@Observable` class conforming to `ListItemDraft`. It buffers inline edits to one list row. | `ListEngine` | `ChecklistItemDraft`, `PlannerItemDraft`, `RoutineEventItemDraft` |

---

## Constants

Static constants are `UPPER_SNAKE_CASE`, grouped in an enum or on the type that uses them.

```swift
enum Layout {
    static let TOOLBAR_HEIGHT: CGFloat = 65
}
```
