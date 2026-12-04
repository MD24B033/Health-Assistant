import PhotosUI
import SwiftData
import SwiftUI

// MARK: - Vault

/// The document vault.
///
/// Documents are shown with what they belong to, and unlinked documents are
/// called out in their own section — the brief's "do not treat documents as
/// isolated files", made visible: a loose file is presented as something to
/// connect, not as the normal state.
struct DocumentVaultView: View {
    @Query(sort: \HealthDocument.documentDate, order: .reverse)
    private var documents: [HealthDocument]

    @Environment(AppRouter.self) private var router

    @State private var searchText = ""
    @State private var categoryFilter: DocumentCategory?
    @State private var layout: VaultLayout = .list

    enum VaultLayout: String, CaseIterable {
        case list
        case grid

        var symbolName: String {
            self == .list ? "list.bullet" : "square.grid.2x2"
        }
    }

    private var filtered: [HealthDocument] {
        var result = documents
        if let categoryFilter {
            result = result.filter { $0.category == categoryFilter }
        }
        let query = searchText.trimmed
        if !query.isEmpty {
            result = result.filter { $0.searchableText.matchesAllTokens(of: query) }
        }
        return result
    }

    private var unlinked: [HealthDocument] { filtered.filter { !$0.isLinked } }
    private var linked: [HealthDocument] { filtered.filter(\.isLinked) }

    /// Categories actually present, so the filter menu never offers an empty
    /// choice.
    private var usedCategories: [DocumentCategory] {
        let present = Set(documents.map(\.category))
        return DocumentCategory.allCases.filter { present.contains($0) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if documents.isEmpty {
                    EmptyStateView(
                        title: EmptyStateCopy.documents.title,
                        message: EmptyStateCopy.documents.message,
                        systemImage: EmptyStateCopy.documents.systemImage,
                        actionTitle: "Add Document",
                        action: { router.present(.document) }
                    )
                } else if filtered.isEmpty {
                    NoSearchResultsView(query: searchText)
                } else if layout == .grid {
                    gridView
                } else {
                    listView
                }
            }
            .navigationTitle("Documents")
            .searchable(text: $searchText, prompt: "Search documents")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !documents.isEmpty {
                        Picker("Layout", selection: $layout) {
                            ForEach(VaultLayout.allCases, id: \.self) { option in
                                Image(systemName: option.symbolName).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 96)
                        .accessibilityLabel("Layout")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("All categories") { categoryFilter = nil }
                        Divider()
                        ForEach(usedCategories) { category in
                            Button {
                                categoryFilter = category
                            } label: {
                                Label(category.displayName, systemImage: category.symbolName)
                            }
                        }
                    } label: {
                        Label("Filter", systemImage: categoryFilter == nil
                              ? "line.3.horizontal.decrease.circle"
                              : "line.3.horizontal.decrease.circle.fill")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    QuickAddButton()
                }
            }
        }
    }

    private var listView: some View {
        List {
            if !unlinked.isEmpty {
                Section {
                    ForEach(unlinked) { document in
                        NavigationLink {
                            DocumentDetailView(document: document)
                        } label: {
                            AttachmentRow(document: document)
                        }
                    }
                } header: {
                    Text("Not linked yet")
                } footer: {
                    Text("Connecting a document to the appointment or result it belongs to is what makes it findable later.")
                }
            }

            if !linked.isEmpty {
                Section(unlinked.isEmpty ? "Documents" : "Linked") {
                    ForEach(linked) { document in
                        NavigationLink {
                            DocumentDetailView(document: document)
                        } label: {
                            DocumentListRow(document: document)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var gridView: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 110), spacing: AppSpacing.medium)],
                spacing: AppSpacing.medium
            ) {
                ForEach(filtered) { document in
                    NavigationLink {
                        DocumentDetailView(document: document)
                    } label: {
                        VStack(alignment: .leading, spacing: AppSpacing.small) {
                            DocumentThumbnail(document: document, size: 110)

                            Text(document.displayTitle)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Text(Formatters.mediumDate(document.documentDate))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(document.displayTitle), \(document.category.displayName), \(Formatters.mediumDate(document.documentDate))")
                }
            }
            .padding(AppSpacing.regular)
        }
        .background(Color(.systemGroupedBackground))
    }
}

struct DocumentListRow: View {
    let document: HealthDocument

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            DocumentThumbnail(document: document, size: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(document.displayTitle)
                    .font(.body.weight(.medium))
                    .lineLimit(2)

                Text(Formatters.mediumDate(document.documentDate))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if document.isLinked {
                    Label(document.linkSummary, systemImage: "link")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if document.isFileMissing {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("File missing")
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

struct DocumentDetailView: View {
    @Bindable var document: HealthDocument

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors
    @State private var isEditing = false

    var body: some View {
        VStack(spacing: 0) {
            DocumentPreview(document: document)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            metadataBar
        }
        .navigationTitle(document.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let data = document.fileData {
                    ShareLink(
                        item: ExportedFile(
                            data: data,
                            filename: document.filename.isEmpty ? "\(document.displayTitle).pdf" : document.filename,
                            type: document.contentType ?? .data
                        ),
                        preview: SharePreview(document.displayTitle)
                    )
                    .accessibilityLabel("Share this document")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            DocumentEditor(document: document)
        }
    }

    private var metadataBar: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            HStack(spacing: AppSpacing.small) {
                StatusBadge(
                    text: document.category.displayName,
                    tint: .brown,
                    systemImage: document.category.symbolName
                )
                Text(Formatters.mediumDate(document.documentDate))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(document.fileSizeDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if document.isLinked {
                linkedRecords
            } else {
                HStack(spacing: AppSpacing.small) {
                    Image(systemName: "link.badge.plus")
                        .foregroundStyle(.secondary)
                    Text("Not linked to a record yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Link") { isEditing = true }
                        .font(.caption.weight(.medium))
                }
            }

            if !document.notes.trimmed.isEmpty {
                Text(document.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .padding(AppSpacing.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    @ViewBuilder
    private var linkedRecords: some View {
        VStack(alignment: .leading, spacing: AppSpacing.tiny) {
            if let appointment = document.appointment {
                NavigationLink {
                    AppointmentDetailView(appointment: appointment)
                } label: {
                    linkLabel("stethoscope", appointment.displayTitle)
                }
            }
            if let medication = document.medication {
                NavigationLink {
                    MedicationDetailView(medication: medication)
                } label: {
                    linkLabel(medication.kind.symbolName, medication.displayName)
                }
            }
            if let result = document.labResult {
                NavigationLink {
                    LabResultDetailView(result: result)
                } label: {
                    linkLabel("testtube.2", result.displayName)
                }
            }
            if let procedure = document.procedure {
                NavigationLink {
                    ProcedureDetailView(procedure: procedure)
                } label: {
                    linkLabel(procedure.kind.symbolName, procedure.displayName)
                }
            }
            if let vaccination = document.vaccination {
                NavigationLink {
                    VaccinationDetailView(vaccination: vaccination)
                } label: {
                    linkLabel("syringe", vaccination.displayName)
                }
            }
            if let doctor = document.doctor {
                NavigationLink {
                    DoctorDetailView(doctor: doctor)
                } label: {
                    linkLabel("person.text.rectangle", doctor.displayName)
                }
            }
            if let note = document.note {
                NavigationLink {
                    HealthNoteDetailView(note: note)
                } label: {
                    linkLabel("note.text", note.displayTitle)
                }
            }
            if let observation = document.observation {
                NavigationLink {
                    ObservationDetailView(observation: observation)
                } label: {
                    linkLabel(observation.kind.symbolName, observation.displayTitle)
                }
            }
        }
    }

    private func linkLabel(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium))
            .lineLimit(1)
    }
}

// MARK: - Import

/// Standalone document import from quick-add.
///
/// Importing comes first and the metadata form second, because the user's
/// intent is "file this", and asking for a title before they have chosen a
/// file is backwards.
struct DocumentImportSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ErrorPresenter.self) private var errors

    @State private var photoItem: PhotosPickerItem?
    @State private var isFileImporterPresented = false
    @State private var importedDocument: HealthDocument?

    var body: some View {
        Group {
            if let importedDocument {
                // `DocumentEditor` brings its own navigation container, so it
                // is not nested inside another one here.
                DocumentEditor(document: importedDocument, isNewImport: true)
            } else {
                NavigationStack {
                    picker
                        .navigationTitle("Add Document")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { dismiss() }
                            }
                        }
                }
            }
        }
        .onChange(of: photoItem) { _, newValue in
            guard let newValue else { return }
            Task { await importPhoto(newValue) }
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: AttachmentImporter.supportedTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let url = urls.first else { return }
                do {
                    let document = try AttachmentImporter.document(from: url)
                    modelContext.insert(document)
                    importedDocument = document
                } catch let error as AppError {
                    errors.present(error)
                } catch {
                    errors.present(.documentImportFailed(
                        filename: url.lastPathComponent,
                        reason: error.localizedDescription
                    ))
                }
            case let .failure(error):
                errors.present(.documentImportFailed(filename: "File", reason: error.localizedDescription))
            }
        }
    }

    private var picker: some View {
        VStack(spacing: AppSpacing.large) {
            Spacer()

            Image(systemName: "doc.badge.plus")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            Text("Add a health document")
                .font(.title3.weight(.semibold))

            Text("Lab reports, prescriptions, letters, certificates. PDFs, images and text files are supported, up to \(Formatters.fileSize(AttachmentImporter.maximumByteCount)) each.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, AppSpacing.large)

            VStack(spacing: AppSpacing.medium) {
                PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                    Label("Choose a Photo", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: 260)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button {
                    isFileImporterPresented = true
                } label: {
                    Label("Choose a File", systemImage: "folder")
                        .frame(maxWidth: 260)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            Spacer()

            Text("Documents are stored on this device only.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, AppSpacing.regular)
        }
        .padding()
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        do {
            let document = try await AttachmentImporter.document(from: item, suggestedTitle: nil)
            await MainActor.run {
                modelContext.insert(document)
                importedDocument = document
            }
        } catch let error as AppError {
            await MainActor.run {
                errors.present(error)
                photoItem = nil
            }
        } catch {
            await MainActor.run {
                errors.present(.documentImportFailed(filename: "Photo", reason: error.localizedDescription))
                photoItem = nil
            }
        }
    }
}

// MARK: - Editor

/// Title, category, date, notes and — the important part — what it links to.
struct DocumentEditor: View {
    @Bindable var document: HealthDocument
    /// `true` when editing a just-imported file, where Cancel must also
    /// discard the inserted record rather than leaving an orphan behind.
    var isNewImport: Bool = false

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Appointment.date, order: .reverse) private var appointments: [Appointment]
    @Query(sort: \Medication.startDate, order: .reverse) private var medications: [Medication]
    @Query(sort: \LabResult.date, order: .reverse) private var labResults: [LabResult]
    @Query(sort: \MedicalProcedure.date, order: .reverse) private var procedures: [MedicalProcedure]
    @Query(sort: \Vaccination.date, order: .reverse) private var vaccinations: [Vaccination]
    @Query(sort: \Doctor.name) private var doctors: [Doctor]

    @State private var title = ""
    @State private var category: DocumentCategory = .other
    @State private var documentDate = Date()
    @State private var notes = ""
    @State private var linkTarget: DocumentLinkTarget = .none
    @State private var hasLoaded = false
    @State private var issues: [ValidationIssue] = []

    var body: some View {
        NavigationStack {
            form
        }
    }

    private var form: some View {
        Form {
            if !issues.isEmpty {
                Section { ValidationBanner(issues: issues) }
            }

            Section {
                HStack(spacing: AppSpacing.medium) {
                    DocumentThumbnail(document: document, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(document.filename.isEmpty ? "Imported file" : document.filename)
                            .font(.subheadline)
                            .lineLimit(1)
                        Text(document.fileSizeDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Document") {
                TextField("Title", text: $title, prompt: Text("Blood test results"))
                    .textInputAutocapitalization(.sentences)

                Picker("Category", selection: $category) {
                    ForEach(Array(DocumentCategory.allCases)) { option in
                        Label(option.displayName, systemImage: option.symbolName).tag(option)
                    }
                }

                DatePicker("Document date", selection: $documentDate, displayedComponents: .date)
            }

            Section {
                DocumentLinkPicker(
                    selection: $linkTarget,
                    appointments: Array(appointments.prefix(20)),
                    medications: Array(medications.prefix(20)),
                    labResults: Array(labResults.prefix(20)),
                    procedures: Array(procedures.prefix(20)),
                    vaccinations: Array(vaccinations.prefix(20)),
                    doctors: doctors
                )
            } header: {
                Text("Belongs to")
            } footer: {
                Text("A linked document appears on that record's page, and is reachable from your timeline through it.")
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...5)
            }
        }
        .navigationTitle(isNewImport ? "Document Details" : "Edit Document")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if isNewImport {
                        // The record was inserted before this form opened, so
                        // cancelling has to undo that insert.
                        modelContext.delete(document)
                        try? modelContext.save()
                    }
                    dismiss()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .fontWeight(.semibold)
            }
        }
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true

        title = document.title
        category = document.category
        documentDate = document.documentDate
        notes = document.notes
        linkTarget = DocumentLinkTarget(document: document)
    }

    private func save() {
        document.title = title.trimmed
        document.category = category
        document.documentDate = documentDate
        document.notes = notes.trimmed

        // Clear then re-apply so a changed link cannot leave the old one set.
        document.clearLinks()
        applyLink()

        issues = document.validationIssues().filter { $0.field != "File" }
        guard issues.isEmpty else { return }

        if errors.perform({ try PersistenceController.save(modelContext) }) {
            dismiss()
        }
    }

    /// Turns the picker's choice back into a relationship. This lives here
    /// rather than on `DocumentLinkTarget` because the editor is what holds the
    /// fetched records, so the enum stays a plain, hashable choice.
    private func applyLink() {
        switch linkTarget {
        case .none:
            break
        case let .appointment(id):
            document.appointment = appointments.first { $0.id == id }
        case let .medication(id):
            document.medication = medications.first { $0.id == id }
        case let .labResult(id):
            document.labResult = labResults.first { $0.id == id }
        case let .procedure(id):
            document.procedure = procedures.first { $0.id == id }
        case let .vaccination(id):
            document.vaccination = vaccinations.first { $0.id == id }
        case let .doctor(id):
            document.doctor = doctors.first { $0.id == id }
        }
    }
}

/// What a document is attached to. An enum rather than six optional pickers, so
/// the UI can present one clear choice and the model cannot end up with a
/// contradictory set of links from this form.
enum DocumentLinkTarget: Hashable {
    case none
    case appointment(UUID)
    case medication(UUID)
    case labResult(UUID)
    case procedure(UUID)
    case vaccination(UUID)
    case doctor(UUID)

    init(document: HealthDocument) {
        if let id = document.appointment?.id { self = .appointment(id) }
        else if let id = document.medication?.id { self = .medication(id) }
        else if let id = document.labResult?.id { self = .labResult(id) }
        else if let id = document.procedure?.id { self = .procedure(id) }
        else if let id = document.vaccination?.id { self = .vaccination(id) }
        else if let id = document.doctor?.id { self = .doctor(id) }
        else { self = .none }
    }

    /// The chosen record's id, or nil for `.none`.
    var identifier: UUID? {
        switch self {
        case .none: nil
        case let .appointment(id), let .medication(id), let .labResult(id),
             let .procedure(id), let .vaccination(id), let .doctor(id):
            id
        }
    }
}

struct DocumentLinkPicker: View {
    @Binding var selection: DocumentLinkTarget

    let appointments: [Appointment]
    let medications: [Medication]
    let labResults: [LabResult]
    let procedures: [MedicalProcedure]
    let vaccinations: [Vaccination]
    let doctors: [Doctor]

    var body: some View {
        Picker("Record", selection: $selection) {
            Text("Nothing yet").tag(DocumentLinkTarget.none)

            if !appointments.isEmpty {
                Section("Appointments") {
                    ForEach(appointments) { item in
                        Text("\(item.displayTitle) · \(Formatters.mediumDate(item.date))")
                            .tag(DocumentLinkTarget.appointment(item.id))
                    }
                }
            }

            if !labResults.isEmpty {
                Section("Lab results") {
                    ForEach(labResults) { item in
                        Text("\(item.displayName) · \(Formatters.mediumDate(item.date))")
                            .tag(DocumentLinkTarget.labResult(item.id))
                    }
                }
            }

            if !medications.isEmpty {
                Section("Medications") {
                    ForEach(medications) { item in
                        Text(item.displayName).tag(DocumentLinkTarget.medication(item.id))
                    }
                }
            }

            if !procedures.isEmpty {
                Section("Procedures") {
                    ForEach(procedures) { item in
                        Text("\(item.displayName) · \(Formatters.mediumDate(item.date))")
                            .tag(DocumentLinkTarget.procedure(item.id))
                    }
                }
            }

            if !vaccinations.isEmpty {
                Section("Vaccinations") {
                    ForEach(vaccinations) { item in
                        Text("\(item.displayName) · \(Formatters.mediumDate(item.date))")
                            .tag(DocumentLinkTarget.vaccination(item.id))
                    }
                }
            }

            if !doctors.isEmpty {
                Section("Providers") {
                    ForEach(doctors) { item in
                        Text(item.displayName).tag(DocumentLinkTarget.doctor(item.id))
                    }
                }
            }
        }
    }
}
