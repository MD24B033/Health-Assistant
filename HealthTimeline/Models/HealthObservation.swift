import Foundation
import SwiftData

/// A symptom or a general health observation, recorded at a moment in time.
///
/// Symptoms and observations are one entity because they carry the same fields
/// and belong in the same chronological stream; only `kind` differs. Everything
/// except `title` and `date` is optional, which is what makes the one-tap
/// logging flow possible — the user can save after typing four words.
@Model
final class HealthObservation {
    var id: UUID = UUID()

    var kind: ObservationKind = ObservationKind.symptom
    /// "Headache", "Slept badly", "Rash on left forearm".
    var title: String = ""
    var date: Date = Date()

    var severity: Severity?
    /// Minutes. Stored as a number so durations can be compared and charted.
    var durationMinutes: Int?
    /// "Left temple", "lower back".
    var bodyLocation: String = ""
    /// What the user suspects brought it on. Explicitly the user's own guess —
    /// never presented as a cause.
    var possibleTrigger: String = ""
    var notes: String = ""

    var createdAt: Date = Date()

    // MARK: Relationships

    /// A medication the user associates with this, e.g. a suspected side
    /// effect. Association only; the app never asserts causation.
    var relatedMedication: Medication?
    /// The appointment where this was raised with a provider.
    var discussedAt: Appointment?

    @Relationship(deleteRule: .nullify, inverse: \HealthDocument.observation)
    var documents: [HealthDocument] = []

    init(
        kind: ObservationKind = .symptom,
        title: String = "",
        date: Date = Date(),
        severity: Severity? = nil,
        durationMinutes: Int? = nil,
        bodyLocation: String = "",
        possibleTrigger: String = "",
        notes: String = "",
        relatedMedication: Medication? = nil,
        discussedAt: Appointment? = nil
    ) {
        self.id = UUID()
        self.kind = kind
        self.title = title
        self.date = date
        self.severity = severity
        self.durationMinutes = durationMinutes
        self.bodyLocation = bodyLocation
        self.possibleTrigger = possibleTrigger
        self.notes = notes
        self.relatedMedication = relatedMedication
        self.discussedAt = discussedAt
        self.createdAt = Date()
    }
}

extension HealthObservation {
    var displayTitle: String { title.trimmed.isEmpty ? kind.displayName : title }

    var eventKind: TimelineEventKind {
        kind == .symptom ? .symptom : .observation
    }

    /// "Moderate · 2h · Left temple"
    var summaryLine: String {
        var parts: [String] = []
        if let severity { parts.append(severity.displayName) }
        if let durationDescription { parts.append(durationDescription) }
        if !bodyLocation.trimmed.isEmpty { parts.append(bodyLocation) }
        return parts.joined(separator: " · ")
    }

    var durationDescription: String? {
        guard let durationMinutes, durationMinutes > 0 else { return nil }
        return Formatters.duration(minutes: durationMinutes)
    }

    var searchableText: String {
        [
            title, bodyLocation, possibleTrigger, notes, kind.displayName,
            severity?.displayName ?? "", relatedMedication?.name ?? "",
        ].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if title.trimmed.isEmpty {
            issues.append(.init(field: "Description", message: "Describe what you noticed."))
        }
        if let durationMinutes, durationMinutes < 0 {
            issues.append(.init(field: "Duration", message: "Duration cannot be negative."))
        }
        return issues
    }
}
