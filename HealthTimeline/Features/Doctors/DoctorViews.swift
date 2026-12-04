import SwiftData
import SwiftUI

// MARK: - List

struct DoctorListView: View {
    @Query(sort: \Doctor.name) private var doctors: [Doctor]

    @State private var searchText = ""
    @State private var isAdding = false

    private var filtered: [Doctor] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return doctors }
        return doctors.filter { $0.searchableText.matchesAllTokens(of: query) }
    }

    private var primary: [Doctor] { filtered.filter(\.isPrimary) }
    private var others: [Doctor] { filtered.filter { !$0.isPrimary } }

    var body: some View {
        Group {
            if doctors.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.doctors.title,
                    message: EmptyStateCopy.doctors.message,
                    systemImage: EmptyStateCopy.doctors.systemImage,
                    actionTitle: "Add Provider",
                    action: { isAdding = true }
                )
            } else if filtered.isEmpty {
                NoSearchResultsView(query: searchText)
            } else {
                List {
                    if !primary.isEmpty {
                        Section("Primary") {
                            ForEach(primary) { doctor in
                                NavigationLink {
                                    DoctorDetailView(doctor: doctor)
                                } label: {
                                    DoctorRow(doctor: doctor)
                                }
                            }
                        }
                    }

                    if !others.isEmpty {
                        Section(primary.isEmpty ? "Providers" : "Other providers") {
                            ForEach(others) { doctor in
                                NavigationLink {
                                    DoctorDetailView(doctor: doctor)
                                } label: {
                                    DoctorRow(doctor: doctor)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Providers")
        .searchable(text: $searchText, prompt: "Search providers")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { isAdding = true } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            DoctorEditor(doctor: nil)
        }
    }
}

struct DoctorRow: View {
    let doctor: Doctor

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            RecordIcon(systemName: "person.text.rectangle", tint: .blue)

            VStack(alignment: .leading, spacing: 3) {
                Text(doctor.displayName)
                    .font(.body.weight(.medium))

                if !doctor.subtitleLine.isEmpty {
                    Text(doctor.subtitleLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !doctor.appointments.isEmpty {
                    Text(Formatters.count(doctor.appointments.count, "appointment"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if !doctor.openQuestions.isEmpty {
                StatusBadge(
                    text: "\(doctor.openQuestions.count)",
                    tint: .teal,
                    systemImage: "questionmark"
                )
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

/// A provider's page, showing their related health history.
///
/// This is the relationship model paying off: nothing here is stored on
/// `Doctor` itself — the appointments, prescriptions, procedures and documents
/// are all reached through inverse relationships.
struct DoctorDetailView: View {
    @Bindable var doctor: Doctor

    @State private var isEditing = false

    private var appointments: [Appointment] {
        doctor.appointments.sorted { $0.date > $1.date }
    }

    private var medications: [Medication] {
        doctor.prescribedMedications.sorted { $0.startDate > $1.startDate }
    }

    private var procedures: [MedicalProcedure] {
        doctor.procedures.sorted { $0.date > $1.date }
    }

    private var documents: [HealthDocument] {
        doctor.documents.sorted { $0.documentDate > $1.documentDate }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                SectionCard(title: "Provider") {
                    if !doctor.specialty.trimmed.isEmpty {
                        LabeledValueRow(label: "Specialty", value: doctor.specialty)
                    }
                    if !doctor.organization.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Organization", value: doctor.organization)
                    }
                    if !doctor.phone.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Phone", value: doctor.phone)
                    }
                    if !doctor.email.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Email", value: doctor.email)
                    }
                    if !doctor.address.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Address", value: doctor.address, valueIsMultiline: true)
                    }
                    if doctor.isPrimary {
                        CardDivider()
                        StatusBadge(text: "Primary provider", tint: .blue, systemImage: "star.fill")
                    }
                }

                if !doctor.notes.trimmed.isEmpty {
                    SectionCard(title: "Notes") {
                        Text(doctor.notes)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !doctor.openQuestions.isEmpty {
                    SectionCard(
                        title: "Open questions",
                        footnote: "Bring these to your next visit."
                    ) {
                        ForEach(Array(doctor.openQuestions.enumerated()), id: \.element.id) { index, question in
                            Text(question.text)
                                .font(.body)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, AppSpacing.tiny)

                            if index < doctor.openQuestions.count - 1 { CardDivider() }
                        }
                    }
                }

                if !appointments.isEmpty {
                    SectionCard(title: "Appointments") {
                        ForEach(Array(appointments.enumerated()), id: \.element.id) { index, appointment in
                            NavigationLink {
                                AppointmentDetailView(appointment: appointment)
                            } label: {
                                RecordRow(
                                    systemImage: "stethoscope",
                                    tint: .blue,
                                    title: Formatters.mediumDate(appointment.date),
                                    subtitle: appointment.reason.nilIfBlank ?? appointment.assessment.nilIfBlank,
                                    badge: appointment.isUpcoming ? "Upcoming" : nil,
                                    badgeTint: .blue
                                )
                            }
                            .buttonStyle(.plain)

                            if index < appointments.count - 1 { CardDivider() }
                        }
                    }
                }

                if !medications.isEmpty {
                    SectionCard(title: "Prescribed") {
                        ForEach(Array(medications.enumerated()), id: \.element.id) { index, medication in
                            NavigationLink {
                                MedicationDetailView(medication: medication)
                            } label: {
                                MedicationRow(medication: medication)
                            }
                            .buttonStyle(.plain)

                            if index < medications.count - 1 { CardDivider() }
                        }
                    }
                }

                if !procedures.isEmpty {
                    SectionCard(title: "Procedures") {
                        ForEach(Array(procedures.enumerated()), id: \.element.id) { index, procedure in
                            NavigationLink {
                                ProcedureDetailView(procedure: procedure)
                            } label: {
                                ProcedureRow(procedure: procedure)
                            }
                            .buttonStyle(.plain)

                            if index < procedures.count - 1 { CardDivider() }
                        }
                    }
                }

                if !documents.isEmpty {
                    SectionCard(title: "Documents") {
                        ForEach(Array(documents.enumerated()), id: \.element.id) { index, document in
                            NavigationLink {
                                DocumentDetailView(document: document)
                            } label: {
                                AttachmentRow(document: document)
                            }
                            .buttonStyle(.plain)

                            if index < documents.count - 1 { CardDivider() }
                        }
                    }
                }

                if appointments.isEmpty, medications.isEmpty, procedures.isEmpty, documents.isEmpty {
                    SectionCard(title: "History") {
                        InlineEmptyState(
                            message: "Nothing is linked to this provider yet. Appointments, prescriptions and documents you connect to them will appear here."
                        )
                    }
                }
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(doctor.displayName)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            DoctorEditor(doctor: doctor)
        }
    }
}

// MARK: - Editor

struct DoctorEditor: View {
    private let existing: Doctor?
    /// Called with the saved provider, so a caller that opened this mid-flow
    /// (such as the appointment editor) can select it immediately.
    private let onSave: ((Doctor) -> Void)?

    init(doctor: Doctor?, onSave: ((Doctor) -> Void)? = nil) {
        self.existing = doctor
        self.onSave = onSave
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @State private var name = ""
    @State private var specialty = ""
    @State private var organization = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var address = ""
    @State private var notes = ""
    @State private var isPrimary = false
    @State private var hasLoaded = false

    var body: some View {
        EditorScaffold(
            title: existing == nil ? "New Provider" : "Edit Provider",
            validate: { Doctor(name: name).validationIssues() },
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Provider",
            deleteConfirmation: "Their appointments, prescriptions and documents are kept — they will simply no longer be linked to a provider."
        ) {
            Section("Provider") {
                TextField("Name", text: $name, prompt: Text("Dr Jordan Reyes"))
                    .textInputAutocapitalization(.words)
                TextField("Specialty", text: $specialty, prompt: Text("Cardiology"))
                    .textInputAutocapitalization(.words)
                TextField("Organization", text: $organization, prompt: Text("Clinic or hospital"))
                    .textInputAutocapitalization(.words)
                Toggle("Primary provider", isOn: $isPrimary)
            }

            Section("Contact") {
                TextField("Phone", text: $phone, prompt: Text("Optional"))
                    .keyboardType(.phonePad)
                TextField("Email", text: $email, prompt: Text("Optional"))
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Address", text: $address, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...5)
            }
        }
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let existing else { return }

        name = existing.name
        specialty = existing.specialty
        organization = existing.organization
        phone = existing.phone
        email = existing.email
        address = existing.address
        notes = existing.notes
        isPrimary = existing.isPrimary
    }

    private func save() throws {
        let target: Doctor
        if let existing {
            target = existing
        } else {
            target = Doctor()
            modelContext.insert(target)
        }

        target.name = name.trimmed
        target.specialty = specialty.trimmed
        target.organization = organization.trimmed
        target.phone = phone.trimmed
        target.email = email.trimmed
        target.address = address.trimmed
        target.notes = notes.trimmed
        target.isPrimary = isPrimary

        try PersistenceController.save(modelContext)
        onSave?(target)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
