import SwiftData
import SwiftUI

// MARK: - List

struct ProcedureListView: View {
    @Query(sort: \MedicalProcedure.date, order: .reverse)
    private var procedures: [MedicalProcedure]

    @Environment(AppRouter.self) private var router
    @State private var searchText = ""

    private var filtered: [MedicalProcedure] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return procedures }
        return procedures.filter { $0.searchableText.matchesAllTokens(of: query) }
    }

    private func items(_ kind: ProcedureKind) -> [MedicalProcedure] {
        filtered.filter { $0.kind == kind }
    }

    var body: some View {
        Group {
            if procedures.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.procedures.title,
                    message: EmptyStateCopy.procedures.message,
                    systemImage: EmptyStateCopy.procedures.systemImage,
                    actionTitle: "Add Record",
                    action: { router.present(.procedure) }
                )
            } else if filtered.isEmpty {
                NoSearchResultsView(query: searchText)
            } else {
                List {
                    ForEach(Array(ProcedureKind.allCases)) { kind in
                        if !items(kind).isEmpty {
                            Section(kind.displayName + "s") {
                                ForEach(items(kind)) { procedure in
                                    NavigationLink {
                                        ProcedureDetailView(procedure: procedure)
                                    } label: {
                                        ProcedureRow(procedure: procedure)
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Procedures & Stays")
        .searchable(text: $searchText, prompt: "Search procedures")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.present(.procedure) } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
    }
}

struct ProcedureRow: View {
    let procedure: MedicalProcedure

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            RecordIcon(systemName: procedure.kind.symbolName, tint: .pink)

            VStack(alignment: .leading, spacing: 3) {
                Text(procedure.displayName)
                    .font(.body.weight(.medium))

                Text(Formatters.mediumDate(procedure.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let stay = procedure.stayDescription {
                    Text(stay)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !procedure.summaryLine.isEmpty {
                    Text(procedure.summaryLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

struct ProcedureDetailView: View {
    @Bindable var procedure: MedicalProcedure

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors
    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                SectionCard(title: procedure.kind.displayName) {
                    LabeledValueRow(
                        label: procedure.kind == .hospitalization ? "Admitted" : "Date",
                        value: Formatters.mediumDate(procedure.date)
                    )

                    if let endDate = procedure.endDate {
                        CardDivider()
                        LabeledValueRow(label: "Discharged", value: Formatters.mediumDate(endDate))
                        if let stay = procedure.stayDescription {
                            CardDivider()
                            LabeledValueRow(label: "Length of stay", value: stay)
                        }
                    }

                    if !procedure.hospital.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Hospital", value: procedure.hospital)
                    }

                    if let doctor = procedure.doctor {
                        CardDivider()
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
                    }
                }

                if !procedure.reason.trimmed.isEmpty {
                    SectionCard(title: "Reason") {
                        Text(procedure.reason)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !procedure.findings.trimmed.isEmpty || !procedure.outcome.trimmed.isEmpty {
                    SectionCard(title: "Findings and outcome") {
                        OptionalValueRow(label: "Findings", value: procedure.findings.nilIfBlank, valueIsMultiline: true)
                        if !procedure.findings.trimmed.isEmpty, !procedure.outcome.trimmed.isEmpty {
                            CardDivider()
                        }
                        OptionalValueRow(label: "Outcome", value: procedure.outcome.nilIfBlank, valueIsMultiline: true)
                    }
                }

                if !procedure.followUp.trimmed.isEmpty || procedure.followUpDate != nil {
                    SectionCard(title: "Follow-up") {
                        if let date = procedure.followUpDate {
                            LabeledValueRow(label: "Due", value: Formatters.mediumDate(date))
                            if !procedure.followUp.trimmed.isEmpty { CardDivider() }
                        }
                        OptionalValueRow(label: "Plan", value: procedure.followUp.nilIfBlank, valueIsMultiline: true)
                    }
                }

                if !procedure.notes.trimmed.isEmpty {
                    SectionCard(title: "Notes") {
                        Text(procedure.notes)
                            .font(.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                AttachmentSection(
                    documents: procedure.documents.sorted { $0.documentDate > $1.documentDate },
                    onAdd: { document in
                        document.procedure = procedure
                        if document.category == .other { document.category = .dischargeSummary }
                        modelContext.insert(document)
                        errors.perform { try PersistenceController.save(modelContext) }
                    },
                    onRemove: { document in
                        document.procedure = nil
                        errors.perform { try PersistenceController.save(modelContext) }
                    }
                )

                TimelineContextSection(
                    date: procedure.date,
                    excludingID: "procedure-\(procedure.id.uuidString)"
                )
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(procedure.displayName)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            ProcedureEditor(procedure: procedure)
        }
    }
}

// MARK: - Editor

struct ProcedureEditor: View {
    private let existing: MedicalProcedure?

    init(procedure: MedicalProcedure?) {
        self.existing = procedure
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Doctor.name) private var doctors: [Doctor]

    @State private var kind: ProcedureKind = .procedure
    @State private var name = ""
    @State private var date = Date()
    @State private var endDate: Date?
    @State private var hospital = ""
    @State private var doctor: Doctor?
    @State private var reason = ""
    @State private var findings = ""
    @State private var outcome = ""
    @State private var followUp = ""
    @State private var followUpDate: Date?
    @State private var notes = ""
    @State private var hasLoaded = false

    private var isNew: Bool { existing == nil }

    var body: some View {
        EditorScaffold(
            title: isNew ? "New \(kind.displayName)" : "Edit \(kind.displayName)",
            validate: {
                MedicalProcedure(kind: kind, name: name, date: date, endDate: endDate)
                    .validationIssues()
            },
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Record"
        ) {
            Section {
                Picker("Type", selection: $kind) {
                    ForEach(Array(ProcedureKind.allCases)) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.segmented)

                TextField("Name", text: $name, prompt: Text(kind == .hospitalization ? "Reason for admission" : "Procedure name"))
                    .textInputAutocapitalization(.sentences)

                DatePicker(
                    kind == .hospitalization ? "Admitted" : "Date",
                    selection: $date,
                    displayedComponents: .date
                )

                if kind == .hospitalization {
                    OptionalDateRow(
                        title: "Discharged",
                        date: $endDate,
                        defaultDate: date.adding(days: 2),
                        hint: "Leave off while still in hospital."
                    )
                }
            } header: {
                Text("What")
            }

            Section("Where and who") {
                TextField("Hospital or clinic", text: $hospital, prompt: Text("Optional"))
                DoctorPicker(title: "Doctor", doctors: doctors, selection: $doctor)
            }

            Section("Details") {
                TextField("Reason", text: $reason, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
                TextField("Findings", text: $findings, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...5)
                TextField("Outcome", text: $outcome, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...5)
            }

            Section("Follow-up") {
                TextField("Plan", text: $followUp, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
                OptionalDateRow(
                    title: "Follow-up date",
                    date: $followUpDate,
                    defaultDate: date.adding(months: 1)
                )
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...6)
            }
        }
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let existing else { return }

        kind = existing.kind
        name = existing.name
        date = existing.date
        endDate = existing.endDate
        hospital = existing.hospital
        doctor = existing.doctor
        reason = existing.reason
        findings = existing.findings
        outcome = existing.outcome
        followUp = existing.followUp
        followUpDate = existing.followUpDate
        notes = existing.notes
    }

    private func save() throws {
        let target: MedicalProcedure
        if let existing {
            target = existing
        } else {
            target = MedicalProcedure()
            modelContext.insert(target)
        }

        target.kind = kind
        target.name = name.trimmed
        target.date = date
        // A procedure has no discharge date; clearing it prevents a stale one
        // surviving a change of type.
        target.endDate = kind == .hospitalization ? endDate : nil
        target.hospital = hospital.trimmed
        target.doctor = doctor
        target.reason = reason.trimmed
        target.findings = findings.trimmed
        target.outcome = outcome.trimmed
        target.followUp = followUp.trimmed
        target.followUpDate = followUpDate
        target.notes = notes.trimmed

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
