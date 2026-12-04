import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The "Attachments" block used on every detail screen.
///
/// Shows what is attached, lets the user add a photo or a file, and never
/// pretends a file is there when it is not — a document whose bytes are
/// missing is labelled as such rather than shown as a blank tile.
struct AttachmentSection: View {
    let documents: [HealthDocument]
    /// Called with a newly imported document so the caller can link it to its
    /// record and insert it.
    let onAdd: (HealthDocument) -> Void
    var onRemove: ((HealthDocument) -> Void)?

    @Environment(ErrorPresenter.self) private var errors

    @State private var photoItem: PhotosPickerItem?
    @State private var isFileImporterPresented = false

    var body: some View {
        SectionCard(title: "Attachments") {
            if documents.isEmpty {
                InlineEmptyState(message: "No files attached yet.")
                CardDivider()
            } else {
                ForEach(Array(documents.enumerated()), id: \.element.id) { index, document in
                    NavigationLink {
                        DocumentDetailView(document: document)
                    } label: {
                        AttachmentRow(document: document)
                    }
                    .buttonStyle(.plain)

                    if let onRemove {
                        Button("Detach", systemImage: "minus.circle") {
                            onRemove(document)
                        }
                        .font(.footnote)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 44)
                        .accessibilityLabel("Detach \(document.displayTitle)")
                    }

                    if index < documents.count - 1 {
                        CardDivider()
                    }
                }
                CardDivider()
            }

            HStack(spacing: AppSpacing.regular) {
                PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                    Label("Add Photo", systemImage: "photo.on.rectangle")
                        .font(.subheadline)
                }

                Button {
                    isFileImporterPresented = true
                } label: {
                    Label("Add File", systemImage: "doc.badge.plus")
                        .font(.subheadline)
                }
            }
            .padding(.top, AppSpacing.tiny)
        }
        .onChange(of: photoItem) { _, newValue in
            guard let newValue else { return }
            Task { await importPhoto(newValue) }
        }
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: AttachmentImporter.supportedTypes,
            allowsMultipleSelection: true
        ) { result in
            importFiles(result)
        }
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        do {
            let document = try await AttachmentImporter.document(from: item, suggestedTitle: "Photo")
            await MainActor.run {
                onAdd(document)
                photoItem = nil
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

    private func importFiles(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            // Each file is imported independently: one bad file in a multi-select
            // must not discard the ones that read fine.
            var failures: [AppError] = []
            for url in urls {
                do {
                    onAdd(try AttachmentImporter.document(from: url))
                } catch let error as AppError {
                    failures.append(error)
                } catch {
                    failures.append(.documentImportFailed(
                        filename: url.lastPathComponent,
                        reason: error.localizedDescription
                    ))
                }
            }
            if let first = failures.first { errors.present(first) }

        case let .failure(error):
            errors.present(.documentImportFailed(filename: "File", reason: error.localizedDescription))
        }
    }
}

/// One attachment row: thumbnail, title, and what it is.
struct AttachmentRow: View {
    let document: HealthDocument

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            DocumentThumbnail(document: document, size: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(document.displayTitle)
                    .font(.body)
                    .lineLimit(2)

                HStack(spacing: AppSpacing.tiny) {
                    Text(document.category.displayName)
                    Text("·")
                    Text(document.fileSizeDescription)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if document.isFileMissing {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("File missing")
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, AppSpacing.tiny)
        .accessibilityElement(children: .combine)
    }
}

/// Thumbnail or type icon for a document.
struct DocumentThumbnail: View {
    let document: HealthDocument
    var size: CGFloat = 56

    var body: some View {
        Group {
            if let data = document.thumbnailData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: document.category.symbolName)
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                .fill(Color(.tertiarySystemFill))
        )
        .accessibilityHidden(true)
    }
}

/// Renders a document's contents: PDF pages, an image, or an honest message.
struct DocumentPreview: View {
    let document: HealthDocument

    var body: some View {
        if let data = document.fileData {
            if document.isPDF {
                PDFKitView(data: data)
                    .accessibilityLabel("PDF: \(document.displayTitle)")
            } else if document.isImage, let image = UIImage(data: data) {
                ScrollView([.horizontal, .vertical]) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
                .accessibilityLabel("Image: \(document.displayTitle)")
            } else if let text = String(data: data, encoding: .utf8) {
                ScrollView {
                    Text(text)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
            } else {
                ContentUnavailableView(
                    "Cannot preview this file",
                    systemImage: "doc.questionmark",
                    description: Text("The file is stored safely and will be included in your export. It just cannot be shown here.")
                )
            }
        } else {
            ContentUnavailableView(
                "File missing",
                systemImage: "exclamationmark.triangle",
                description: Text("This record exists but its file was not stored. The details you typed are unaffected — re-attach the file to restore it.")
            )
        }
    }
}

/// Minimal `PDFView` wrapper. PDFKit is used rather than QuickLook because the
/// bytes live in the store, not in a file on disk.
struct PDFKitView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .systemBackground
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        // Only rebuild when the bytes actually change; re-creating the document
        // on every update would reset the user's scroll position.
        if view.document?.dataRepresentation() != data {
            view.document = PDFDocument(data: data)
        }
    }
}

/// Wraps a document's bytes so `ShareLink` can offer it as a real file.
struct ExportedFile: Transferable {
    let data: Data
    let filename: String
    let type: UTType

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .data) { file in
            file.data
        }
        .suggestedFileName { $0.filename }
    }
}
