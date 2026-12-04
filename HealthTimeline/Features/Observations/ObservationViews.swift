import SwiftData
import SwiftUI

// MARK: - List

/// Symptoms and observations, newest first, grouped by month.
struct ObservationListView: View {
    @Query(sort: \HealthObservation.date, order: .reverse)
    private var observations: [HealthObservation]

    @Environment(AppRouter.self) private var router
    @State private var searchText = ""
    @State private var kindFilter: ObservationKind?

    private var filtered: [HealthObservation] {
        var result = observations
        if let kindFilter {
            result = result.filter { $0.kind == kindFilter }
        }
        let query = searchText.trimmed
        if !query.isEmpty {
            result = result.filter { $0.searchableText.matchesAllTokens(of: query) }
        }
        return result
    }

    private var byMonth: [(label: String, items: [HealthObservation])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filtered) { observation -> DateComponents in
            calendar.dateComponents([.year, .month], from: observation.date)
        }
        return grouped.keys
            .sorted { lhs, rhs in
                (calendar.date(from: lhs) ?? .distantPast) > (calendar.date(from: rhs) ?? .distantPast)
            }
            .map { components in
                let date = calendar.date(from: components) ?? Date()
                return (date.formatted(.dateTime.month(.wide).year()), grouped[components] ?? [])
            }
    }

    var body: some View {
        Group {
            if observations.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.observations.title,
                    message: EmptyStateCopy.observations.message,
                    systemImage: EmptyStateCopy.observations.systemImage,
                    actionTitle: "Log an Observation",
                    action: { router.present(.observation) }
                )
            } else if filtered.isEmpty {
                NoSearchResultsView(query: searchText)
            } else {
                List {
                    ForEach(byMonth, id: \.label) { group in
                        Section(group.label) {
                            ForEach(group.items) { observation in
                                NavigationLink {
                                    ObservationDetailView(observation: observation)
                                } label: {
                                    ObservationRow(observation: observation)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Symptoms & Observations")
        .searchable(text: $searchText, prompt: "Search observations")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Show", selection: $kindFilter) {
                        Text("All").tag(ObservationKind?.none)
                        ForEach(Array(ObservationKind.allCases)) { kind in
                            Text(kind.displayName).tag(ObservationKind?.some(kind))
                        }
                    }
                } label: {
                    Label("Filter", systemImage: kindFilter == nil
                          ? "line.3.horizontal.decrease.circle"
                          : "line.3.horizontal.decrease.circle.fill")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.present(.observation)
                } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
    }
}

struct ObservationRow: View {
    let observation: HealthObservation

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            RecordIcon(systemName: observation.kind.symbolName, tint: .orange)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.small) {
                    Text(observation.displayTitle)
                        .font(.body.weight(.medium))
                    if let severity = observation.severity {
                        StatusBadge(text: severity.displayName, tint: severity.tint)
                    }
                }

                if !observation.summaryLine.isEmpty {
                    Text(observation.summaryLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text(Formatters.dateAndTime(observation.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [observation.displayTitle, observation.summaryLine, Formatters.dateAndTime(observation.date)]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        )
    }
}

// MARK: - Detail

struct ObservationDetailView: View {
    @Bindable var observation: HealthObservation

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors
    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                SectionCard(title: observation.kind.displayName) {
                    LabeledValueRow(label: "When", value: Formatters.dateAndTime(observation.date))

                    if let severity = observation.severity {
                        CardDivider()
                        LabeledValueRow(label: "Severity", value: severity.displayName)
                    }

                    if let duration = observation.durationDescription {
                        CardDivider()
                        LabeledValueRow(label: "Duration", value: duration)
                    }

                    if !observation.bodyLocation.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Location", value: observation.bodyLocation)
                    }
                }

                if !observation.possibleTrigger.trimmed.isEmpty {
                    SectionCard(
                        title: "Possible trigger",
                        footnote: "What you suspected at the time. Recorded as your own observation, not as a cause."
                    ) {
                        Text(observation.possibleTrigger)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if !observation.notes.trimmed.isEmpty {
                    SectionCard(title: "Notes") {
                        Text(observation.notes)
                            .font(.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if observation.relatedMedication != nil || observation.discussedAt != nil {
                    SectionCard(title: "Connected records") {
                        if let medication = observation.relatedMedication {
                            NavigationLink {
                                MedicationDetailView(medication: medication)
                            } label: {
                                RecordRow(
                                    systemImage: medication.kind.symbolName,
                                    title: medication.displayName,
                                    subtitle: "Associated \(medication.kind.displayName.lowercased())"
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        if let appointment = observation.discussedAt {
                            if observation.relatedMedication != nil { CardDivider() }
                            NavigationLink {
                                AppointmentDetailView(appointment: appointment)
                            } label: {
                                RecordRow(
                                    systemImage: "stethoscope",
                                    tint: .blue,
                                    title: "Discussed at this appointment",
                                    subtitle: "\(appointment.displayTitle) · \(Formatters.mediumDate(appointment.date))"
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                AttachmentSection(
                    documents: observation.documents.sorted { $0.documentDate > $1.documentDate },
                    onAdd: { document in
                        document.observation = observation
                        if document.category == .other { document.category = .photo }
                        modelContext.insert(document)
                        errors.perform { try PersistenceController.save(modelContext) }
                    },
                    onRemove: { document in
                        document.observation = nil
                        errors.perform { try PersistenceController.save(modelContext) }
                    }
                )

                TimelineContextSection(
                    date: observation.date,
                    excludingID: "observation-\(observation.id.uuidString)",
                    windowDays: 14
                )
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(observation.displayTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            ObservationEditor(observation: observation)
        }
    }
}

// MARK: - Editor

/// Fast logging.
///
/// The brief asks that a simple note not require a long form, so everything
/// below the description and date is behind "More detail", collapsed by
/// default. Typing four words and tapping Save is a complete, valid record.
struct ObservationEditor: View {
    let observation: HealthObservation?

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Medication.startDate, order: .reverse) private var medications: [Medication]
    @Query(sort: \Appointment.date, order: .reverse) private var appointments: [Appointment]

    @State private var kind: ObservationKind = .symptom
    @State private var title = ""
    @State private var date = Date()
    @State private var severity: Severity?
    @State private var durationMinutes: Int?
    @State private var bodyLocation = ""
    @State private var possibleTrigger = ""
    @State private var notes = ""
    @State private var relatedMedication: Medication?
    @State private var discussedAt: Appointment?
    @State private var showsMoreDetail = false
    @State private var hasLoaded = false

    @FocusState private var isTitleFocused: Bool

    private var isNew: Bool { observation == nil }

    var body: some View {
        EditorScaffold(
            title: isNew ? "Log \(kind.displayName)" : "Edit \(kind.displayName)",
            validate: validate,
            save: save,
            onDelete: observation == nil ? nil : delete,
            deleteTitle: "Delete This Entry",
            deleteConfirmation: "This removes the entry from your history. This cannot be undone."
        ) {
            Section {
                Picker("Type", selection: $kind) {
                    ForEach(Array(ObservationKind.allCases)) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.segmented)

                TextField(
                    "What did you notice?",
                    text: $title,
                    prompt: Text(kind == .symptom ? "Headache" : "Slept badly")
                )
                .focused($isTitleFocused)
                .textInputAutocapitalization(.sentences)

                DatePicker("When", selection: $date)
            } footer: {
                Text("That is enough to save. Add more below only if it is useful.")
            }

            Section {
                SeverityPicker(severity: $severity)
            }

            Section {
                DisclosureGroup("More detail", isExpanded: $showsMoreDetail) {
                    IntegerField(title: "Duration", value: $durationMinutes, unit: "minutes")

                    TextField("Location on body", text: $bodyLocation, prompt: Text("Optional"))

                    TextField("Possible trigger", text: $possibleTrigger, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...3)

                    TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...6)

                    if !medications.isEmpty {
                        Picker("Related to", selection: Binding(
                            get: { relatedMedication?.id },
                            set: { id in relatedMedication = medications.first { $0.id == id } }
                        )) {
                            Text("Nothing").tag(UUID?.none)
                            ForEach(medications) { medication in
                                Text(medication.displayName).tag(UUID?.some(medication.id))
                            }
                        }
                    }

                    if !pastAppointments.isEmpty {
                        Picker("Discussed at", selection: Binding(
                            get: { discussedAt?.id },
                            set: { id in discussedAt = pastAppointments.first { $0.id == id } }
                        )) {
                            Text("Not discussed").tag(UUID?.none)
                            ForEach(pastAppointments) { appointment in
                                Text("\(appointment.displayTitle) · \(Formatters.mediumDate(appointment.date))")
                                    .tag(UUID?.some(appointment.id))
                            }
                        }
                    }
                }
            } footer: {
                if relatedMedication != nil {
                    Text("Linking a medication records that you noticed the two together. It is not a statement that one caused the other.")
                }
            }
        }
        .onAppear(perform: loadOnce)
    }

    private var pastAppointments: [Appointment] {
        appointments.filter { $0.date <= Date() }.prefix(10).map { $0 }
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true

        if let observation {
            kind = observation.kind
            title = observation.title
            date = observation.date
            severity = observation.severity
            durationMinutes = observation.durationMinutes
            bodyLocation = observation.bodyLocation
            possibleTrigger = observation.possibleTrigger
            notes = observation.notes
            relatedMedication = observation.relatedMedication
            discussedAt = observation.discussedAt
            // Open the detail section when editing a record that has some.
            showsMoreDetail = observation.durationMinutes != nil
                || !observation.bodyLocation.trimmed.isEmpty
                || !observation.possibleTrigger.trimmed.isEmpty
                || !observation.notes.trimmed.isEmpty
        } else {
            // Straight to the keyboard: this flow exists to be fast.
            isTitleFocused = true
        }
    }

    private func validate() -> [ValidationIssue] {
        HealthObservation(
            kind: kind,
            title: title,
            date: date,
            durationMinutes: durationMinutes
        ).validationIssues()
    }

    private func save() throws {
        let target: HealthObservation
        if let observation {
            target = observation
        } else {
            target = HealthObservation()
            modelContext.insert(target)
        }

        target.kind = kind
        target.title = title.trimmed
        target.date = date
        target.severity = severity
        target.durationMinutes = durationMinutes
        target.bodyLocation = bodyLocation.trimmed
        target.possibleTrigger = possibleTrigger.trimmed
        target.notes = notes.trimmed
        target.relatedMedication = relatedMedication
        target.discussedAt = discussedAt

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let observation else { return }
        modelContext.delete(observation)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
