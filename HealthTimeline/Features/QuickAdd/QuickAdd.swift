import SwiftUI

/// Everything the global add menu can create.
enum QuickAddDestination: String, Identifiable, CaseIterable {
    case observation
    case medication
    case supplement
    case measurement
    case note
    case appointment
    case labResult
    case vaccination
    case procedure
    case document
    case question

    var id: String { rawValue }

    var title: String {
        switch self {
        case .observation: "Symptom or Observation"
        case .medication: "Medication"
        case .supplement: "Supplement"
        case .measurement: "Measurement"
        case .note: "Health Note"
        case .appointment: "Appointment"
        case .labResult: "Lab Result"
        case .vaccination: "Vaccination"
        case .procedure: "Procedure or Hospital Stay"
        case .document: "Document"
        case .question: "Question for Doctor"
        }
    }

    var symbolName: String {
        switch self {
        case .observation: "waveform.path.ecg"
        case .medication: "pills.fill"
        case .supplement: "leaf.fill"
        case .measurement: "chart.xyaxis.line"
        case .note: "note.text"
        case .appointment: "stethoscope"
        case .labResult: "testtube.2"
        case .vaccination: "syringe"
        case .procedure: "scissors"
        case .document: "doc.badge.plus"
        case .question: "questionmark.bubble"
        }
    }

    var tint: Color {
        switch self {
        case .observation: .orange
        case .medication: .accentColor
        case .supplement: .green
        case .measurement: .indigo
        case .note: .cyan
        case .appointment: .blue
        case .labResult: .purple
        case .vaccination: .mint
        case .procedure: .pink
        case .document: .brown
        case .question: .teal
        }
    }

    /// The two fastest, most frequent entries are promoted to the top of the
    /// menu — logging a symptom should never take more than two taps to reach.
    static let frequent: [QuickAddDestination] = [.observation, .measurement]

    static let records: [QuickAddDestination] = [
        .medication, .supplement, .appointment, .labResult, .vaccination, .procedure,
    ]

    static let personal: [QuickAddDestination] = [.note, .question, .document]
}

/// The toolbar add button. Present in every tab, so adding is always one tap
/// from wherever the user is.
struct QuickAddButton: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button {
            router.isQuickAddMenuPresented = true
        } label: {
            Label("Add", systemImage: "plus")
        }
        .accessibilityLabel("Add a health record")
    }
}

/// The add menu.
///
/// A sheet rather than a `Menu` so the options can carry icons, colour and
/// grouping at a readable size, and so it works the same from every tab.
struct QuickAddMenu: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(QuickAddDestination.frequent) { destination in
                        row(destination, prominent: true)
                    }
                } header: {
                    Text("Quick")
                } footer: {
                    Text("These need only a description and a date — everything else is optional.")
                }

                Section("Records") {
                    ForEach(QuickAddDestination.records) { destination in
                        row(destination)
                    }
                }

                Section("Personal") {
                    ForEach(QuickAddDestination.personal) { destination in
                        row(destination)
                    }
                }
            }
            .navigationTitle("Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ destination: QuickAddDestination, prominent: Bool = false) -> some View {
        Button {
            router.present(destination)
        } label: {
            HStack(spacing: AppSpacing.medium) {
                RecordIcon(
                    systemName: destination.symbolName,
                    tint: destination.tint,
                    size: prominent ? 36 : 32
                )
                Text(destination.title)
                    .font(prominent ? .body.weight(.medium) : .body)
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.vertical, 2)
        }
    }
}

/// Maps a quick-add choice to its editor, each one presented in its own
/// navigation stack so it gets a title and Cancel/Save bar.
struct QuickAddEditor: View {
    let destination: QuickAddDestination

    var body: some View {
        switch destination {
        case .observation:
            ObservationEditor(observation: nil)
        case .medication:
            MedicationEditor(medication: nil, kind: .medication)
        case .supplement:
            MedicationEditor(medication: nil, kind: .supplement)
        case .measurement:
            MeasurementEditor(entry: nil)
        case .note:
            HealthNoteEditor(note: nil)
        case .appointment:
            AppointmentEditor(appointment: nil)
        case .labResult:
            LabResultEditor(result: nil)
        case .vaccination:
            VaccinationEditor(vaccination: nil)
        case .procedure:
            ProcedureEditor(procedure: nil)
        case .document:
            DocumentImportSheet()
        case .question:
            DoctorQuestionEditor(question: nil)
        }
    }
}
