import SwiftData
import SwiftUI

/// The health profile.
///
/// Allergies come first, above everything including the user's own name,
/// because they are the one thing on this screen that someone else might need
/// to read in a hurry. Life-threatening entries get a red treatment that
/// nothing else in the app uses.
struct HealthProfileView: View {
    @Query private var profiles: [HealthProfile]

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @State private var isEditingBasics = false
    @State private var editingAllergy: AllergyRecord?
    @State private var isAddingAllergy = false
    @State private var editingHistoryItem: MedicalHistoryItem?
    @State private var addingHistoryKind: MedicalHistoryKind?
    @State private var editingContact: EmergencyContact?
    @State private var isAddingContact = false

    @Query(sort: \Doctor.name) private var doctors: [Doctor]

    private var profile: HealthProfile {
        // The profile is created at launch in `RootView`; this keeps the view
        // total rather than optional.
        profiles.first ?? PersistenceController.profile(in: modelContext)
    }

    private var primaryDoctors: [Doctor] { doctors.filter(\.isPrimary) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                if !profile.allergies.isEmpty {
                    allergiesCard
                } else {
                    emptyAllergiesCard
                }

                if !profile.importantInformation.trimmed.isEmpty {
                    SectionCard(title: "Important information") {
                        Text(profile.importantInformation)
                            .font(.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                basicsCard
                historySection(.condition, title: "Medical history")
                historySection(.surgery, title: "Surgeries")
                historySection(.procedure, title: "Past procedures")
                historySection(.familyHistory, title: "Family history")

                if !primaryDoctors.isEmpty {
                    SectionCard(
                        title: "Primary providers",
                        footnote: "Marked as primary in your provider list."
                    ) {
                        ForEach(Array(primaryDoctors.enumerated()), id: \.element.id) { index, doctor in
                            NavigationLink {
                                DoctorDetailView(doctor: doctor)
                            } label: {
                                RecordRow(
                                    systemImage: "person.text.rectangle",
                                    tint: .blue,
                                    title: doctor.displayName,
                                    subtitle: doctor.subtitleLine.nilIfBlank
                                )
                            }
                            .buttonStyle(.plain)

                            if index < primaryDoctors.count - 1 { CardDivider() }
                        }
                    }
                }

                emergencyContactsCard

                if !profile.notes.trimmed.isEmpty {
                    SectionCard(title: "Notes") {
                        Text(profile.notes)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Health Profile")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditingBasics = true }
            }
        }
        .sheet(isPresented: $isEditingBasics) {
            HealthProfileEditor(profile: profile)
        }
        .sheet(isPresented: $isAddingAllergy) {
            AllergyEditor(allergy: nil, profile: profile)
        }
        .sheet(item: $editingAllergy) { allergy in
            AllergyEditor(allergy: allergy, profile: profile)
        }
        .sheet(item: $addingHistoryKind) { kind in
            MedicalHistoryEditor(item: nil, kind: kind, profile: profile)
        }
        .sheet(item: $editingHistoryItem) { item in
            MedicalHistoryEditor(item: item, kind: item.kind, profile: profile)
        }
        .sheet(isPresented: $isAddingContact) {
            EmergencyContactEditor(contact: nil, profile: profile)
        }
        .sheet(item: $editingContact) { contact in
            EmergencyContactEditor(contact: contact, profile: profile)
        }
    }

    // MARK: Allergies

    private var sortedAllergies: [AllergyRecord] {
        profile.allergies.sorted { lhs, rhs in
            let left = lhs.severity?.isCritical ?? false
            let right = rhs.severity?.isCritical ?? false
            if left != right { return left }
            if lhs.kind != rhs.kind { return lhs.kind == .medication }
            return lhs.substance < rhs.substance
        }
    }

    private var allergiesCard: some View {
        SectionCard(
            title: "Allergies",
            accessory: AnyView(
                Button("Add") { isAddingAllergy = true }
                    .font(.caption.weight(.medium))
            )
        ) {
            ForEach(Array(sortedAllergies.enumerated()), id: \.element.id) { index, allergy in
                Button {
                    editingAllergy = allergy
                } label: {
                    HStack(alignment: .top, spacing: AppSpacing.medium) {
                        Image(systemName: allergy.severity?.isCritical == true
                              ? "exclamationmark.triangle.fill"
                              : "exclamationmark.circle")
                            .foregroundStyle(allergy.severity?.tint ?? .secondary)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: AppSpacing.small) {
                                Text(allergy.displayName)
                                    .font(.body.weight(allergy.severity?.isCritical == true ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                if let severity = allergy.severity {
                                    StatusBadge(text: severity.displayName, tint: severity.tint)
                                }
                            }

                            if !allergy.reaction.trimmed.isEmpty {
                                Text(allergy.reaction)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            Text(allergy.kind.displayName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, AppSpacing.tiny)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens this allergy for editing")

                if index < sortedAllergies.count - 1 { CardDivider() }
            }
        }
    }

    private var emptyAllergiesCard: some View {
        SectionCard(title: "Allergies") {
            InlineEmptyState(
                message: EmptyStateCopy.profileAllergies.message,
                actionTitle: "Add an Allergy",
                action: { isAddingAllergy = true }
            )
        }
    }

    // MARK: Basics

    private var basicsCard: some View {
        SectionCard(
            title: "About you",
            accessory: AnyView(
                Button("Edit") { isEditingBasics = true }
                    .font(.caption.weight(.medium))
            )
        ) {
            if profile.isEmpty {
                InlineEmptyState(
                    message: "Nothing recorded yet. Your blood group and basic details are useful to have in one place.",
                    actionTitle: "Add Details",
                    action: { isEditingBasics = true }
                )
            } else {
                OptionalValueRow(label: "Name", value: profile.displayName.nilIfBlank)

                if let bloodGroup = profile.bloodGroup {
                    CardDivider()
                    LabeledValueRow(label: "Blood group", value: bloodGroup.displayName)
                }

                if let dateOfBirth = profile.dateOfBirth {
                    CardDivider()
                    LabeledValueRow(
                        label: "Date of birth",
                        value: profile.age.map { "\(Formatters.mediumDate(dateOfBirth)) · \($0)" }
                            ?? Formatters.mediumDate(dateOfBirth)
                    )
                }

                if let height = profile.heightCentimetres {
                    CardDivider()
                    LabeledValueRow(label: "Height", value: "\(Formatters.decimal(height, fractionDigits: 1)) cm")
                }
            }
        }
    }

    // MARK: History

    @ViewBuilder
    private func historySection(_ kind: MedicalHistoryKind, title: String) -> some View {
        let items = profile.historyItems(of: kind)

        SectionCard(
            title: title,
            accessory: AnyView(
                Button("Add") { addingHistoryKind = kind }
                    .font(.caption.weight(.medium))
            )
        ) {
            if items.isEmpty {
                InlineEmptyState(
                    message: "Nothing recorded.",
                    actionTitle: "Add",
                    action: { addingHistoryKind = kind }
                )
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    Button {
                        editingHistoryItem = item
                    } label: {
                        RecordRow(
                            systemImage: kind.symbolName,
                            tint: .accentColor,
                            title: item.displayName,
                            subtitle: item.summaryLine,
                            badge: item.isOngoing ? "Ongoing" : nil,
                            badgeTint: .orange
                        )
                    }
                    .buttonStyle(.plain)

                    if index < items.count - 1 { CardDivider() }
                }
            }
        }
    }

    // MARK: Contacts

    private var emergencyContactsCard: some View {
        SectionCard(
            title: "Emergency contacts",
            accessory: AnyView(
                Button("Add") { isAddingContact = true }
                    .font(.caption.weight(.medium))
            )
        ) {
            if profile.emergencyContacts.isEmpty {
                InlineEmptyState(
                    message: "No contacts recorded.",
                    actionTitle: "Add a Contact",
                    action: { isAddingContact = true }
                )
            } else {
                let contacts = profile.emergencyContacts.sorted { lhs, rhs in
                    if lhs.isPrimary != rhs.isPrimary { return lhs.isPrimary }
                    return lhs.name < rhs.name
                }

                ForEach(Array(contacts.enumerated()), id: \.element.id) { index, contact in
                    Button {
                        editingContact = contact
                    } label: {
                        RecordRow(
                            systemImage: "person.crop.circle",
                            tint: .accentColor,
                            title: contact.displayName,
                            subtitle: contact.summaryLine,
                            badge: contact.isPrimary ? "Primary" : nil,
                            badgeTint: .accentColor
                        )
                    }
                    .buttonStyle(.plain)

                    if index < contacts.count - 1 { CardDivider() }
                }
            }
        }
    }
}
