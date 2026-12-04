import SwiftData
import SwiftUI

/// The full history of one medication or supplement.
///
/// Laid out as a story rather than a field dump: the dates and duration first,
/// then how it was taken, then why it was started and why it stopped, then
/// what the user observed, then what it is connected to — and finally what else
/// was happening when it began.
struct MedicationDetailView: View {
    @Bindable var medication: Medication

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @State private var isEditing = false
    @State private var isStopping = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                header
                historyCard
                howTakenCard

                if hasReasonContent {
                    reasonCard
                }

                if hasExperienceContent {
                    experienceCard
                }

                if !medication.notes.trimmed.isEmpty {
                    SectionCard(title: "Notes") {
                        Text(medication.notes)
                            .font(.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                linksCard

                AttachmentSection(
                    documents: medication.documents.sorted { $0.documentDate > $1.documentDate },
                    onAdd: attach,
                    onRemove: detach
                )

                TimelineContextSection(
                    date: medication.startDate,
                    excludingID: "medication-start-\(medication.id.uuidString)",
                    title: "Around the time this started"
                )
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(medication.displayName)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            MedicationEditor(medication: medication, kind: medication.kind)
        }
        .sheet(isPresented: $isStopping) {
            StopMedicationSheet(medication: medication)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            HStack(spacing: AppSpacing.small) {
                StatusBadge(
                    text: medication.status.displayName,
                    tint: medication.status.tint,
                    systemImage: medication.isActive ? "checkmark.circle.fill" : "stop.circle"
                )
                StatusBadge(text: medication.kind.displayName, tint: .secondary)
            }

            if !medication.genericName.trimmed.isEmpty {
                Text(medication.genericName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if medication.isActive {
                Button {
                    isStopping = true
                } label: {
                    Label("Stop Taking", systemImage: "stop.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .padding(.top, AppSpacing.small)
            } else {
                Button {
                    medication.resume()
                    persist()
                } label: {
                    Label("Resume", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .padding(.top, AppSpacing.small)
            }
        }
        .padding(.top, AppSpacing.small)
    }

    // MARK: Cards

    private var historyCard: some View {
        SectionCard(
            title: "History",
            footnote: medication.isActive
                ? nil
                : "Stopped items are kept so your history stays complete."
        ) {
            LabeledValueRow(label: "Started", value: Formatters.mediumDate(medication.startDate))

            if let endDate = medication.endDate {
                CardDivider()
                LabeledValueRow(label: "Stopped", value: Formatters.mediumDate(endDate))
            }

            CardDivider()
            LabeledValueRow(
                label: medication.isActive ? "Taking for" : "Taken for",
                value: medication.durationDescription
            )
        }
    }

    private var howTakenCard: some View {
        SectionCard(title: "How it is taken") {
            OptionalValueRow(label: "Dose", value: medication.doseDescription.nilIfBlank)
            if !medication.doseDescription.isEmpty { CardDivider() }

            LabeledValueRow(label: "Frequency", value: medication.frequencyDescription)
            CardDivider()
            LabeledValueRow(label: "Route", value: medication.route.displayName)

            if !medication.pharmacy.trimmed.isEmpty {
                CardDivider()
                LabeledValueRow(label: "Pharmacy", value: medication.pharmacy)
            }
        }
    }

    private var hasReasonContent: Bool {
        !medication.reasonForTaking.trimmed.isEmpty || !medication.reasonStopped.trimmed.isEmpty
    }

    private var reasonCard: some View {
        SectionCard(title: "Why") {
            OptionalValueRow(
                label: "Reason for taking",
                value: medication.reasonForTaking.nilIfBlank,
                valueIsMultiline: true
            )

            if !medication.reasonForTaking.trimmed.isEmpty, !medication.reasonStopped.trimmed.isEmpty {
                CardDivider()
            }

            OptionalValueRow(
                label: "Reason stopped",
                value: medication.reasonStopped.nilIfBlank,
                valueIsMultiline: true
            )
        }
    }

    private var hasExperienceContent: Bool {
        !medication.sideEffects.trimmed.isEmpty || !medication.effectivenessNotes.trimmed.isEmpty
    }

    private var experienceCard: some View {
        SectionCard(
            title: "Your experience",
            footnote: "Your own observations, not a clinical assessment."
        ) {
            OptionalValueRow(
                label: "Side effects",
                value: medication.sideEffects.nilIfBlank,
                valueIsMultiline: true
            )

            if !medication.sideEffects.trimmed.isEmpty, !medication.effectivenessNotes.trimmed.isEmpty {
                CardDivider()
            }

            OptionalValueRow(
                label: "Effectiveness",
                value: medication.effectivenessNotes.nilIfBlank,
                valueIsMultiline: true
            )
        }
    }

    /// Everything this medication is connected to. The relationships from the
    /// data model, made visible and navigable.
    @ViewBuilder
    private var linksCard: some View {
        let observations = medication.relatedObservations.sorted { $0.date > $1.date }
        let notes = medication.linkedNotes.sorted { $0.date > $1.date }
        let hasLinks = medication.prescriber != nil
            || medication.startedAtAppointment != nil
            || medication.stoppedAtAppointment != nil
            || !observations.isEmpty
            || !notes.isEmpty

        if hasLinks {
            SectionCard(title: "Connected records") {
                if let prescriber = medication.prescriber {
                    NavigationLink {
                        DoctorDetailView(doctor: prescriber)
                    } label: {
                        RecordRow(
                            systemImage: "person.text.rectangle",
                            tint: .blue,
                            title: prescriber.displayName,
                            subtitle: prescriber.subtitleLine.nilIfBlank ?? "Prescriber"
                        )
                    }
                    .buttonStyle(.plain)
                }

                if let appointment = medication.startedAtAppointment {
                    CardDivider()
                    NavigationLink {
                        AppointmentDetailView(appointment: appointment)
                    } label: {
                        RecordRow(
                            systemImage: "stethoscope",
                            tint: .blue,
                            title: "Started at this appointment",
                            subtitle: "\(appointment.displayTitle) · \(Formatters.mediumDate(appointment.date))"
                        )
                    }
                    .buttonStyle(.plain)
                }

                if let appointment = medication.stoppedAtAppointment {
                    CardDivider()
                    NavigationLink {
                        AppointmentDetailView(appointment: appointment)
                    } label: {
                        RecordRow(
                            systemImage: "stethoscope",
                            tint: .secondary,
                            title: "Stopped at this appointment",
                            subtitle: "\(appointment.displayTitle) · \(Formatters.mediumDate(appointment.date))"
                        )
                    }
                    .buttonStyle(.plain)
                }

                ForEach(observations) { observation in
                    CardDivider()
                    NavigationLink {
                        ObservationDetailView(observation: observation)
                    } label: {
                        RecordRow(
                            systemImage: observation.kind.symbolName,
                            tint: .orange,
                            title: observation.displayTitle,
                            subtitle: Formatters.mediumDate(observation.date)
                        )
                    }
                    .buttonStyle(.plain)
                }

                ForEach(notes) { note in
                    CardDivider()
                    NavigationLink {
                        HealthNoteDetailView(note: note)
                    } label: {
                        RecordRow(
                            systemImage: "note.text",
                            tint: .cyan,
                            title: note.displayTitle,
                            subtitle: Formatters.mediumDate(note.date)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Actions

    private func attach(_ document: HealthDocument) {
        document.medication = medication
        if document.category == .other { document.category = .prescription }
        modelContext.insert(document)
        persist()
    }

    /// Detaching unlinks rather than deletes: the file stays in the vault.
    private func detach(_ document: HealthDocument) {
        document.medication = nil
        persist()
    }

    private func persist() {
        medication.updatedAt = Date()
        errors.perform { try PersistenceController.save(modelContext) }
    }
}

/// Stopping a medication, as its own small flow.
///
/// A separate sheet rather than a field buried in the editor, because stopping
/// is a distinct event with its own date and reason — and because this is the
/// moment the user actually knows why.
struct StopMedicationSheet: View {
    @Bindable var medication: Medication

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Appointment.date, order: .reverse)
    private var appointments: [Appointment]

    @State private var endDate = Date()
    @State private var reason = ""
    @State private var status: MedicationStatus = .stopped
    @State private var linkedAppointment: Appointment?
    @State private var issues: [ValidationIssue] = []

    /// Recent appointments only — the visit that ended a medication is nearly
    /// always a recent one, and a full list would be noise.
    private var recentAppointments: [Appointment] {
        appointments.filter { $0.date <= Date() }.prefix(10).map { $0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                if !issues.isEmpty {
                    Section { ValidationBanner(issues: issues) }
                }

                Section {
                    DatePicker("Stopped on", selection: $endDate, displayedComponents: .date)

                    Picker("Status", selection: $status) {
                        Text(MedicationStatus.stopped.displayName).tag(MedicationStatus.stopped)
                        Text(MedicationStatus.discontinued.displayName).tag(MedicationStatus.discontinued)
                        Text(MedicationStatus.paused.displayName).tag(MedicationStatus.paused)
                    }
                } footer: {
                    Text(statusExplanation)
                }

                Section("Why") {
                    NotesField(
                        title: "Reason stopped",
                        text: $reason,
                        prompt: "Course finished, side effects, no longer needed…"
                    )
                }

                if !recentAppointments.isEmpty {
                    Section {
                        Picker("At appointment", selection: Binding(
                            get: { linkedAppointment?.id },
                            set: { id in
                                linkedAppointment = recentAppointments.first { $0.id == id }
                            }
                        )) {
                            Text("Not at an appointment").tag(UUID?.none)
                            ForEach(recentAppointments) { appointment in
                                Text("\(appointment.displayTitle) · \(Formatters.mediumDate(appointment.date))")
                                    .tag(UUID?.some(appointment.id))
                            }
                        }
                    } footer: {
                        Text("Linking the visit where this was stopped keeps the two connected on your timeline.")
                    }
                }
            }
            .navigationTitle("Stop \(medication.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Stop") { stop() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private var statusExplanation: String {
        switch status {
        case .paused:
            "Paused keeps this in your current list, so you remember to resume it."
        case .discontinued:
            "Discontinued means you do not expect to take this again."
        default:
            "Stopped moves this to your past medications. Nothing is deleted."
        }
    }

    private func stop() {
        issues = []
        if endDate < medication.startDate {
            issues = [.init(field: "Stopped on", message: "The stop date is before the start date.")]
            return
        }

        if status == .paused {
            // Paused is still active, so it keeps no end date — otherwise it
            // would fall out of the current list it is meant to stay in.
            medication.status = .paused
            medication.reasonStopped = reason
            medication.stoppedAtAppointment = linkedAppointment
        } else {
            medication.stop(on: endDate, reason: reason, status: status, at: linkedAppointment)
        }

        let saved = errors.perform { try PersistenceController.save(modelContext) }
        if saved { dismiss() }
    }
}
