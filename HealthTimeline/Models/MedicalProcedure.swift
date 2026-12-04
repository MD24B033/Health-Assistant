import Foundation
import SwiftData

/// A procedure or a hospital stay.
///
/// One entity for both: a hospitalization is a procedure-shaped event that
/// happens to span days, so it adds `endDate` rather than a second model. The
/// distinction is carried by `kind`, which drives wording, icon and the
/// timeline event type.
@Model
final class MedicalProcedure {
    var id: UUID = UUID()

    var kind: ProcedureKind = ProcedureKind.procedure
    var name: String = ""
    var date: Date = Date()
    /// Discharge date for a hospitalization; normally nil for a procedure.
    var endDate: Date?

    var hospital: String = ""
    var reason: String = ""
    var findings: String = ""
    var outcome: String = ""
    var followUp: String = ""
    var followUpDate: Date?
    var notes: String = ""

    var createdAt: Date = Date()

    // MARK: Relationships

    var doctor: Doctor?

    @Relationship(deleteRule: .nullify, inverse: \HealthDocument.procedure)
    var documents: [HealthDocument] = []

    init(
        kind: ProcedureKind = .procedure,
        name: String = "",
        date: Date = Date(),
        endDate: Date? = nil,
        hospital: String = "",
        reason: String = "",
        findings: String = "",
        outcome: String = "",
        followUp: String = "",
        followUpDate: Date? = nil,
        notes: String = "",
        doctor: Doctor? = nil
    ) {
        self.id = UUID()
        self.kind = kind
        self.name = name
        self.date = date
        self.endDate = endDate
        self.hospital = hospital
        self.reason = reason
        self.findings = findings
        self.outcome = outcome
        self.followUp = followUp
        self.followUpDate = followUpDate
        self.notes = notes
        self.doctor = doctor
        self.createdAt = Date()
    }
}

extension MedicalProcedure {
    var displayName: String { name.trimmed.isEmpty ? kind.displayName : name }

    var eventKind: TimelineEventKind {
        kind == .hospitalization ? .hospitalization : .procedure
    }

    /// "City General · Dr Alvarez"
    var summaryLine: String {
        [hospital, doctor?.name ?? ""].filter { !$0.trimmed.isEmpty }.joined(separator: " · ")
    }

    /// "3 days" for a stay with a discharge date.
    var stayDescription: String? {
        guard kind == .hospitalization, let endDate else { return nil }
        return Formatters.durationBetween(date, endDate, openEnded: false)
    }

    var searchableText: String {
        [
            name, hospital, reason, findings, outcome, followUp, notes,
            kind.displayName, doctor?.name ?? "",
        ].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if name.trimmed.isEmpty {
            issues.append(.init(field: "Name", message: "Name this \(kind.displayName.lowercased())."))
        }
        if let endDate, endDate < date {
            issues.append(.init(field: "Discharge date", message: "The discharge date is before the admission date."))
        }
        return issues
    }
}
