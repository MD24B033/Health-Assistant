import SwiftUI

/// The frame every editor form sits in.
///
/// One place for the behaviour that must be identical across eleven forms:
/// Cancel and Save, validation shown only after an attempt to save, and a save
/// that surfaces a store failure instead of swallowing it. If saving fails, the
/// sheet stays open with the user's typing intact — a health app must never
/// dismiss a form over data it did not manage to write.
struct EditorScaffold<Content: View>: View {
    let title: String
    /// Collected when Save is tapped. Empty means valid.
    let validate: () -> [ValidationIssue]
    /// Performs the insert/update and the save. Throwing aborts the dismissal.
    let save: () throws -> Void
    var saveTitle: String = "Save"
    /// Shown as a destructive row at the bottom, for editors of existing
    /// records.
    var onDelete: (() -> Void)?
    var deleteTitle: String = "Delete"
    var deleteConfirmation: String?
    @ViewBuilder var content: Content

    @State private var issues: [ValidationIssue] = []
    @State private var hasAttemptedSave = false
    @State private var isConfirmingDelete = false

    @Environment(\.dismiss) private var dismiss
    @Environment(ErrorPresenter.self) private var errors

    var body: some View {
        NavigationStack {
            Form {
                if hasAttemptedSave, !issues.isEmpty {
                    Section {
                        ValidationBanner(issues: issues)
                    }
                }

                content

                if let onDelete {
                    Section {
                        Button(deleteTitle, systemImage: "trash", role: .destructive) {
                            isConfirmingDelete = true
                        }
                    } footer: {
                        if let deleteConfirmation {
                            Text(deleteConfirmation)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saveTitle) { attemptSave() }
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog(
                deleteTitle,
                isPresented: $isConfirmingDelete,
                titleVisibility: .visible
            ) {
                Button(deleteTitle, role: .destructive) {
                    onDelete?()
                    dismiss()
                }
            } message: {
                Text(deleteConfirmation ?? "This cannot be undone.")
            }
        }
    }

    private func attemptSave() {
        hasAttemptedSave = true
        issues = validate()
        guard issues.isEmpty else { return }

        do {
            try save()
            dismiss()
        } catch let error as AppError {
            errors.present(error)
        } catch {
            errors.present(.saveFailed(underlying: error.localizedDescription))
        }
    }
}

/// Toolbar Edit button that presents an editor sheet.
struct EditToolbarButton<Editor: View>: View {
    @ViewBuilder var editor: Editor
    @State private var isPresented = false

    var body: some View {
        Button("Edit") { isPresented = true }
            .sheet(isPresented: $isPresented) { editor }
    }
}

/// A destructive delete action with confirmation, used from detail screens.
struct DeleteRecordButton: View {
    let title: String
    let message: String
    let action: () -> Void

    @State private var isConfirming = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button(title, systemImage: "trash", role: .destructive) {
            isConfirming = true
        }
        .confirmationDialog(title, isPresented: $isConfirming, titleVisibility: .visible) {
            Button(title, role: .destructive) {
                action()
                dismiss()
            }
        } message: {
            Text(message)
        }
    }
}
