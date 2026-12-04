import Foundation
import SwiftData

/// What a timeline row points at, so tapping it opens the real record rather
/// than a copy of its fields.
///
/// Each case carries the model object itself. Entries are rebuilt from the
/// store on every change, so a reference can never outlive or contradict the
/// record it came from.
enum TimelineReference {
    /// `started` distinguishes the two rows one medication produces.
    case medication(Medication, started: Bool)
    case appointment(Appointment)
    case labResult(LabResult)
    case observation(HealthObservation)
    /// A day's worth of readings, collapsed into one row.
    case measurements(day: Date, entries: [MetricEntry])
    case vaccination(Vaccination)
    case procedure(MedicalProcedure)
    case document(HealthDocument)
    case note(HealthNote)
}

/// One row of the universal health timeline.
///
/// **This is a value type, computed on demand — not a stored entity.** An
/// earlier design persisted `TimelineEvent` rows alongside each record, which
/// means every create, edit and delete has to keep two things in step, and any
/// missed path leaves the timeline quietly wrong. Deriving the timeline from
/// the records instead makes "the timeline updates automatically" true by
/// construction: there is no second copy to drift. `TimelineReference` keeps
/// the link back to the underlying object that a stored event would have given
/// us.
struct TimelineEntry: Identifiable {
    let id: String
    let date: Date
    let kind: TimelineEventKind
    /// The headline, e.g. "Medication started".
    let title: String
    /// The record, e.g. "Vitamin D · 2000 IU".
    let subtitle: String
    /// Optional third line, e.g. a reason or a note excerpt.
    let detail: String?
    /// Number of attached documents, shown as a paperclip count.
    let attachmentCount: Int
    let reference: TimelineReference
    /// Text this row is matched against when searching within the timeline.
    let searchableText: String

    var isUpcoming: Bool { date > Date() }
}

/// A year's worth of entries. The timeline's section structure, matching how
/// people recall health history — by year, then by day.
struct TimelineSection: Identifiable {
    /// `nil` for the Upcoming section, which is not a calendar year.
    let year: Int?
    let entries: [TimelineEntry]

    var id: String { year.map(String.init) ?? "upcoming" }
    var title: String { year.map(String.init) ?? "Upcoming" }
    var isUpcoming: Bool { year == nil }
}

/// The timeline's filter state. `kinds` empty means "all kinds" rather than
/// "no kinds", so a fresh filter shows everything.
struct TimelineFilter: Equatable {
    var kinds: Set<TimelineEventKind> = []
    var dateRange: DateRangeFilter = .all
    var customStart: Date = Date().adding(months: -3)
    var customEnd: Date = Date()
    var searchText: String = ""

    var isActive: Bool {
        !kinds.isEmpty || dateRange != .all || !searchText.trimmed.isEmpty
    }

    /// Count shown on the filter button.
    var activeCriteriaCount: Int {
        var count = 0
        if !kinds.isEmpty { count += 1 }
        if dateRange != .all { count += 1 }
        return count
    }

    mutating func toggle(_ kind: TimelineEventKind) {
        if kinds.contains(kind) {
            kinds.remove(kind)
        } else {
            kinds.insert(kind)
        }
    }

    mutating func reset() {
        kinds = []
        dateRange = .all
        searchText = ""
    }

    func accepts(_ entry: TimelineEntry) -> Bool {
        if !kinds.isEmpty, !kinds.contains(entry.kind) { return false }
        if !dateRange.contains(entry.date, customStart: customStart, customEnd: customEnd) {
            return false
        }
        let query = searchText.trimmed
        if !query.isEmpty, !entry.searchableText.matchesAllTokens(of: query) { return false }
        return true
    }
}
