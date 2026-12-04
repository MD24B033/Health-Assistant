import SwiftData
import SwiftUI

/// Edits the profile's own fields. Allergies, history and contacts are
/// separate records with their own editors.
struct HealthProfileEditor: View {
    @Bindable var profile: HealthProfile

    @Environment(\.modelContext) private var modelContext

    @State private var displayName = ""
    @State private var dateOfBirth: Date?
    @State private var bloodGroup: BloodGroup?
    @State private var height: Double?
    @State private var importantInformation = ""
    @State private var notes = ""
    @State private var hasLoaded = false

    var body: some View {
        EditorScaffold(
            title: "Health Profile",
            validate: { [] },
            save: save
        ) {
            Section("About you") {
                TextField("Name", text: $displayName, prompt: Text("Used to greet you"))
                    .textInputAutocapitalization(.words)

                OptionalEnumPicker(title: "Blood group", selection: $bloodGroup)

                OptionalDateRow(
                    title: "Date of birth recorded",
                    date: $dateOfBirth,
                    defaultDate: Date().adding(months: -12 * 30)
                )

                DecimalField(title: "Height", value: $height, unit: "cm", prompt: "Optional")
            }

            Section {
                TextField(
                    "Important information",
                    text: $importantInformation,
                    prompt: Text("Conditions, devices, anything a clinician should know first"),
                    axis: .vertical
                )
                .lineLimit(3...10)
            } header: {
                Text("Important information")
            } footer: {
                Text("Shown prominently on your profile. Keep it to what matters most in a hurry.")
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(2...8)
            }
        }
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true

        displayName = profile.displayName
        dateOfBirth = profile.dateOfBirth
        bloodGroup = profile.bloodGroup
        height = profile.heightCentimetres
        importantInformation = profile.importantInformation
        notes = profile.notes
    }

    private func save() throws {
        profile.displayName = displayName.trimmed
        profile.dateOfBirth = dateOfBirth
        profile.bloodGroup = bloodGroup
        profile.heightCentimetres = height
        profile.importantInformation = importantInformation.trimmed
        profile.notes = notes.trimmed
        profile.updatedAt = Date()

        try PersistenceController.save(modelContext)
    }
}

// MARK: - Allergies

struct AllergyEditor: View {
    private let existing: AllergyRecord?
    private let profile: HealthProfile

    init(allergy: AllergyRecord?, profile: HealthProfile) {
        self.existing = allergy
        self.profile = profile
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @State private var substance = ""
    @State private var kind: AllergyKind = .medication
    @State private var reaction = ""
    @State private var severity: AllergySeverity?
    @State private var notes = ""
    @State private var hasLoaded = false

    var body: some View {
        EditorScaffold(
            title: existing == nil ? "New Allergy" : "Edit Allergy",
            validate: {
                AllergyRecord(substance: substance).validationIssues()
            },
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Allergy"
        ) {
            Section {
                TextField("Substance", text: $substance, prompt: Text("Penicillin"))
                    .textInputAutocapitalization(.words)

                EnumPicker(title: "Type", selection: $kind)

                TextField("Reaction", text: $reaction, prompt: Text("Hives, swelling, nausea"), axis: .vertical)
                    .lineLimit(1...3)

                OptionalEnumPicker(title: "Severity", selection: $severity)
            } header: {
                Text("Allergy")
            } footer: {
                Text(severity?.isCritical == true
                     ? "Severe and life-threatening allergies are shown on your dashboard and at the top of your profile."
                     : "Recording severity lets the app surface the most serious ones first.")
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let existing else { return }

        substance = existing.substance
        kind = existing.kind
        reaction = existing.reaction
        severity = existing.severity
        notes = existing.notes
    }

    private func save() throws {
        let target: AllergyRecord
        if let existing {
            target = existing
        } else {
            target = AllergyRecord()
            modelContext.insert(target)
            // Appending to the profile's array sets the inverse, so the
            // cascade delete rule applies to this record too.
            profile.allergies.append(target)
        }

        target.substance = substance.trimmed
        target.kind = kind
        target.reaction = reaction.trimmed
        target.severity = severity
        target.notes = notes.trimmed
        profile.updatedAt = Date()

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}

// MARK: - Medical history

struct MedicalHistoryEditor: View {
    private let existing: MedicalHistoryItem?
    private let kind: MedicalHistoryKind
    private let profile: HealthProfile

    init(item: MedicalHistoryItem?, kind: MedicalHistoryKind, profile: HealthProfile) {
        self.existing = item
        self.kind = kind
        self.profile = profile
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @State private var title = ""
    @State private var date: Date?
    @State private var approximateDateText = ""
    @State private var relation = ""
    @State private var notes = ""
    @State private var isOngoing = false
    @State private var hasLoaded = false

    var body: some View {
        EditorScaffold(
            title: existing == nil ? "New \(kind.displayName)" : "Edit \(kind.displayName)",
            validate: {
                MedicalHistoryItem(title: title, kind: kind).validationIssues()
            },
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Entry"
        ) {
            Section(kind.displayName) {
                TextField("Title", text: $title, prompt: Text(titlePrompt))
                    .textInputAutocapitalization(.sentences)

                if kind == .familyHistory {
                    TextField("Relation", text: $relation, prompt: Text("Mother, paternal grandfather"))
                        .textInputAutocapitalization(.words)
                }

                if kind == .condition {
                    Toggle("Ongoing", isOn: $isOngoing)
                }
            }

            Section {
                OptionalDateRow(
                    title: "Exact date known",
                    date: $date,
                    defaultDate: Date()
                )

                if date == nil {
                    TextField("Approximate date", text: $approximateDateText, prompt: Text("Around 2015, childhood"))
                }
            } header: {
                Text("When")
            } footer: {
                Text("Approximate is fine — most history is remembered that way.")
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...5)
            }
        }
        .onAppear(perform: loadOnce)
    }

    private var titlePrompt: String {
        switch kind {
        case .condition: "Hypertension"
        case .surgery: "Appendectomy"
        case .procedure: "Colonoscopy"
        case .familyHistory: "Type 2 diabetes"
        }
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let existing else { return }

        title = existing.title
        date = existing.date
        approximateDateText = existing.approximateDateText
        relation = existing.relation
        notes = existing.notes
        isOngoing = existing.isOngoing
    }

    private func save() throws {
        let target: MedicalHistoryItem
        if let existing {
            target = existing
        } else {
            target = MedicalHistoryItem()
            modelContext.insert(target)
            profile.historyItems.append(target)
        }

        target.title = title.trimmed
        target.kind = kind
        target.date = date
        target.approximateDateText = date == nil ? approximateDateText.trimmed : ""
        target.relation = kind == .familyHistory ? relation.trimmed : ""
        target.notes = notes.trimmed
        target.isOngoing = kind == .condition ? isOngoing : false
        profile.updatedAt = Date()

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}

// MARK: - Emergency contacts

struct EmergencyContactEditor: View {
    private let existing: EmergencyContact?
    private let profile: HealthProfile

    init(contact: EmergencyContact?, profile: HealthProfile) {
        self.existing = contact
        self.profile = profile
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @State private var name = ""
    @State private var relationship = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var isPrimary = false
    @State private var notes = ""
    @State private var hasLoaded = false

    var body: some View {
        EditorScaffold(
            title: existing == nil ? "New Contact" : "Edit Contact",
            validate: {
                EmergencyContact(name: name, phone: phone, email: email).validationIssues()
            },
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Contact"
        ) {
            Section("Contact") {
                TextField("Name", text: $name)
                    .textInputAutocapitalization(.words)
                TextField("Relationship", text: $relationship, prompt: Text("Partner, sibling"))
                    .textInputAutocapitalization(.words)
                TextField("Phone", text: $phone)
                    .keyboardType(.phonePad)
                TextField("Email", text: $email, prompt: Text("Optional"))
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Toggle("Primary contact", isOn: $isPrimary)
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let existing else { return }

        name = existing.name
        relationship = existing.relationship
        phone = existing.phone
        email = existing.email
        isPrimary = existing.isPrimary
        notes = existing.notes
    }

    private func save() throws {
        let target: EmergencyContact
        if let existing {
            target = existing
        } else {
            target = EmergencyContact()
            modelContext.insert(target)
            profile.emergencyContacts.append(target)
        }

        target.name = name.trimmed
        target.relationship = relationship.trimmed
        target.phone = phone.trimmed
        target.email = email.trimmed
        target.notes = notes.trimmed
        target.isPrimary = isPrimary

        // Only one primary contact, so setting this one clears the others.
        if isPrimary {
            for contact in profile.emergencyContacts where contact.id != target.id {
                contact.isPrimary = false
            }
        }
        profile.updatedAt = Date()

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
