import Foundation
import SwiftData

/// The user's relatively stable health facts — the things a clinician asks
/// before anything else.
///
/// Exactly one profile exists; `PersistenceController.profile(in:)` finds it or
/// creates it. Unlike every other record in the app the profile is not a point
/// in time, so it does not appear on the timeline.
///
/// Its children cascade on delete: an allergy has no meaning without the
/// profile it belongs to.
@Model
final class HealthProfile {
    var id: UUID = UUID()

    var displayName: String = ""
    var dateOfBirth: Date?
    var bloodGroup: BloodGroup?
    var heightCentimetres: Double?
    /// The free-text field for anything a first responder or new clinician
    /// should see. Shown prominently, above structured records.
    var importantInformation: String = ""
    var notes: String = ""

    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    // MARK: Relationships

    @Relationship(deleteRule: .cascade, inverse: \AllergyRecord.profile)
    var allergies: [AllergyRecord] = []

    @Relationship(deleteRule: .cascade, inverse: \MedicalHistoryItem.profile)
    var historyItems: [MedicalHistoryItem] = []

    @Relationship(deleteRule: .cascade, inverse: \EmergencyContact.profile)
    var emergencyContacts: [EmergencyContact] = []

    init(displayName: String = "") {
        self.id = UUID()
        self.displayName = displayName
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

extension HealthProfile {
    var age: Int? {
        guard let dateOfBirth else { return nil }
        return Calendar.current.dateComponents([.year], from: dateOfBirth, to: Date()).year
    }

    var medicationAllergies: [AllergyRecord] {
        allergies.filter { $0.kind == .medication }
    }

    /// Severe and life-threatening allergies, which the dashboard and the
    /// emergency card surface unprompted.
    var criticalAllergies: [AllergyRecord] {
        allergies
            .filter { ($0.severity?.isCritical ?? false) }
            .sorted { ($0.severity?.rawValue ?? "") < ($1.severity?.rawValue ?? "") }
    }

    func historyItems(of kind: MedicalHistoryKind) -> [MedicalHistoryItem] {
        historyItems
            .filter { $0.kind == kind }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    var primaryContact: EmergencyContact? {
        emergencyContacts.first(where: \.isPrimary) ?? emergencyContacts.first
    }

    /// True when the profile is still essentially blank, used to drive the
    /// "complete your profile" empty state.
    var isEmpty: Bool {
        displayName.trimmed.isEmpty && bloodGroup == nil && dateOfBirth == nil
            && importantInformation.trimmed.isEmpty && allergies.isEmpty
            && historyItems.isEmpty && emergencyContacts.isEmpty
    }

    var searchableText: String {
        [displayName, bloodGroup?.rawValue ?? "", importantInformation, notes]
            .joined(separator: " ")
    }
}

// MARK: - Allergies

/// An allergy or intolerance. Medication allergies are the subset that matters
/// most, so they are filterable via `kind` rather than stored separately.
@Model
final class AllergyRecord {
    var id: UUID = UUID()

    var substance: String = ""
    var kind: AllergyKind = AllergyKind.medication
    /// What happens — "hives", "anaphylaxis". The user's own words.
    var reaction: String = ""
    var severity: AllergySeverity?
    var notes: String = ""
    var createdAt: Date = Date()

    var profile: HealthProfile?

    init(
        substance: String = "",
        kind: AllergyKind = .medication,
        reaction: String = "",
        severity: AllergySeverity? = nil,
        notes: String = ""
    ) {
        self.id = UUID()
        self.substance = substance
        self.kind = kind
        self.reaction = reaction
        self.severity = severity
        self.notes = notes
        self.createdAt = Date()
    }
}

extension AllergyRecord {
    var displayName: String { substance.trimmed.isEmpty ? "Allergy" : substance }

    var summaryLine: String {
        [severity?.displayName ?? "", reaction]
            .filter { !$0.trimmed.isEmpty }
            .joined(separator: " · ")
    }

    var searchableText: String {
        [substance, reaction, notes, kind.displayName, severity?.displayName ?? ""]
            .joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        substance.trimmed.isEmpty
            ? [.init(field: "Substance", message: "Name what you are allergic to.")]
            : []
    }
}

// MARK: - Medical history

/// A condition, surgery, past procedure or family-history entry.
///
/// These are background facts rather than events the user is tracking — a past
/// surgery recorded here is context, whereas a surgery the user wants in their
/// chronology is a `MedicalProcedure`. Both exist because they answer different
/// questions.
@Model
final class MedicalHistoryItem {
    var id: UUID = UUID()

    var title: String = ""
    var kind: MedicalHistoryKind = MedicalHistoryKind.condition
    var date: Date?
    /// Approximate dates are common here ("around 2015"), so free text is kept
    /// alongside the optional exact date.
    var approximateDateText: String = ""
    /// For family history: "mother", "paternal grandfather".
    var relation: String = ""
    var notes: String = ""
    var isOngoing: Bool = false
    var createdAt: Date = Date()

    var profile: HealthProfile?

    init(
        title: String = "",
        kind: MedicalHistoryKind = .condition,
        date: Date? = nil,
        approximateDateText: String = "",
        relation: String = "",
        notes: String = "",
        isOngoing: Bool = false
    ) {
        self.id = UUID()
        self.title = title
        self.kind = kind
        self.date = date
        self.approximateDateText = approximateDateText
        self.relation = relation
        self.notes = notes
        self.isOngoing = isOngoing
        self.createdAt = Date()
    }
}

extension MedicalHistoryItem {
    var displayName: String { title.trimmed.isEmpty ? kind.displayName : title }

    var dateDescription: String {
        if let date { return Formatters.mediumDate(date) }
        if !approximateDateText.trimmed.isEmpty { return approximateDateText }
        return "Date not recorded"
    }

    var summaryLine: String {
        var parts: [String] = []
        if kind == .familyHistory, !relation.trimmed.isEmpty { parts.append(relation) }
        parts.append(dateDescription)
        if isOngoing { parts.append("Ongoing") }
        return parts.joined(separator: " · ")
    }

    var searchableText: String {
        [title, relation, notes, approximateDateText, kind.displayName].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        title.trimmed.isEmpty
            ? [.init(field: "Title", message: "Give this history item a title.")]
            : []
    }
}

// MARK: - Emergency contacts

@Model
final class EmergencyContact {
    var id: UUID = UUID()

    var name: String = ""
    var relationship: String = ""
    var phone: String = ""
    var email: String = ""
    var isPrimary: Bool = false
    var notes: String = ""
    var createdAt: Date = Date()

    var profile: HealthProfile?

    init(
        name: String = "",
        relationship: String = "",
        phone: String = "",
        email: String = "",
        isPrimary: Bool = false,
        notes: String = ""
    ) {
        self.id = UUID()
        self.name = name
        self.relationship = relationship
        self.phone = phone
        self.email = email
        self.isPrimary = isPrimary
        self.notes = notes
        self.createdAt = Date()
    }
}

extension EmergencyContact {
    var displayName: String { name.trimmed.isEmpty ? "Contact" : name }

    var summaryLine: String {
        [relationship, phone].filter { !$0.trimmed.isEmpty }.joined(separator: " · ")
    }

    var searchableText: String {
        [name, relationship, phone, email, notes].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if name.trimmed.isEmpty {
            issues.append(.init(field: "Name", message: "Name this contact."))
        }
        if phone.trimmed.isEmpty, email.trimmed.isEmpty {
            issues.append(.init(field: "Contact details", message: "Add a phone number or an email address."))
        }
        return issues
    }
}
