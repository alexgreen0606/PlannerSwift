# File Organization

How code is arranged *inside* files. See `FolderStructure.md` for which folder a file goes in.

## One Declaration Per File

Each file declares **one non-private top-level thing**: a type, a protocol, an extension, or a free function. The file is named after it.

A file may also contain:

1. **Extensions of its own type** (see below).
2. **`private` helpers used only by that declaration**: private subviews, shapes, `ViewModifier`s, extensions, constants, and functions.

✔ Allowed

```swift
// CalendarWeekRow.swift
struct CalendarWeekRowView: View { ... }

// MARK: - Day Cell

private struct CalendarDayCellView: View { ... }
```

✘ Avoid

```swift
// CalendarMonthGrid.swift
struct CalendarWeekView: View { ... }
struct CalendarMonthLoaderHostView: View { ... }
struct CalendarWeekID: Hashable { ... }
```

When a helper becomes useful outside its file, drop `private` and move it into its own file.

### One Consumer → Private in That Consumer

When a small type, protocol, function, or constant is used by exactly one file, declare it `private` in that file instead of giving it its own file. Put it below the primary declaration under a `// MARK: - <Name>` header.

- A protocol with a single conformer isn't needed: put its members directly in the conformer.
- If the type appears in the consumer's non-private API (an `init` parameter or a returned value), nest it in the consumer instead (`CalendarMonthStore.Content`, `ProximityRule.TodayProximity`).
- Substantial types keep their own file even with one consumer: views, loaders, services, builders, and the context types a loader produces.

✔ Preferred

```swift
// PlannerTabRoot.swift
struct PlannerTabRootView: View { ... }

// MARK: - Tab Mode

private enum PlannerTabMode: String { ... }
```

✘ Avoid

```swift
// PlannerTabMode.swift — used only by PlannerTabRoot.swift
enum PlannerTabMode: String { ... }
```

### Related Functions

Several public functions that belong together (such as overloads sharing private helpers) go in an `enum` namespace or a `static` extension, not in loose top-level functions.

```swift
// SortDateGenerator.swift
enum SortDateGenerator {
    static func plannerItemSortDate(...) -> Date { ... }
    static func plannerEventSortDate(...) -> Date { ... }

    private static func generateSortDate<Event>(...) -> Date { ... }
}
```

Factories that build a value of an existing type are `static` functions in an extension of that type:

```swift
// ConfirmationConfig+ChecklistItem.swift
extension ConfirmationConfig {
    static func deleteChecklistItem(...) -> ConfirmationConfig { ... }
    static func bulkDeleteChecklistItems(...) -> ConfirmationConfig { ... }
}
```

A single free function, with optional private helpers, may stay a top-level function in a file named after it (`tripDateRangeLabel.swift`, `generateSortIndex.swift`).

### Nested Types

A type that only exists to serve another type's API may be nested instead of getting its own file, such as an enum used as a property type or a UIKit view behind a `UIViewRepresentable`.

```swift
struct CurrencyTextFieldView: UIViewRepresentable {
    func makeUIView(context: Context) -> Field { ... }
}

// MARK: - UIKit Field

extension CurrencyTextFieldView {
    final class Field: UITextField { ... }
}
```

---

## Extensions

Where an extension lives depends on who declares the type and which feature the extension serves.

| Situation | Where it goes | Example |
|---|---|---|
| A type you declare, extended with its own core behavior | **The same file**, below the declaration, under `// MARK: - Extension Helpers` | `Planner.swift`, `RoutineEventOccurrence.swift` |
| A type you don't declare (Swift, SwiftUI, SwiftData, EventKit, …) | **Its own file**: `<Type>+<Feature>.swift` | `String+TimeExtraction.swift`, `ModelContext+Trip.swift` |
| A type you declare, extended for a different feature | **Its own file** in that feature's module: `<Type>+<Feature>.swift` | `Search/Extensions/Trip+Search.swift` |
| Predicates on a SwiftData model | **Its own file**: `Data/Predicates/<Model>+Predicates.swift` | `Trip+Predicates.swift` |

The `+<Feature>` suffix says why the extension isn't in the declaration's file. A bare `<Type>+.swift` is only for general-purpose helpers on a type you don't declare, such as `Core/Primitives+/String+.swift` or `Core/Persistence/ModelContext+.swift`.

Keep the declaration's file to one `extension` block for its helpers. Group its parts with inline `// MARK:` labels inside the block.

### View Modifiers

A custom modifier is an extension on `View`, so its file is `View+<Feature>.swift`. The public `extension View` comes first, followed by its private `ViewModifier` or container view.

```swift
// View+Confirmation.swift
extension View {
    func withConfirmation(...) -> some View {
        modifier(ConfirmationModifier(...))
    }
}

// MARK: - Modifier

private struct ConfirmationModifier: ViewModifier { ... }
```

---

## File Layout

Every file follows the same order:

1. The Xcode header comment, with the file's current name.
2. Imports, alphabetized. `MemberImportVisibility` is enabled, so import every module whose members the file uses.
3. The primary declaration.
4. `// MARK: - Extension Helpers`, then the type's extension (if it has one).
5. Private helper types, each under its own `// MARK: - <Name>` header.

## MARK Comments

### Sections vs. Labels

- `// MARK: - <Section>` (with a dash) starts a section and draws a divider in Xcode's jump bar.
- `// MARK: <Label>` (no dash) labels a spot inside a section or a body, such as `// MARK: Toggle` in a view builder, or `// MARK: Parent` / `// MARK: Children` in a model.

### Standard Sections

Use these names exactly, in this order, skipping the ones a type doesn't need.

**Views** (`View`, `ToolbarContent`, `ViewModifier`, `App`)

```swift
// MARK: - Body
// MARK: - Toolbars
// MARK: - View Builders
// MARK: - Functions
```

Every view has `// MARK: - Body` directly above `body`, even when it's the only section.

**Other types** (services, loaders, stores, engines)

```swift
// MARK: - Functions
// MARK: - Helpers         (private functions)
```

**`ModelContext` operations** (`Data/Operations/`)

```swift
// MARK: - CREATE
// MARK: - READ
// MARK: - UPDATE
// MARK: - DELETE
```

**The type's own extension**

```swift
// MARK: - Extension Helpers
```

A type or extension with several distinct groups of functions, such as the confirmation factories, may name its sections after those groups (`// MARK: - Single Delete`, `// MARK: - Bulk Delete Selections`).

---

## File Names

- A file is named after its declaration.
- A `View` or `ToolbarContent` drops its `View` suffix: `struct TripFormView` lives in `TripForm.swift`. Exception: `OnboardingScreenView.swift`, whose short name is taken by the `OnboardingScreen` enum.
- Extensions are named `<Type>+<Feature>.swift`, with `<Feature>` in `PascalCase` (`ModelContext+EventKit.swift`, not `ModelContext+eventKit.swift`).
- A file containing a single free function is named after the function, in `camelCase` (`tripDateRangeLabel.swift`).
- Match acronym casing to the type: `PlannerItemID.swift` for `PlannerItemID`.
- The numbered launch files in `App/` (`1_PlannerApp.swift`, …) are the only files with a prefix.
