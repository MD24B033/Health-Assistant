import SwiftData
import SwiftUI

// MARK: - List

/// Vaccination history, newest first, with doses of the same vaccine grouped.
struct VaccinationListView: View {
    @Query(sort: \Vaccination.date, order: .reverse)
    private var vaccinations: [Vaccination]

    @Environment(AppRouter.self) private var router
    @State private var searchText = ""

    private var filtered: [Vaccination] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return vaccinations }
        return vaccinations.filter { $0.searchableText.matchesAllTokens(of: query) }
    }

    private var dueNext: [Vaccination] {
        filtered.filter(\.isNextDoseDue)
    }

    /// Grouped by vaccine so a multi-dose course reads as one course.
    private var byVaccine: [(name: String, doses: [Vaccination])] {
        let grouped = Dictionary(grouping: filtered) { $0.name.trimmed.lowercased() }
        return grouped.values
            .map { doses in
                let sorted = doses.sorted { $0.date > $1.date }
                return (sorted.first?.displayName ?? "Vaccination", sorted)
            }
            .sorted { ($0.doses.first?.date ?? .distantPast) > ($1.doses.first?.date ?? .distantPast) }
    }

    var body: some View {
        Group {
            if vaccinations.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.vaccinations.title,
                    message: EmptyStateCopy.vaccinations.message,
                    systemImage: EmptyStateCopy.vaccinations.systemImage,
                    actionTitle: "Add Vaccination",
                    action: { router.present(.vaccination) }
                )
            } else if filtered.isEmpty {
                NoSearchResultsView(query: searchText)
            } else {
                List {
                    if !dueNext.isEmpty {
                        Section("Next doses due") {
                            ForEach(dueNext) { vaccination in
                                if let next = vaccination.nextDoseDate {
                                    NavigationLink {
                                        VaccinationDetailView(vaccination: vaccination)
                                    } label: {
                                        RecordRow(
                                            systemImage: "calendar.badge.clock",
                                            tint: .mint,
                                            title: vaccination.displayName,
                                            subtitle: "Due \(Formatters.mediumDate(next))",
                                            trailing: Formatters.relativeDescription(next)
                                        )
                                    }
                                }
                            }
                        }
                    }

                    ForEach(byVaccine, id: \.name) { group in
                        Section(group.name) {
                            ForEach(group.doses) { vaccination in
                                NavigationLink {
                                    VaccinationDetailView(vaccination: vaccination)
                                } label: {
                                    VaccinationRow(vaccination: vaccination)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Vaccinations")
        .searchable(text: $searchText, prompt: "Search vaccinations")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.present(.vaccination) } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
    }
}

struct VaccinationRow: View {
    let vaccination: Vaccination

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            RecordIcon(systemName: "syringe", tint: .mint)

            VStack(alignment: .leading, spacing: 3) {
                Text(vaccination.doseLabel.nilIfBlank ?? "Dose")
                    .font(.body.weight(.medium))

                Text(Formatters.mediumDate(vaccination.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !vaccination.providerName.trimmed.isEmpty {
                    Text(vaccination.providerName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if !vaccination.documents.isEmpty {
                Image(systemName: "checkmark.seal")
                    .foregroundStyle(.mint)
                    .accessibilityLabel("Certificate attached")
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

struct VaccinationDetailView: View {
    @Bindable var vaccination: Vaccination

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors
    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                SectionCard(title: "Dose") {
                    LabeledValueRow(label: "Date", value: Formatters.mediumDate(vaccination.date))

                    if !vaccination.doseLabel.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Dose", value: vaccination.doseLabel)
                    }

                    if !vaccination.providerName.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Given by", value: vaccination.providerName)
                    }

                    if !vaccination.lotNumber.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Batch / lot", value: vaccination.lotNumber)
                    }

                    if let next = vaccination.nextDoseDate {
                        CardDivider()
                        LabeledValueRow(label: "Next dose", value: Formatters.mediumDate(next))
                    }
                }

                if !vaccination.notes.trimmed.isEmpty {
                    SectionCard(title: "Notes") {
                        Text(vaccination.notes)
                            .font(.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                AttachmentSection(
                    documents: vaccination.documents.sorted { $0.documentDate > $1.documentDate },
                    onAdd: { document in
                        document.vaccination = vaccination
                        if document.category == .other { document.category = .vaccinationCertificate }
                        modelContext.insert(document)
                        errors.perform { try PersistenceController.save(modelContext) }
                    },
                    onRemove: { document in
                        document.vaccination = nil
                        errors.perform { try PersistenceController.save(modelContext) }
                    }
                )

                TimelineContextSection(
                    date: vaccination.date,
                    excludingID: "vaccination-\(vaccination.id.uuidString)"
                )
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(vaccination.displayName)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            VaccinationEditor(vaccination: vaccination)
        }
    }
}

// MARK: - Editor

struct VaccinationEditor: View {
    private let existing: Vaccination?

    init(vaccination: Vaccination?) {
        self.existing = vaccination
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Vaccination.date, order: .reverse) private var vaccinations: [Vaccination]

    @State private var name = ""
    @State private var date = Date()
    @State private var doseLabel = ""
    @State private var providerName = ""
    @State private var lotNumber = ""
    @State private var nextDoseDate: Date?
    @State private var notes = ""
    @State private var hasLoaded = false

    private var isNew: Bool { existing == nil }

    private var knownVaccines: [String] {
        var seen = Set<String>()
        return vaccinations
            .map(\.name)
            .filter { !$0.trimmed.isEmpty && seen.insert($0.lowercased()).inserted }
            .prefix(12)
            .map { $0 }
    }

    var body: some View {
        EditorScaffold(
            title: isNew ? "New Vaccination" : "Edit Vaccination",
            validate: {
                Vaccination(name: name, date: date, nextDoseDate: nextDoseDate).validationIssues()
            },
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Dose",
            deleteConfirmation: "Other doses of this vaccine are kept."
        ) {
            Section {
                TextField("Vaccine", text: $name, prompt: Text("Influenza"))
                    .textInputAutocapitalization(.words)

                if isNew, !knownVaccines.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: AppSpacing.small) {
                            ForEach(knownVaccines, id: \.self) { vaccine in
                                Button(vaccine) { name = vaccine }
                                    .font(.footnote)
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                }

                DatePicker("Date", selection: $date, displayedComponents: .date)

                TextField("Dose", text: $doseLabel, prompt: Text("Dose 1, Booster, Annual"))
            } header: {
                Text("Vaccine")
            } footer: {
                Text("Record one entry per dose, so each appears on your timeline where it happened.")
            }

            Section("Where") {
                TextField("Given by", text: $providerName, prompt: Text("Clinic or pharmacy"))
                TextField("Batch / lot number", text: $lotNumber, prompt: Text("Optional"))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
            }

            Section {
                OptionalDateRow(
                    title: "Next dose due",
                    date: $nextDoseDate,
                    defaultDate: date.adding(months: 1),
                    hint: "Set this and it appears under Upcoming on your dashboard."
                )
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
        date = existing.date
        doseLabel = existing.doseLabel
        providerName = existing.providerName
        lotNumber = existing.lotNumber
        nextDoseDate = existing.nextDoseDate
        notes = existing.notes
    }

    private func save() throws {
        let target: Vaccination
        if let existing {
            target = existing
        } else {
            target = Vaccination()
            modelContext.insert(target)
        }

        target.name = name.trimmed
        target.date = date
        target.doseLabel = doseLabel.trimmed
        target.providerName = providerName.trimmed
        target.lotNumber = lotNumber.trimmed
        target.nextDoseDate = nextDoseDate
        target.notes = notes.trimmed

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
