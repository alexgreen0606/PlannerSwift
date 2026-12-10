# Folder Structure

The app is organized into three layers, plus two support folders. Code is grouped by **domain**, not by kind: a domain's models, services, loaders, and views all live together in its module.

```
Planner/
├── App/              App entry, launch sequence, and screens
├── Modules/          Domain modules (one folder per domain)
├── Core/             Domain-agnostic building blocks
├── _Deprecated/      Legacy code awaiting removal
└── _Documentation/   Coding and UI conventions
```

See `FileOrganization.md` for what goes *inside* a file (one declaration per file, extensions, MARKs).

## Dependency Rule

```
App  ──▶  Modules  ──▶  Core
```

- **App** may use anything.
- **Modules** may use Core and other modules.
- **Core** never references a module or a domain type (`Planner`, `PlannerEvent`, `Settings`, …).

If a Core file starts needing a domain type, it belongs in a module.

> Known exception: `Core/Persistence/ModelContext+LegacyEkEventMigration.swift` references `PlannerEvent` and `EKEventContext`. It is temporary and is removed along with `EKEventContext`.

## Where Does New Code Go?

1. **A form?** Put it in its domain's `Modules/<Domain>/Forms/`, no matter which screens present it (see [Forms](#forms)).
2. **Used by one screen only?** Put it in that screen under `App/Screens/<Screen>/`.
3. **Belongs to a single domain, or used by 2+ screens?** Put it in `Modules/<Domain>/`. This includes services and loaders.
4. **Knows nothing about the domain?** Put it in `Core/`.
5. **Replaced but still referenced?** Put it in `_Deprecated/`, and delete it once nothing uses it.

When screen code becomes shared (step 2 → step 3), move it into a module at that point.

---

## App

```
App/
├── 1_PlannerApp.swift          @main, model container, location services
├── 2_SettingsLoader.swift      Loads Settings
├── 3_EnvironmentLoader.swift   Creates services and injects them as environment objects
├── 4_Onboarding.swift          Onboarding gate, scene-phase and midnight hooks
├── 5_RootTabView.swift         Root tabs (Checklists, Trips, Planner)
├── Icons/                      Alternate app icons
└── Screens/
    ├── Checklist/
    ├── Folder/
    ├── Planner/                A single day's planner (opened as a full-screen cover)
    ├── PlannerTab/             The prominent Planner tab
    │   ├── List/               Upcoming planners / search results
    │   └── Calendar/           Vertically scrolling month grid
    ├── Routine/
    ├── Settings/
    └── Trip/
```

The numbered files run in launch order. They are the only files whose names don't match their type exactly.

### Screen Anatomy

Each screen has a `<Screen>Root.swift` and whichever of these subfolders it needs:

```
App/Screens/<Screen>/
├── <Screen>Root.swift
├── Components/   Views used only by this screen (a component with its own parts gets a folder,
│                 with a nested Components/ inside, e.g. PlannerChipSpread/Components/)
├── Loaders/      Loader views and loader objects used only by this screen
├── Types/        Plain structs, enums, and @Observable stores
├── Layout/       Layout constants
└── Extensions/   <Type>+<Feature>.swift extensions used only by this screen
```

Everything in a screen folder is used only by that screen. Screens have no `Forms/` folder: the forms they present live in modules.

When one screen switches between several views, as `PlannerTab` does between list and calendar, each view gets its own subfolder with the same optional subfolders inside.

---

## Modules

| Module | Responsibility |
|---|---|
| **Birthday** | Birthday calendar events matched to contacts (`PlannerBirthdayItem`, `BirthdayLabel`), and the contact form. |
| **Checklist** | Checklists, folders, and their items: model, predicates, operations, navigation, list drafts, deletion confirmations, and forms. |
| **Event** | The shared sort-date algorithm (`SortDateGenerator`). |
| **EventKit** | Access to the system calendar: `CalendarService`, `PlannerEkEventLoader`, `EkEventPlannerState` (Planner-only state for calendar events), and EventKit extensions. |
| **Location** | `Location` model, `LocationService` (device location), `LocationSearchService`, and the location form. |
| **Onboarding** | The onboarding flow: the shared screen layout, demo video player and button (`Views/`), each step (`Screens/`), and the looping demo videos (`Videos/`). |
| **Planner** | `Planner` (one day), plus `PlannerService` (list, search, and weather syncing), `PlannerCoverStore`, `TodayService`, `PlannerLoader`, and `PlannerHeader`. |
| **PlannerEvent** | `PlannerEvent` SwiftData model: predicates, operations, and flagging/carry-over. |
| **PlannerItem** | `PlannerItem`, the shared row model for planner events, calendar events, and routine occurrences. Includes the planner loaders (`PlannerContextLoader`, `PlannerItemContextLoader`, `EkEventPlannerStateLoader`) and the types they produce, item operations, deletion confirmations, adornments, the event form sheet, and the transfer events form. |
| **PlannerPreview** | The read-only day preview shared by the planner list and trip cards (`PlannerPreviewLoaderView`, `PlannerPreviewContext`, `PlannerPreviewContentView`). |
| **Routine** | Routines and their versioned event series (`RoutineEventSeries`, `RoutineEventVersion`, `RoutineEventPlacement`, `RoutineEventPlannerState`), the in-memory `RoutineEventOccurrence`, routine loaders, and the routine event and transfer forms. |
| **Search** | `SearchService`, search queries and results, per-domain search scoring extensions, and the search UI (`PlannerSearchWrapperView` for the search bar, `PlannerSearchToolbarView` for the filter, search, and reset buttons). |
| **Settings** | `Settings` model, app preferences (accent color, color scheme, homepage), and the settings forms (calendars, homepage, toggle transition). |
| **Trip** | `Trip` model, `TripsContextLoader`, deletion confirmation, the trip form, and trip UI helpers. |
| **Weather** | `PlannerWeather` model, `PlannerWeatherService`, `PlannerWeatherPrefetcherView` (keeps the forecast window stored), the read-only `PlannerWeatherLoader`, and weather views. |

### Module Anatomy

Each module uses whichever of these subfolders it needs:

```
Modules/<Domain>/
├── Data/
│   ├── Models/        SwiftData @Model types (with their own extensions in the same file)
│   ├── Predicates/    <Model>+Predicates.swift: static Predicate builders
│   ├── Operations/    ModelContext+<Domain>.swift: CREATE / READ / UPDATE / DELETE
│   │   └── _Advanced/ Multi-step operations, with _Helpers/ for their internals
│   └── Constants/     <Domain>Data enums of static seed or config data
├── Services/          ObservableObject services, injected via the environment
├── Loaders/           Loader views (and the ObservableObjects that back them)
├── Types/             Plain structs, enums, protocols, drafts, and the context types loaders produce
├── Extensions/        <Type>+<Feature>.swift extensions on types this module doesn't declare
├── Utilities/         Free functions and enum namespaces used by more than one file
├── Confirmations/     ConfirmationConfig+<Domain>.swift: deletion confirmation factories
├── Forms/             Forms and sheets that edit this domain (a form with parts gets a folder)
├── Views/             Reusable SwiftUI views (sub-features get their own folder)
├── UI/                User-facing copy: string constants and labels
├── Layout/            Layout constants
└── Navigation/        Navigation helpers
```

`Data/Operations/` holds `ModelContext` extensions. It isn't called `Modifiers` so it isn't confused with SwiftUI's `ViewModifier`.

### Forms

Every form lives in the `Forms/` folder of the domain it edits, however many screens present it. A form calls its domain's operations and uses its domain's drafts, and the screens that present it change over time (`TripForm` is opened from both the Trip screen and a Planner chip).

A form with parts gets a folder named after it, with its own kind folders inside:

```
Modules/Trip/Forms/TripForm/
├── TripForm.swift
├── Components/DateRangePicker.swift
└── Types/DraftTrip.swift
```

| Form | Module |
|---|---|
| `ContactForm` | Birthday |
| `ChecklistItemForm`, `TransferChecklistItemsForm` | Checklist |
| `LocationForm` | Location |
| `EventFormSheet`, `TransferEventsForm` | PlannerItem |
| `RoutineEventForm`, `TransferRoutineEventsForm` | Routine |
| `CalendarsForm`, `HomepageForm`, `ToggleTransitionForm` | Settings |
| `TripForm` | Trip |

Domain-agnostic form building blocks (`FormTitleField`, `FormNotesField`, `FormSaveButton`, …) stay in `Core/Views/_Forms/`.

---

## Core

Building blocks with no knowledge of the domain.

```
Core/
├── Configurations/          IconConfig, ToggleConfig
├── Layout/                  Shared layout constants (Layout)
├── Persistence/             ModelContext helpers (save, cleanup, migrations)
├── Primitives+/             Extensions on Swift/SwiftUI types (String+, View+, …)
├── Types/                   Shared enums (Month)
├── UI/                      Shared user-facing copy (UI)
├── Views/                   Base views (_Buttons, _Forms, _Text, icons, toolbars)
├── _Confirmation/           Confirmation dialogs: ConfirmationConfig and View+Confirmation
├── _Datestamps/             Datestamp ("yyyy-MM-dd") parsing, formatting, and math
├── _SortableTextfieldList/  Generic sortable, editable text-field list (ListEngine)
└── _Toasts/                 Toast presentation
```

---

## _Deprecated

Legacy code. Nothing new should depend on it.

| Item | Status |
|---|---|
| `ListItem_Original/EKEventContext.swift`, `CGColor+Hex.swift` | Still in the SwiftData schema. Blocked on every device having run `migrateLegacyEkEventPlannerEvents`. Remove together with the `eKEventContext` relationship on `PlannerEvent` and the legacy migrations in `Core/Persistence`. |
| `Routine_Original/` | The legacy routine models (`Routine`, `RoutineEvent`, `RoutineEventContext`, `RoutineEventRecordContext`), the `EventDetails` / `ListItemDetails` protocols they conform to, and `migrateLegacyRoutines`. The models are still in the SwiftData schema, and `migrateLegacyRoutines` still runs on launch. Live models reference them only from their `// MARK: - Legacy` sections (see `SwiftData.md`). To delete the folder, remove the legacy sections from `Planner` and `PlannerEvent`, the legacy record merge in `deduplicatePlanner`, the schema entries in `PlannerApp`, and the `migrateLegacyRoutines` call. |

---

## Folder Naming

- Folders are `PascalCase`. Use plural names for collections (`Services`, `Loaders`, `Views`).
- **Kind folders** (`Types`, `Views`, `Extensions`, …) are unprefixed.
- An **underscore prefix** marks a group or self-contained feature *inside* another folder:
  - Feature folders in Core: `_Datestamps`, `_Toasts`, `_SortableTextfieldList`.
  - Groups inside a kind folder: `Views/_Forms`, `Views/_Buttons`, `Views/_Text`, `Operations/_Advanced`.
- Forms live in an unprefixed `Forms/` kind folder in their module (`Modules/<Domain>/Forms/`). `Core/Views/_Forms/` is only for domain-agnostic form building blocks.
- A folder named after a single view (`TripForm/`, `LocationForm/`, `PlannerHeader/`) holds that view and its parts. It is unprefixed and contains its own kind folders (`Components/`, `Types/`).
