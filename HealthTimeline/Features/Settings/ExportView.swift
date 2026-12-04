import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// "Export My Health Data".
///
/// The export runs off the main actor because zipping a folder of scanned PDFs
/// is not instant, and the screen stays responsive with a progress indicator
/// while it does. The result is shared with `ShareLink` so the user chooses
/// where it goes — the app never sends it anywhere itself.
struct ExportView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query private var documents: [HealthDocument]

    @State private var includeDocuments = true
    @State private var includeCSVs = true
    @State private var isExporting = false
    @State private var result: ExportService.Result?

    private var documentBytes: Int {
        documents.reduce(0) { $0 + $1.byteCount }
    }

    var body: some View {
        List {
            if let result {
                Section {
                    Label("Export ready", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.body.weight(.medium))

                    LabeledContent("Records") { Text("\(result.recordCount)") }
                    LabeledContent("Document files") { Text("\(result.documentCount)") }
                    LabeledContent("Archive size") { Text(Formatters.fileSize(result.byteCount)) }

                    ShareLink(item: result.url) {
                        Label("Share Export", systemImage: "square.and.arrow.up")
                    }
                    .fontWeight(.semibold)
                } header: {
                    Text("Your export")
                } footer: {
                    Text("The archive is held temporarily on this device until you save or share it. It is not encrypted — keep it somewhere you trust.")
                }

                if !result.skippedDocuments.isEmpty {
                    Section {
                        ForEach(result.skippedDocuments, id: \.self) { name in
                            Label(name, systemImage: "exclamationmark.triangle")
                                .font(.subheadline)
                        }
                    } header: {
                        Text("Documents without files")
                    } footer: {
                        Text("These records had no stored file, so no file was written for them. Their details are still included in the JSON, and they are listed in the export's README.")
                    }
                }

                Section {
                    Button("Create Another Export") {
                        result = nil
                    }
                }
            } else {
                Section {
                    Text("Creates a complete, readable copy of your health record that you can keep, move to another device, or hand to someone who needs it.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Section {
                    Toggle("Include documents", isOn: $includeDocuments)
                    Toggle("Include spreadsheet files", isOn: $includeCSVs)
                } header: {
                    Text("What to include")
                } footer: {
                    Text(includeDocuments && documentBytes > 0
                         ? "Your \(documents.count) \(Formatters.pluralize(documents.count, "document")) add about \(Formatters.fileSize(documentBytes))."
                         : "The JSON file always contains every record in full.")
                }

                Section {
                    ExportContentRow(
                        filename: "health-record.json",
                        description: "Every record, with relationships preserved as IDs so nothing is duplicated and the structure can be read back in."
                    )
                    if includeCSVs {
                        ExportContentRow(
                            filename: "medications.csv and five more",
                            description: "Flat tables for spreadsheets. A convenience — the JSON is the complete record."
                        )
                    }
                    if includeDocuments {
                        ExportContentRow(
                            filename: "documents/",
                            description: "Your original files, each named with the ID of its entry in the JSON."
                        )
                    }
                    ExportContentRow(
                        filename: "README.md",
                        description: "What is in the archive and how the relationships are stored."
                    )
                } header: {
                    Text("In the archive")
                }

                Section {
                    Button {
                        startExport()
                    } label: {
                        HStack {
                            if isExporting {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Creating export…")
                            } else {
                                Label("Create Export", systemImage: "square.and.arrow.up")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isExporting)
                }
            }
        }
        .navigationTitle("Export")
        .interactiveDismissDisabled(isExporting)
    }

    private func startExport() {
        isExporting = true
        let options = ExportService.Options(
            includeDocuments: includeDocuments,
            includeCSVs: includeCSVs
        )

        // A fresh background `ModelContext` on the same container: fetching and
        // zipping megabytes of attachments must not block the main actor, and a
        // context may not be used across actors.
        let container = modelContext.container

        Task {
            let outcome: Swift.Result<ExportService.Result, Error> = await Task.detached(priority: .userInitiated) {
                let context = ModelContext(container)
                do {
                    return .success(try ExportService.export(from: context, options: options))
                } catch {
                    return .failure(error)
                }
            }.value

            await MainActor.run {
                isExporting = false
                switch outcome {
                case let .success(value):
                    result = value
                case let .failure(error):
                    if let appError = error as? AppError {
                        errors.present(appError)
                    } else {
                        errors.present(.exportFailed(reason: error.localizedDescription))
                    }
                }
            }
        }
    }
}

struct ExportContentRow: View {
    let filename: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(filename)
                .font(.system(.subheadline, design: .monospaced))
            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
