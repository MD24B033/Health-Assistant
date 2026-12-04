import Foundation
import SwiftUI

// MARK: - Shared vocabulary
//
// Every enum here is `String`-backed and `Codable` so SwiftData can persist it
// directly, and so that a future JSON import can round-trip it without a
// translation table. Raw values are treated as part of the storage contract:
// rename a `case`, never its `rawValue`.
//
// `displayName` is deliberately separate from `rawValue` so copy can change
// without a migration.

protocol HealthEnum: RawRepresentable, CaseIterable, Codable, Hashable, Identifiable
where RawValue == String {
    var displayName: String { get }
}

extension HealthEnum {
    var id: String { rawValue }
}

// MARK: - Medications and supplements

/// A medication and a supplement differ in how a user thinks about them, not in
/// what we need to store, so they share one model and are separated by `kind`.
enum MedicationKind: String, HealthEnum {
    case medication
    case supplement

    var displayName: String {
        switch self {
        case .medication: "Medication"
        case .supplement: "Supplement"
        }
    }

    var pluralName: String {
        switch self {
        case .medication: "Medications"
        case .supplement: "Supplements"
        }
    }

    var symbolName: String {
        switch self {
        case .medication: "pills.fill"
        case .supplement: "leaf.fill"
        }
    }
}

enum MedicationStatus: String, HealthEnum {
    case current
    case paused
    case stopped
    case discontinued

    var displayName: String {
        switch self {
        case .current: "Current"
        case .paused: "Paused"
        case .stopped: "Stopped"
        case .discontinued: "Discontinued"
        }
    }

    /// `true` when the item is part of what the user is taking right now, which
    /// is what the Home dashboard counts.
    var isActive: Bool {
        switch self {
        case .current, .paused: true
        case .stopped, .discontinued: false
        }
    }

    /// Statuses that imply an end date exists.
    var isEnded: Bool { !isActive }

    var tint: Color {
        switch self {
        case .current: .green
        case .paused: .orange
        case .stopped: .secondary
        case .discontinued: .secondary
        }
    }
}

enum MedicationRoute: String, HealthEnum {
    case oral
    case sublingual
    case topical
    case injection
    case inhaled
    case nasal
    case ophthalmic
    case otic
    case rectal
    case transdermal
    case other

    var displayName: String {
        switch self {
        case .oral: "Oral"
        case .sublingual: "Sublingual"
        case .topical: "Topical"
        case .injection: "Injection"
        case .inhaled: "Inhaled"
        case .nasal: "Nasal"
        case .ophthalmic: "Eye"
        case .otic: "Ear"
        case .rectal: "Rectal"
        case .transdermal: "Transdermal patch"
        case .other: "Other"
        }
    }
}

/// Free text is allowed for frequency, but these cover the common cases and keep
/// the data comparable across entries.
enum DoseFrequency: String, HealthEnum {
    case onceDaily
    case twiceDaily
    case threeTimesDaily
    case fourTimesDaily
    case everyOtherDay
    case weekly
    case monthly
    case asNeeded
    case custom

    var displayName: String {
        switch self {
        case .onceDaily: "Once daily"
        case .twiceDaily: "Twice daily"
        case .threeTimesDaily: "Three times daily"
        case .fourTimesDaily: "Four times daily"
        case .everyOtherDay: "Every other day"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .asNeeded: "As needed"
        case .custom: "Custom"
        }
    }
}

// MARK: - Observations

enum ObservationKind: String, HealthEnum {
    case symptom
    case observation

    var displayName: String {
        switch self {
        case .symptom: "Symptom"
        case .observation: "Observation"
        }
    }

    var symbolName: String {
        switch self {
        case .symptom: "waveform.path.ecg"
        case .observation: "eye"
        }
    }
}

/// Stored as a string rather than an `Int` so that inserting a level later does
/// not reinterpret existing rows.
enum Severity: String, HealthEnum {
    case mild
    case moderate
    case severe
    case verySevere

    var displayName: String {
        switch self {
        case .mild: "Mild"
        case .moderate: "Moderate"
        case .severe: "Severe"
        case .verySevere: "Very severe"
        }
    }

    /// 1...4, for charting and sorting only.
    var rank: Int {
        switch self {
        case .mild: 1
        case .moderate: 2
        case .severe: 3
        case .verySevere: 4
        }
    }

    var tint: Color {
        switch self {
        case .mild: .green
        case .moderate: .yellow
        case .severe: .orange
        case .verySevere: .red
        }
    }
}

// MARK: - Profile

enum BloodGroup: String, HealthEnum {
    case aPositive = "A+"
    case aNegative = "A-"
    case bPositive = "B+"
    case bNegative = "B-"
    case abPositive = "AB+"
    case abNegative = "AB-"
    case oPositive = "O+"
    case oNegative = "O-"

    var displayName: String { rawValue }
}

enum AllergyKind: String, HealthEnum {
    case medication
    case food
    case environmental
    case other

    var displayName: String {
        switch self {
        case .medication: "Medication"
        case .food: "Food"
        case .environmental: "Environmental"
        case .other: "Other"
        }
    }
}

enum AllergySeverity: String, HealthEnum {
    case mild
    case moderate
    case severe
    case lifeThreatening

    var displayName: String {
        switch self {
        case .mild: "Mild"
        case .moderate: "Moderate"
        case .severe: "Severe"
        case .lifeThreatening: "Life-threatening"
        }
    }

    var tint: Color {
        switch self {
        case .mild: .yellow
        case .moderate: .orange
        case .severe: .red
        case .lifeThreatening: .red
        }
    }

    /// Life-threatening allergies are surfaced on the dashboard and in the
    /// emergency card, so they get a distinct treatment.
    var isCritical: Bool { self == .severe || self == .lifeThreatening }
}

enum MedicalHistoryKind: String, HealthEnum {
    case condition
    case surgery
    case procedure
    case familyHistory

    var displayName: String {
        switch self {
        case .condition: "Condition"
        case .surgery: "Surgery"
        case .procedure: "Procedure"
        case .familyHistory: "Family history"
        }
    }

    var symbolName: String {
        switch self {
        case .condition: "heart.text.square"
        case .surgery: "scissors"
        case .procedure: "stethoscope"
        case .familyHistory: "person.3"
        }
    }
}

// MARK: - Questions

enum QuestionStatus: String, HealthEnum {
    case open
    case answered
    case archived

    var displayName: String {
        switch self {
        case .open: "Open"
        case .answered: "Answered"
        case .archived: "Archived"
        }
    }

    var symbolName: String {
        switch self {
        case .open: "circle"
        case .answered: "checkmark.circle.fill"
        case .archived: "archivebox"
        }
    }
}

// MARK: - Documents

enum DocumentCategory: String, HealthEnum {
    case labReport
    case prescription
    case imaging
    case doctorLetter
    case dischargeSummary
    case vaccinationCertificate
    case insurance
    case photo
    case other

    var displayName: String {
        switch self {
        case .labReport: "Lab report"
        case .prescription: "Prescription"
        case .imaging: "Imaging report"
        case .doctorLetter: "Doctor letter"
        case .dischargeSummary: "Discharge summary"
        case .vaccinationCertificate: "Vaccination certificate"
        case .insurance: "Insurance"
        case .photo: "Photo"
        case .other: "Other"
        }
    }

    var symbolName: String {
        switch self {
        case .labReport: "testtube.2"
        case .prescription: "doc.text"
        case .imaging: "xmark.triangle.circle.square"
        case .doctorLetter: "envelope"
        case .dischargeSummary: "doc.plaintext"
        case .vaccinationCertificate: "checkmark.seal"
        case .insurance: "shield"
        case .photo: "photo"
        case .other: "doc"
        }
    }
}

// MARK: - Procedures

enum ProcedureKind: String, HealthEnum {
    case procedure
    case hospitalization

    var displayName: String {
        switch self {
        case .procedure: "Procedure"
        case .hospitalization: "Hospitalization"
        }
    }

    var symbolName: String {
        switch self {
        case .procedure: "stethoscope"
        case .hospitalization: "building.2"
        }
    }
}

// MARK: - Metrics

/// Metric kinds are an enum for the built-ins plus a `custom` case whose name
/// lives on the record. Adding a built-in later is additive: old `custom` rows
/// keep working, so no migration is required.
enum MetricKind: String, HealthEnum {
    case weight
    case bloodPressure
    case heartRate
    case temperature
    case bloodGlucose
    case sleep
    case oxygenSaturation
    case respiratoryRate
    case steps
    case custom

    var displayName: String {
        switch self {
        case .weight: "Weight"
        case .bloodPressure: "Blood pressure"
        case .heartRate: "Heart rate"
        case .temperature: "Temperature"
        case .bloodGlucose: "Blood glucose"
        case .sleep: "Sleep"
        case .oxygenSaturation: "Oxygen saturation"
        case .respiratoryRate: "Respiratory rate"
        case .steps: "Steps"
        case .custom: "Custom metric"
        }
    }

    var symbolName: String {
        switch self {
        case .weight: "scalemass"
        case .bloodPressure: "heart.circle"
        case .heartRate: "heart.fill"
        case .temperature: "thermometer.medium"
        case .bloodGlucose: "drop.fill"
        case .sleep: "bed.double.fill"
        case .oxygenSaturation: "lungs.fill"
        case .respiratoryRate: "wind"
        case .steps: "figure.walk"
        case .custom: "chart.xyaxis.line"
        }
    }

    /// Suggested unit. The record stores its own unit so historical entries keep
    /// the unit they were recorded in even if this default changes.
    var defaultUnit: String {
        switch self {
        case .weight: "kg"
        case .bloodPressure: "mmHg"
        case .heartRate: "bpm"
        case .temperature: "°C"
        case .bloodGlucose: "mg/dL"
        case .sleep: "h"
        case .oxygenSaturation: "%"
        case .respiratoryRate: "breaths/min"
        case .steps: "steps"
        case .custom: ""
        }
    }

    /// Blood pressure is the one built-in that needs two numbers. Keeping this a
    /// property rather than a separate model means the chart and entry form can
    /// branch on it without a parallel type hierarchy.
    var usesSecondaryValue: Bool { self == .bloodPressure }

    var secondaryLabel: String? { self == .bloodPressure ? "Diastolic" : nil }
    var primaryLabel: String { self == .bloodPressure ? "Systolic" : "Value" }

    /// Number of decimals to show. Storage is always a `Double`.
    var fractionDigits: Int {
        switch self {
        case .weight, .temperature, .sleep: 1
        case .bloodPressure, .heartRate, .bloodGlucose, .oxygenSaturation, .respiratoryRate, .steps: 0
        case .custom: 1
        }
    }
}

// MARK: - Timeline

/// The filter vocabulary of the universal timeline. One case per kind of thing
/// that can appear, including the two sides of a medication's life.
enum TimelineEventKind: String, HealthEnum {
    case medicationStarted
    case medicationStopped
    case supplementStarted
    case supplementStopped
    case appointment
    case labResult
    case symptom
    case observation
    case measurement
    case vaccination
    case procedure
    case hospitalization
    case document
    case note

    var displayName: String {
        switch self {
        case .medicationStarted: "Medication started"
        case .medicationStopped: "Medication stopped"
        case .supplementStarted: "Supplement started"
        case .supplementStopped: "Supplement stopped"
        case .appointment: "Doctor appointment"
        case .labResult: "Lab result"
        case .symptom: "Symptom"
        case .observation: "Health observation"
        case .measurement: "Measurement"
        case .vaccination: "Vaccination"
        case .procedure: "Procedure"
        case .hospitalization: "Hospitalization"
        case .document: "Document"
        case .note: "Note"
        }
    }

    var symbolName: String {
        switch self {
        case .medicationStarted: "pills.fill"
        case .medicationStopped: "pills"
        case .supplementStarted: "leaf.fill"
        case .supplementStopped: "leaf"
        case .appointment: "stethoscope"
        case .labResult: "testtube.2"
        case .symptom: "waveform.path.ecg"
        case .observation: "eye"
        case .measurement: "chart.xyaxis.line"
        case .vaccination: "syringe"
        case .procedure: "scissors"
        case .hospitalization: "building.2"
        case .document: "doc.text"
        case .note: "note.text"
        }
    }

    var tint: Color {
        switch self {
        case .medicationStarted, .supplementStarted: .green
        case .medicationStopped, .supplementStopped: .secondary
        case .appointment: .blue
        case .labResult: .purple
        case .symptom: .orange
        case .observation: .teal
        case .measurement: .indigo
        case .vaccination: .mint
        case .procedure, .hospitalization: .pink
        case .document: .brown
        case .note: .cyan
        }
    }

    /// Coarse buckets used by the timeline filter sheet so the user is not asked
    /// to tick fourteen boxes.
    static let medicationGroup: [TimelineEventKind] = [
        .medicationStarted, .medicationStopped, .supplementStarted, .supplementStopped,
    ]
    static let careGroup: [TimelineEventKind] = [
        .appointment, .procedure, .hospitalization, .vaccination,
    ]
    static let recordGroup: [TimelineEventKind] = [
        .labResult, .measurement,
    ]
    static let personalGroup: [TimelineEventKind] = [
        .symptom, .observation, .note, .document,
    ]
}
