import SwiftData
import SwiftUI

// MARK: - List

struct HealthNoteListView: View {
    @Query(sort: \HealthNote.date, order: .reverse)
    private var notes: [HealthNote]

    @Environment(AppRouter.self) private var router
    @State private var searchText = ""
    @State private var selectedTag: String?

    private var allTags: [String] {
        var seen = Set<String>()
        return notes
            .flatMap(\.tags)
            .filter { seen.insert($0).inserted }
            .sorted()
    }

    private var filtered: [HealthNote] {
        var result = notes
        if let selectedTag {
            result = result.filter { $0.tags.contains(selectedTag) }
        }
        let query = searchText.trimmed
        if !query.isEmpty {
            result = result.filter { $0.searchableText.matchesAllTokens(of: query) }
        }
        return result
    }

    var body: some View {
        Group {
            if notes.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.notes.title,
                    message: EmptyStateCopy.notes.message,
                    systemImage: EmptyStateCopy.notes.systemImage,
                    actionTitle: "Write a Note",
                    action: { router.present(.note) }
                )
            } else if filtered.isEmpty {
                NoSearchResultsView(query: searchText)
            } else {
                List {
                    if !allTags.isEmpty {
                        Section {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: AppSpacing.small) {
                                    ForEach(allTags, id: \.self) { tag in
                                        Button {
                                            selectedTag = selectedTag == tag ? nil : tag
                                        } label: {
                                            Text(tag)
                                                .font(.footnote)
                                        }
                                        .buttonStyle(.bordered)
                                        .tint(selectedTag == tag ? .accentColor : .secondary)
                                        .accessibilityAddTraits(selectedTag == tag ? [.isSelected] : [])
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    Section {
                        ForEach(filtered) { note in
                            NavigationLink {
                                HealthNoteDetailView(note: note)
                            } label: {
                                HealthNoteRow(note: note)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Notes")
        .searchable(text: $searchText, prompt: "Search notes")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.present(.note) } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
    }
}

struct HealthNoteRow: View {
    let note: HealthNote

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            RecordIcon(systemName: "note.text", tint: .cyan)

            VStack(alignment: .leading, spacing: 3) {
                Text(note.displayTitle)
                    .font(.body.weight(.medium))
                    .lineLimit(1)

                if !note.excerpt.isEmpty {
                    Text(note.excerpt)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack(spacing: AppSpacing.small) {
                    Text(Formatters.mediumDate(note.date))
                    if !note.tags.isEmpty {
                        Text("·")
                        Text(note.tags.prefix(3).joined(separator: ", "))
                    }
                    if !note.showsInTimeline {
                        Text("·")
                        Text("Not on timeline")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

struct HealthNoteDetailView: View {
    @Bindable var note: HealthNote

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors
    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                VStack(alignment: .leading, spacing: AppSpacing.tiny) {
                    Text(Formatters.mediumDate(note.date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if !note.tags.isEmpty {
                        HStack(spacing: AppSpacing.small) {
                            ForEach(note.tags, id: \.self) { tag in
                                StatusBadge(text: tag, tint: .cyan)
                            }
                        }
                    }
                }
                .padding(.top, AppSpacing.small)

                if !note.body.trimmed.isEmpty {
                    SectionCard {
                        Text(note.body)
                            .font(.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if note.medication != nil || note.appointment != nil || note.doctor != nil {
                    SectionCard(title: "Connected records") {
                        if let medication = note.medication {
                            NavigationLink {
                                MedicationDetailView(medication: medication)
                            } label: {
                                RecordRow(
                                    systemImage: medication.kind.symbolName,
                                    title: medication.displayName,
                                    subtitle: medication.kind.displayName
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        if let appointment = note.appointment {
                            if note.medication != nil { CardDivider() }
                            NavigationLink {
                                AppointmentDetailView(appointment: appointment)
                            } label: {
                                RecordRow(
                                    systemImage: "stethoscope",
                                    tint: .blue,
                                    title: appointment.displayTitle,
                                    subtitle: Formatters.mediumDate(appointment.date)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        if let doctor = note.doctor {
                            if note.medication != nil || note.appointment != nil { CardDivider() }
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
                }

                AttachmentSection(
                    documents: note.documents.sorted { $0.documentDate > $1.documentDate },
                    onAdd: { document in
                        document.note = note
                        modelContext.insert(document)
                        errors.perform { try PersistenceController.save(modelContext) }
                    },
                    onRemove: { document in
                        document.note = nil
                        errors.perform { try PersistenceController.save(modelContext) }
                    }
                )

                TimelineContextSection(
                    date: note.date,
                    excludingID: "note-\(note.id.uuidString)",
                    windowDays: 14
                )
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(note.displayTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            HealthNoteEditor(note: note)
        }
    }
}

// MARK: - Editor

struct HealthNoteEditor: View {
    private let existing: HealthNote?

    init(note: HealthNote?) {
        self.existing = note
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Medication.startDate, order: .reverse) private var medications: [Medication]
    @Query(sort: \Appointment.date, order: .reverse) private var appointments: [Appointment]
    @Query(sort: \Doctor.name) private var doctors: [Doctor]

    @State private var date = Date()
    @State private var title = ""
    @State private var bodyText = ""
    @State private var tagsText = ""
    @State private var showsInTimeline = true
    @State private var medication: Medication?
    @State private var appointment: Appointment?
    @State private var doctor: Doctor?
    @State private var hasLoaded = false

    @FocusState private var isBodyFocused: Bool

    var body: some View {
        EditorScaffold(
            title: existing == nil ? "New Note" : "Edit Note",
            validate: {
                HealthNote(title: title, body: bodyText).validationIssues()
            },
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Note"
        ) {
            Section {
                TextField("Title", text: $title, prompt: Text("Optional"))
                    .textInputAutocapitalization(.sentences)

                TextField("Write your note", text: $bodyText, axis: .vertical)
                    .lineLimit(5...20)
                    .focused($isBodyFocused)
                    .textInputAutocapitalization(.sentences)

                DatePicker("Date", selection: $date)
            } footer: {
                Text("A title is optional — the first line is used if you leave it blank.")
            }

            Section {
                TextField("Tags", text: $tagsText, prompt: Text("sleep, recovery"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Toggle("Show on timeline", isOn: $showsInTimeline)
            } header: {
                Text("Organize")
            } footer: {
                Text(showsInTimeline
                     ? "This note will appear in your health timeline."
                     : "This note will be kept in Notes but left off your timeline.")
            }

            Section {
                if !medications.isEmpty {
                    Picker("Medication", selection: Binding(
                        get: { medication?.id },
                        set: { id in medication = medications.first { $0.id == id } }
                    )) {
                        Text("None").tag(UUID?.none)
                        ForEach(medications) { item in
                            Text(item.displayName).tag(UUID?.some(item.id))
                        }
                    }
                }

                if !appointments.isEmpty {
                    Picker("Appointment", selection: Binding(
                        get: { appointment?.id },
                        set: { id in appointment = appointments.first { $0.id == id } }
                    )) {
                        Text("None").tag(UUID?.none)
                        ForEach(appointments.prefix(15)) { item in
                            Text("\(item.displayTitle) · \(Formatters.mediumDate(item.date))")
                                .tag(UUID?.some(item.id))
                        }
                    }
                }

                DoctorPicker(title: "Provider", doctors: doctors, selection: $doctor)
            } header: {
                Text("Link to")
            } footer: {
                Text("Optional. A linked note appears on that record's page too.")
            }
        }
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true

        if let existing {
            date = existing.date
            title = existing.title
            bodyText = existing.body
            tagsText = existing.tagsText
            showsInTimeline = existing.showsInTimeline
            medication = existing.medication
            appointment = existing.appointment
            doctor = existing.doctor
        } else {
            isBodyFocused = true
        }
    }

    private func save() throws {
        let target: HealthNote
        if let existing {
            target = existing
        } else {
            target = HealthNote()
            modelContext.insert(target)
        }

        target.date = date
        target.title = title.trimmed
        target.body = bodyText.trimmed
        target.setTags(fromText: tagsText)
        target.showsInTimeline = showsInTimeline
        target.medication = medication
        target.appointment = appointment
        target.doctor = doctor
        target.updatedAt = Date()

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
