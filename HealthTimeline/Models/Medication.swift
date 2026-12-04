import Foundation
import SwiftData

/// A medication or supplement, and the whole of its history.
///
/// There is deliberately **one** record per course of treatment, carrying both
/// its start and its end. Stopping a medication sets `endDate` and `status` — it
/// never deletes anything, and the record keeps appearing in Past and on the
/// timeline. A medication restarted later is a new record, which is what makes
/// "I was on this twice" expressible.
///
/// Relationship convention used across this schema: the **array** side declares
/// `inverse:`, the to-one side is a plain optional property.
@Model
final class Medication {
    var id: UUID = UUID()

    var name: String = ""
    /// e.g. "atorvastatin" for a branded statin. Searched alongside `name`.
    var genericName: String = ""
    var kind: MedicationKind = MedicationKind.medication

    var doseAmount: Double?
    /// "mg", "IU", "ml", "tablet" — free text so unusual units are not blocked.
    var doseUnit: String = ""
    var frequency: DoseFrequency = DoseFrequency.onceDaily
    /// Used when `frequency == .custom`, e.g. "Two puffs morning and night".
    var frequencyDetail: String = ""
    var route: MedicationRoute = MedicationRoute.oral

    var startDate: Date = Date()
    var endDate: Date?
    var status: MedicationStatus = MedicationStatus.current

    var reasonForTaking: String = ""
    var reasonStopped: String = ""
    var sideEffects: String = ""
    var effectivenessNotes: String = ""
    var notes: String = ""
    /// Where it was dispensed. Free text — a pharmacy is not a care provider we
    /// need to model as an entity.
    var pharmacy: String = ""

    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    // MARK: Relationships

    var prescriber: Doctor?

    /// The appointment where this was started / stopped, when the user records
    /// one. This is what answers "what happened around the time I started X?".
    var startedAtAppointment: Appointment?
    var stoppedAtAppointment: Appointment?

    @Relationship(deleteRule: .nullify, inverse: \HealthDocument.medication)
    var documents: [HealthDocument] = []

    @Relationship(deleteRule: .nullify, inverse: \HealthNote.medication)
    var linkedNotes: [HealthNote] = []

    @Relationship(deleteRule: .nullify, inverse: \HealthObservation.relatedMedication)
    var relatedObservations: [HealthObservation] = []

    init(
        name: String = "",
        genericName: String = "",
        kind: MedicationKind = .medication,
        doseAmount: Double? = nil,
        doseUnit: String = "",
        frequency: DoseFrequency = .onceDaily,
        frequencyDetail: String = "",
        route: MedicationRoute = .oral,
        startDate: Date = Date(),
        endDate: Date? = nil,
        status: MedicationStatus = .current,
        reasonForTaking: String = "",
        reasonStopped: String = "",
        sideEffects: String = "",
        effectivenessNotes: String = "",
        notes: String = "",
        pharmacy: String = "",
        prescriber: Doctor? = nil
    ) {
        self.id = UUID()
        self.name = name
        self.genericName = genericName
        self.kind = kind
        self.doseAmount = doseAmount
        self.doseUnit = doseUnit
        self.frequency = frequency
        self.frequencyDetail = frequencyDetail
        self.route = route
        self.startDate = startDate
        self.endDate = endDate
        self.status = status
        self.reasonForTaking = reasonForTaking
        self.reasonStopped = reasonStopped
        self.sideEffects = sideEffects
        self.effectivenessNotes = effectivenessNotes
        self.notes = notes
        self.pharmacy = pharmacy
        self.prescriber = prescriber
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

// MARK: - Presentation

extension Medication {
    var displayName: String {
        name.isEmpty ? kind.displayName : name
    }

    /// "10 mg", "2000 IU", or "" when no dose was recorded.
    var doseDescription: String {
        let amount = doseAmount.map { Formatters.decimal($0, fractionDigits: 2) }
        switch (amount, doseUnit.isEmpty) {
        case let (.some(value), false): return "\(value) \(doseUnit)"
        case let (.some(value), true): return value
        case (.none, false): return doseUnit
        case (.none, true): return ""
        }
    }

    var frequencyDescription: String {
        if frequency == .custom {
            return frequencyDetail.isEmpty ? DoseFrequency.custom.displayName : frequencyDetail
        }
        return frequency.displayName
    }

    /// "10 mg · Once daily" — the one-line summary used in lists and on the
    /// timeline.
    var summaryLine: String {
        [doseDescription, frequencyDescription]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var isActive: Bool { status.isActive }

    /// How long the course has run, open-ended while still active.
    var durationDescription: String {
        let end = endDate ?? Date()
        return Formatters.durationBetween(startDate, end, openEnded: endDate == nil)
    }

    /// Timeline kind for the start of this course.
    var startedEventKind: TimelineEventKind {
        kind == .supplement ? .supplementStarted : .medicationStarted
    }

    /// Timeline kind for the end of this course.
    var stoppedEventKind: TimelineEventKind {
        kind == .supplement ? .supplementStopped : .medicationStopped
    }

    /// Text a search query is matched against. Kept in one place so Search and
    /// the timeline agree about what "mentions Vitamin D" means.
    var searchableText: String {
        [
            name, genericName, doseUnit, frequencyDetail, reasonForTaking,
            reasonStopped, sideEffects, effectivenessNotes, notes, pharmacy,
            prescriber?.name ?? "", kind.displayName, status.displayName,
        ].joined(separator: " ")
    }
}

// MARK: - History

extension Medication {
    /// Stops the course without destroying anything. Called from the detail
    /// screen's Stop action and from the editor.
    func stop(on date: Date, reason: String = "", status: MedicationStatus = .stopped, at appointment: Appointment? = nil) {
        self.endDate = date
        self.status = status.isEnded ? status : .stopped
        if !reason.isEmpty { self.reasonStopped = reason }
        if let appointment { self.stoppedAtAppointment = appointment }
        self.updatedAt = Date()
    }

    /// Reverses a stop. The dates are cleared rather than kept so that an
    /// accidental stop leaves no phantom end on the timeline.
    func resume() {
        self.endDate = nil
        self.status = .current
        self.reasonStopped = ""
        self.stoppedAtAppointment = nil
        self.updatedAt = Date()
    }

    /// Validation shared by the editor and by any future importer. Returns the
    /// problems rather than throwing so the form can show them inline.
    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if name.trimmed.isEmpty {
            issues.append(.init(field: "Name", message: "Give this \(kind.displayName.lowercased()) a name."))
        }
        if let endDate, endDate < startDate {
            issues.append(.init(field: "End date", message: "The end date is before the start date."))
        }
        if status.isEnded, endDate == nil {
            issues.append(.init(field: "End date", message: "A \(status.displayName.lowercased()) \(kind.displayName.lowercased()) needs an end date."))
        }
        if status.isActive, endDate != nil {
            issues.append(.init(field: "Status", message: "This has an end date, so its status cannot be \(status.displayName.lowercased())."))
        }
        return issues
    }
}
