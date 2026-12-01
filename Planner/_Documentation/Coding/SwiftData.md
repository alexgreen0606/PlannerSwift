# SwiftData

## Property Order

Declare properties in the following order:

1. Identifiers
2. UI properties
3. Internal/private logic properties
4. Parent relationships
5. Sibling relationships
6. Child relationships
7. Initializers
8. Legacy properties (see below)

Example:

```swift

// Identifier
var id: UUID

// UI
var title: String

// Internal
var sortIndex: Int

// Parent
var planner: Planner?

// Sibling
var routine: Routine?

// Children
var checklistItems: [ChecklistItem]?
```

## Relationship Types

### Parent

The current model is owned by another model.

Deleting the parent deletes this model.

### Sibling

Two-way ownership.

Declare sibling relationships on the less common ("smaller") model whenever possible.

### Child

The current model owns another model.

Deleting this model deletes its children.

## Relationship Rules

### Always Set Both Sides of a Relationship

When creating or modifying relationships, always update **both** objects involved.

SwiftData may eventually synchronize inverse relationships, but relying on this behavior can lead to inconsistent in-memory state or subtle bugs. Explicitly setting both sides keeps relationships predictable and immediately accurate.

✔ Preferred

```swift
trip.events.append(event)
event.trip = trip
```

✔ Likewise, when removing a relationship

```swift
trip.events.removeAll { $0 == event }
event.trip = nil
```

This rule applies to all parent, child, and sibling relationships.

## Legacy Properties

A property from an old approach can't simply be deleted. CloudKit-backed models keep their fields, and migrations need to read the old data. Keep these properties at the bottom of the model, after the initializers, under a `// MARK: - Legacy` section. Start the section with a comment that says:

- what the old approach was and what replaced it,
- that new code must never read or write these properties,
- what to remove them along with.

```swift
@Model
class Planner {
    var datestamp: String = ""

    init(datestamp: String) { ... }

    // MARK: - Legacy

    // Old approach: per-weekday `Routine`s that copied their events into each planner.
    // Replaced by `RoutineEventSeries` and `RoutineEventPlannerState`. Never read or write these in new
    // code. They stay in the schema so existing CloudKit records still load and `migrateLegacyRoutines`
    // can convert them. Remove along with `_Deprecated/Routine_Original/`.

    // MARK: Sibling
    var routine: Routine?
}
```

Don't keep initializers for a legacy approach: nothing should create legacy data anymore. Legacy extension helpers that migrations still need go under a `// MARK: Legacy` label at the end of the type's extension. Code that still has to handle legacy data, such as a migration or a deduplication step, labels that block `// MARK: Legacy` with the same kind of comment.

The legacy models themselves live in `_Deprecated/`.

