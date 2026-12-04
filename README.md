# Timeline — a personal health record for iPhone

> **Native apps:** the Android app (Kotlin, Jetpack Compose) is in
> [`android/`](android/README.md). A Windows app (C# WinUI 3) is planned.
> [`app/`](app/README.md) holds an earlier web-app version. The Swift code
> below is the original iPhone-only version.

A local-first, native iOS app built on the idea that **your health is a timeline,
not a folder of documents**. Everything you record — a medication, a visit, a
result, a symptom — takes its place in one chronology and links to the records
around it.

SwiftUI · SwiftData · Swift Charts · LocalAuthentication · PhotosUI · PDFKit
iOS 18.0+ · Xcode 16+ · iPhone only

---

## Read this first: build status

**This project was written on Windows, where no Swift toolchain exists.** There
is no `swift`, `swiftc` or `xcodebuild` on the machine it was authored on, so
**it has never been compiled or run.** Nothing below should be read as "verified
working" — the §30 checklist at the end is a list of things *to check*, not
things that were checked.

What *was* done in place of a build:

| Check | Result |
|---|---|
| Brace / paren / bracket balance, all 56 files | balanced |
| Every capitalised reference resolves to a project or framework type | no unresolved symbols |
| Memberwise-init call sites: argument labels and declaration order | no mismatches |
| SwiftData relationship inverses: exactly one per relationship, no duplicates | 24 inverses, all unique |
| Risky API surface avoided deliberately | see "Compile-risk choices" below |

Expect to spend a little time on first build fixing small things a compiler
catches and a human reading does not — most likely candidates are SwiftUI
initialiser overloads and `ViewBuilder` inference.

### Opening it

```bash
open HealthTimeline.xcodeproj
```

The project uses Xcode 16's **file-system-synchronized groups**: the `.pbxproj`
references the `HealthTimeline/` folder rather than listing 56 files
individually, so files added on disk appear in the target automatically and
there is no stale file list to go wrong. If the hand-written project file does
not open, the recovery path is quick: create a new iOS App project named
`HealthTimeline` (SwiftUI, SwiftData off), delete its generated files, drag in
the `HealthTimeline/` folder, and set the four `INFOPLIST_KEY_*` usage strings
listed in `project.pbxproj`.

### Compile-risk choices

Written without a compiler, the code deliberately avoids constructs that fail in
ways only a build reveals:

- **No `#Predicate` beyond one trivial nil check.** Predicates cannot compare
  `Codable` enum properties or traverse relationships, and they fail at runtime
  rather than at compile time. Queries narrow on dates; the rest is filtered in
  Swift. On a personal dataset this is free. (See `HomeView`, `SearchService`.)
- **No many-to-many relationships.** Every relationship is one-to-many with the
  inverse declared on the array side. This dodges SwiftData's many-to-many edge
  cases entirely — see "Relationships" below for how the brief's many-to-many
  requirements are met without them.
- **`NavigationLink { Destination() } label: { ... }`** everywhere, never
  `navigationDestination(for:)`, so no type needs `Hashable` conformance for
  routing.
- Model objects are **never** encoded directly (relationship cycles would
  recurse forever) — export goes through hand-written DTOs.

---

## Architecture

```
HealthTimeline/
├── App/              entry point, tab shell, app-lock gate, router
├── Models/           SwiftData @Model types + shared enums
├── Timeline/         the timeline engine (pure functions over the models)
├── Services/         persistence, app lock, search, export, attachments, errors
├── Components/       design system, reusable rows/cards/charts/form controls
├── Features/         one folder per feature: list, detail, editor
│   ├── Home/ Timeline/ Medications/ Health/ Profile/ Appointments/
│   ├── Labs/ Metrics/ Vaccinations/ Procedures/ Observations/ Notes/
│   └── Doctors/ Questions/ Documents/ Search/ QuickAdd/ Settings/
├── Utilities/        formatting, date/string helpers, date-range filter
└── Resources/        asset catalog
```

**There is no ViewModel layer, and that is a decision rather than an omission.**
SwiftData's `@Query` republishes views when the store changes; wrapping it in a
repository or an observable view model would cost exactly the automatic updates
that make the timeline live. Instead:

- **Views** own ephemeral UI state and read the store through `@Query`.
- **Presentation logic lives on the models** as computed properties
  (`summaryLine`, `durationDescription`, `searchableText`) so a medication reads
  the same way in a list, on the timeline and in search.
- **Non-trivial logic lives in pure, testable types** —
  `TimelineBuilder`, `LabSeriesBuilder`, `MetricSeriesBuilder`, `SearchService`,
  `ExportService` are all free functions over values, with no store access.
- **Editors stage their edits in local `@State`** and write to the model only on
  Save, so Cancel genuinely cancels. (Binding a form straight to a `@Model`
  through `@Bindable` mutates the stored object as the user types, leaving
  nothing for Cancel to undo.)

---

## The timeline

`TimelineEntry` is a **value type computed on demand, not a stored entity.**

The obvious design — a persisted `TimelineEvent` row written alongside each
record — means every create, edit and delete has to keep two things in step, and
any path that misses one leaves the timeline quietly and permanently wrong.
Deriving the timeline from the records instead makes "the timeline updates
automatically" true by construction: there is no second copy to drift.
`TimelineReference` keeps the link back to the real object that a stored event
would have given us, so a row still opens the record it describes.

`TimelineProvider` holds the nine `@Query` declarations once and hands built
entries to its content, so the Timeline tab, the Home dashboard and the "Around
this time" section on every detail screen all share one source.

Two editorial decisions, both for readability rather than convenience:

1. **Measurements collapse to one row per day.** Someone weighing themselves
   each morning would otherwise bury a year of appointments under 365 rows.
2. **A document linked to another record gets no row of its own** — it already
   appears on the record it documents. Unlinked documents *do* get a row, so
   nothing is invisible.

`TimelineBuilder.context(around:)` is what turns the app from a set of lists
into a history: every detail screen shows what else was happening within 30 days
of that record, which is how "what happened around the time I started this
medication?" gets answered.

---

## Data model

15 `@Model` types. Dates are `Date`, every enum is `String`-backed and `Codable`
(raw values are part of the storage contract), and every record carries a `UUID`.

| Entity | Notes |
|---|---|
| `HealthProfile` | Singleton. Cascades to its children. |
| `AllergyRecord`, `MedicalHistoryItem`, `EmergencyContact` | Profile children. |
| `Medication` | Medications **and** supplements, separated by `kind`. |
| `Doctor` | Provider; its page is built entirely from inverse relationships. |
| `Appointment` | The hub most other records hang off. |
| `DoctorQuestion` | Lives outside appointments so it can be written weeks early. |
| `HealthObservation` | Symptoms **and** observations, separated by `kind`. |
| `LabResult` | One measured value, carrying its own unit and range. |
| `MetricEntry` | Every metric, built-in or user-defined. |
| `Vaccination` | One record per dose. |
| `MedicalProcedure` | Procedures **and** hospital stays, separated by `kind`. |
| `HealthNote` | The schema's escape hatch. |
| `HealthDocument` | A file plus what it belongs to. |

### Consolidations, and why

The brief's entity list named `Symptom`/`HealthObservation`,
`Procedure`/`Hospitalization`, `Medication`/`Supplement` and `LabTest`/`LabResult`
separately. Each pair is one entity here:

- **`Medication` covers supplements.** Identical fields; a user thinks of them
  differently, which is a presentation concern, not a storage one.
- **`HealthObservation` covers symptoms.** Same fields, same chronological
  stream.
- **`MedicalProcedure` covers hospitalizations.** A stay is a procedure-shaped
  event that spans days, so it adds `endDate` rather than a second model.
- **There is no `LabTest` entity.** This is the substantive one. A `LabTest`
  parent owning many results has to be found-or-created on every entry, which is
  the classic source of near-duplicate rows (`HbA1c` vs `HbA1C`), and it forces
  one shared unit and reference range on measurements whose range legitimately
  differs between labs and over time. Instead every result carries its full
  context, and series are grouped at read time by `canonicalKey` — a
  punctuation- and case-folded form of the test name. Trends become a read-time
  concern that no write can corrupt.
- **`MedicationEvent` is not needed** because one `Medication` record carries
  both its start and its end, and `TimelineBuilder` emits two rows from it. This
  is what makes stopping a medication *add* to the history rather than mutate a
  row, and what makes "I was on this twice" expressible as two records.

### Relationships

One convention throughout: **the array side declares `inverse:`, the to-one side
is a plain optional.** 24 relationships, all one-to-many, each with exactly one
inverse.

The brief asked for several many-to-many links. Each is modelled as a pair of
*semantic* one-to-many relationships instead, which turns out to carry more
meaning, not less:

- Appointment ↔ Medication becomes `medicationsStarted` and
  `medicationsStopped` (via `Medication.startedAtAppointment` /
  `stoppedAtAppointment`) — which is what actually answers "what changed at this
  visit?"
- Appointment ↔ Symptom becomes `HealthObservation.discussedAt`.
- Appointment ↔ LabResult becomes `LabResult.appointment`.
- Document ↔ everything becomes eight optional to-one links on `HealthDocument`,
  each with an inverse `documents` array on the other side. A document can be
  linked to several records at once.

### Migrations

`HealthSchemaV1: VersionedSchema` holds the model list, and
`HealthMigrationPlan: SchemaMigrationPlan` exists with empty stages. The point is
the structure: a future V2 is a second enum plus a `MigrationStage`, with the V1
shape still on record. Without it, the first non-lightweight change has nothing
to migrate *from*.

Metrics are designed to extend without migration: `MetricKind` has a `custom`
case whose name lives on the record, and the unit is stored per row. Promoting a
custom metric to a built-in later is purely additive — old rows keep working.

---

## Navigation

Five tabs, each its own `NavigationStack`:

**Home** (dashboard) · **Timeline** (the universal chronology) ·
**Health** (hub to all twelve record types) · **Documents** (the vault) ·
**Search** (`role: .search`)

A quick-add button sits in every tab's toolbar. `AppRouter` handles only what
crosses tab boundaries — which tab is showing, and the global add flow.

The Health tab is a hub rather than a sixth list because the alternative is a
tab bar with twelve items or records buried three levels deep.

---

## Privacy

- **Local-first and local-only.** `cloudKitDatabase: .none`. No account, no
  server, no sync.
- **No network code.** The app makes no requests; it works in airplane mode.
- **No analytics, no advertising.**
- **App Lock** (`AppLockService`) is off by default — a health app that demands
  biometrics before you have put anything in it is hostile. Turning it on
  requires one successful authentication first, so a user whose biometrics do not
  work cannot lock themselves out. It uses `deviceOwnerAuthentication`, not the
  biometrics-only policy, so a failed Face ID falls back to the passcode. A
  configurable grace period means a trip to Photos to attach a scan does not cost
  another unlock. The lock is a real gate: while locked the content view is not
  in the hierarchy at all, so nothing renders behind it and no `@Query` runs.
- **No automated interpretation.** Where a lab value is compared against a
  reference range, that is arithmetic against the range *the user typed in*, and
  `ReferenceComparison` is labelled as such in the UI ("Within recorded range",
  "Shaded band is the reference range recorded with your results"). Recorded
  value, reference range and user notes are visually separate on every screen.
  Change indicators are a neutral arrow and a number — never a colour implying
  better or worse.

---

## Export and import

`ExportService` produces a zip containing:

- `health-record.json` — every record, **with relationships preserved as IDs**
  rather than nested copies. A medication's `prescriberID` names an entry in
  `doctors`; a document's `appointmentID` names an entry in `appointments`.
  Nothing is duplicated.
- Six CSVs for spreadsheets (explicitly a convenience; the JSON is the complete
  record).
- `documents/` — the original files, each named with the ID of its JSON entry.
- `README.md` explaining the structure.

Zipping uses `NSFileCoordinator`'s `.forUploading` option — the documented way to
archive a directory on iOS without a third-party library. The export runs on a
background `ModelContext` so megabytes of attachments do not block the main
actor.

**Import** is not implemented, as specified (§23 asks only that it remain
possible). What makes it possible: `ExportDTOs.swift` is a standalone, versioned
definition of the portable form, every record carries a stable `UUID`, and links
are ids — so an importer is "insert everything, then resolve ids in a second
pass". The storage layer is not hard-coded against it: `PersistenceController`
owns container creation and exposes `storeURL`.

---

## Accessibility

- **Dynamic Type** throughout, including layouts that *change* at accessibility
  sizes rather than just scaling: `LabeledValueRow` switches from side-by-side to
  stacked, `TimelineRow` abandons its fixed-width date gutter, `RecordRow` drops
  its icon. Spacing is fixed rather than scaled — letting gaps grow with the text
  is what breaks large-text layouts.
- **VoiceOver**: every composite row is one element with a written label, badges
  combine, decorative icons are hidden, and charts — which VoiceOver cannot
  read — carry their recent values as an accessibility value in words.
- **Dark mode** via semantic colours and a two-appearance accent colour. No
  hard-coded light-mode backgrounds.
- Selection states expose `.isSelected`.

---

## Error handling

`AppError` covers every user-facing failure, each case carrying a message, a
reason and a recovery suggestion. The rule it exists to enforce: **health
information is never silently discarded.**

- `PersistenceController.save` throws a typed error; no user edit uses
  `try? context.save()`.
- A failed save leaves the editor open with the user's typing intact.
- **If the store cannot be opened at launch, the app still starts** on an
  in-memory store and says so permanently and prominently on the dashboard.
  Crashing instead would leave the user unable to read the warning or reach
  Export.
- A document whose bytes are missing is labelled as missing, not shown as a blank
  tile — and is listed by name in the export's README.
- Multi-file import handles each file independently: one bad file does not
  discard the ones that read fine.
- Validation returns `[ValidationIssue]` rather than throwing, so a form shows
  every problem at once, and only after Save is first tapped.
- Duplicate medications **warn but never block** — starting the same medication
  again later is normal and must stay possible.

---

## Sample data

`Services/SampleData.swift` is **entirely inside `#if DEBUG`**, as is the
Developer Tools screen that loads it. There is no flag, stale `UserDefaults` key
or mistaken call site by which demo data can reach a release build — the code is
not compiled into one.

The data is obviously fictional: the person is "Sample Patient (demo data)",
providers are "Dr A. Example", "Dr B. Placeholder", "Dr C. Specimen", and
clinics are "Fictional Heart Centre" and similar. It includes three years of
HbA1c (so the trend chart has a real series), six months of weekly weights,
twenty blood-pressure readings, six medications and supplements across all four
statuses, four appointments including one upcoming, a three-dose vaccination
course, a procedure and a hospital stay, five observations, four notes, five
questions across all three states, and seven documents with real bytes — one
deliberately unlinked, so the vault's "Not linked yet" section has content.

Dates are generated relative to today, so the dashboard always has something
recent and something upcoming.

---

## §30 quality bar — verification checklist

**None of these have been run.** They need Xcode and a simulator or device.
Load the sample record first: Settings ▸ Developer Tools ▸ Load Sample Health
Record.

| # | Check | Where |
|---|---|---|
| 1 | App launches | — |
| 2 | Data persists after relaunch | add a record, force-quit, reopen |
| 3 | Creating a medication works | Quick Add ▸ Medication |
| 4 | Editing a medication works | medication detail ▸ Edit |
| 5 | **Stopping a medication preserves its history** | detail ▸ Stop Taking → moves to Past, both start and stop rows on the timeline |
| 6 | Timeline updates automatically | add anything, switch to Timeline — no refresh |
| 7 | Appointments can be created | Quick Add ▸ Appointment |
| 8 | Symptoms can be logged quickly | Quick Add ▸ Symptom — type four words, Save |
| 9 | Lab results can be recorded | Quick Add ▸ Lab Result |
| 10 | Charts render | Labs ▸ HbA1c (3 points); Measurements ▸ Blood pressure (two series) |
| 11 | Documents can be attached | any detail ▸ Attachments ▸ Add Photo / Add File |
| 12 | Search finds records | search a medication name; expect hits across several groups |
| 13 | Health profile works | Health ▸ Health Profile; add an allergy, check the dashboard banner |
| 14 | Dark mode | toggle in the simulator |
| 15 | Dynamic Type | set to the largest accessibility size; check timeline rows and detail screens restack |
| 16 | App Lock | Settings ▸ Privacy & Security ▸ App Lock, then background and reopen |
| 17 | Export works | Settings ▸ Export ▸ Create Export; open the zip and confirm the JSON's ID links resolve |
| 18 | Empty states | delete all data; visit every list |
| 19 | No sample data in production | build Release; Developer Tools absent |
| 20 | Nothing sent externally | Instruments ▸ Network, or run in airplane mode |

Also worth checking, beyond the list: VoiceOver on the timeline and on a chart;
rotation; a cancelled Face ID prompt; importing an oversized file (>25 MB) to see
the typed error; and cancelling a document import to confirm no orphan record is
left behind.

---

## Routine (added Nov 2026)

A **Routine** tab, now the first tab and the one the app opens on, runs the
daily 05:30–22:00 schedule.

- `Features/Routine/RoutineCatalog.swift`: the timetable, habits and guide as
  plain values. Sprints and gym on Mon/Wed/Fri, easy cardio on Tue/Thu/Sat, a
  recovery walk on Sunday, and seven 90-minute study blocks plus a 20-minute
  recall each day. Editing the timetable needs no migration.
- `Models/RoutineDayLog.swift`: one `@Model` row per day holding the ticked
  item ids and the food spend. Added to `HealthSchemaV1`, which is safe because
  no store has shipped yet.
- `Services/RoutineNotificationService.swift`: repeating local notifications,
  one per item per weekday (45 requests, under the 64 limit). They follow the
  silent switch, so set the 05:30 wake-up in the Clock app as well.
- `Features/Routine/RoutineView.swift`: today's checklist with a now/next
  highlight, daily habits, food spend, study hours for the day and against the
  90-hour 10-day target, a reminders toggle, and a Guide screen covering gym,
  sprints, height, fat loss, tretinoin and the root-cause test list.

With six tabs, iOS puts the last ones under **More** on iPhone. Like the rest
of the app, this code has not been compiled yet.

## Known gaps

Stated plainly rather than left to be discovered:

- **Never compiled.** See the top of this file.
- **Import is architected but not implemented** (as specified).
- **No tests.** `TimelineBuilder`, `LabSeriesBuilder`, `MetricSeriesBuilder` and
  `SearchService` are pure functions written to be testable, but no test target
  exists — adding one would have been guesswork without a build to run it
  against.
- **No app icon.** `AppIcon.appiconset` is a valid empty 1024pt slot.
- **No HealthKit integration.** Out of scope for the brief, and it would be the
  first thing to reach for next.
- **No notifications** for upcoming appointments or due doses; they surface on
  the dashboard only.
- **Attachment ceiling of 25 MB per document**, enforced with a typed error.
- **Search is linear over all records.** Correct and instant for a personal
  record; it would need an index at a scale this app will not reach.
