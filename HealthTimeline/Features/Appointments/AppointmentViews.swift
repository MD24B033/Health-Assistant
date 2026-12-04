import SwiftData
import SwiftUI

// MARK: - List

struct AppointmentListView: View {
    @Query(sort: \Appointment.date, order: .reverse)
    private var appointments: [Appointment]

    @Environment(AppRouter.self) private var router
    @State private var searchText = ""

    private var filtered: [Appointment] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return appointments }
        return appointments.filter { $0.searchableText.matchesAllTokens(of: query) }
    }

    private var upcoming: [Appointment] {
        filtered.filter(\.isUpcoming).sorted { $0.date < $1.date }
    }

    private var past: [Appointment] {
        filtered.filter { !$0.isUpcoming }
    }

    var body: some View {
        Group {
            if appointments.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.appointments.title,
                    message: EmptyStateCopy.appointments.message,
                    systemImage: EmptyStateCopy.appointments.systemImage,
                    actionTitle: "Add Appointment",
                    action: { router.present(.appointment) }
                )
            } else if filtered.isEmpty {
                NoSearchResultsView(query: searchText)
            } else {
                List {
                    if !upcoming.isEmpty {
                        Section("Upcoming") {
                            ForEach(upcoming) { appointment in
                                NavigationLink {
                                    AppointmentDetailView(appointment: appointment)
                                } label: {
                                    AppointmentRow(appointment: appointment)
                                }
                            }
                        }
                    }

                    if !past.isEmpty {
                        Section("Past") {
                            ForEach(past) { appointment in
                                NavigationLink {
                                    AppointmentDetailView(appointment: appointment)
                                } label: {
                                    AppointmentRow(appointment: appointment)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Appointments")
        .searchable(text: $searchText, prompt: "Search appointments")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.present(.appointment) } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
    }
}

struct AppointmentRow: View {
    let appointment: Appointment

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            RecordIcon(systemName: "stethoscope", tint: .blue)

            VStack(alignment: .leading, spacing: 3) {
                Text(appointment.displayTitle)
                    .font(.body.weight(.medium))

                if !appointment.subtitleLine.isEmpty {
                    Text(appointment.subtitleLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: AppSpacing.small) {
                    Text(Formatters.dateAndTime(appointment.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if appointment.linkedRecordCount > 0 {
                        Label("\(appointment.linkedRecordCount)", systemImage: "link")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if !appointment.isUpcoming, !appointment.hasOutcomeRecorded {
                    StatusBadge(text: "No notes yet", tint: .orange)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [appointment.displayTitle, appointment.subtitleLine, Formatters.dateAndTime(appointment.date)]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        )
    }
}

// MARK: - Detail

/// An appointment, with everything it touches.
///
/// For an upcoming visit the screen leads with the questions to ask; for a past
/// one it leads with what happened. Same record, different moment.
struct AppointmentDetailView: View {
    @Bindable var appointment: Appointment

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @State private var isEditing = false
    @State private var newQuestionText = ""
    @State private var answeringQuestion: DoctorQuestion?

    private var openQuestions: [DoctorQuestion] {
        appointment.questions.filter { $0.status == .open }.sorted { $0.createdAt < $1.createdAt }
    }

    private var answeredQuestions: [DoctorQuestion] {
        appointment.questions.filter { $0.status == .answered }.sorted { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                headerCard

                if appointment.isUpcoming {
                    questionsCard
                    if hasVisitContent { visitCard }
                } else {
                    if hasVisitContent {
                        visitCard
                    } else {
                        debriefPrompt
                    }
                    questionsCard
                }

                medicationChangesCard
                linkedRecordsCard

                if !appointment.notes.trimmed.isEmpty {
                    SectionCard(title: "Notes") {
                        Text(appointment.notes)
                            .font(.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                AttachmentSection(
                    documents: appointment.documents.sorted { $0.documentDate > $1.documentDate },
                    onAdd: { document in
                        document.appointment = appointment
                        modelContext.insert(document)
                        persist()
                    },
                    onRemove: { document in
                        document.appointment = nil
                        persist()
                    }
                )

                TimelineContextSection(
                    date: appointment.date,
                    excludingID: "appointment-\(appointment.id.uuidString)"
                )
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(appointment.displayTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            AppointmentEditor(appointment: appointment)
        }
        .sheet(item: $answeringQuestion) { question in
            AnswerQuestionSheet(question: question, appointment: appointment)
        }
    }

    private var headerCard: some View {
        SectionCard(title: appointment.isUpcoming ? "Upcoming visit" : "Visit") {
            LabeledValueRow(label: "When", value: Formatters.dateAndTime(appointment.date))

            if appointment.isUpcoming {
                CardDivider()
                LabeledValueRow(label: "In", value: Formatters.relativeDescription(appointment.date))
            }

            if let doctor = appointment.doctor {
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

            if !appointment.specialty.trimmed.isEmpty {
                CardDivider()
                LabeledValueRow(label: "Specialty", value: appointment.specialty)
            }

            if !appointment.location.trimmed.isEmpty {
                CardDivider()
                LabeledValueRow(label: "Location", value: appointment.location)
            }

            if !appointment.reason.trimmed.isEmpty {
                CardDivider()
                LabeledValueRow(label: "Reason", value: appointment.reason, valueIsMultiline: true)
            }

            if let followUp = appointment.followUpDate {
                CardDivider()
                LabeledValueRow(label: "Follow-up", value: Formatters.mediumDate(followUp))
            }
        }
    }

    private var hasVisitContent: Bool { appointment.hasOutcomeRecorded }

    private var visitCard: some View {
        SectionCard(
            title: "What happened",
            footnote: "As recorded by you after the visit."
        ) {
            OptionalValueRow(label: "Symptoms discussed", value: appointment.symptomsDiscussed.nilIfBlank, valueIsMultiline: true)
            OptionalValueRow(label: "Assessment", value: appointment.assessment.nilIfBlank, valueIsMultiline: true)
            OptionalValueRow(label: "Tests ordered", value: appointment.testsOrdered.nilIfBlank, valueIsMultiline: true)
            OptionalValueRow(label: "Recommendations", value: appointment.recommendations.nilIfBlank, valueIsMultiline: true)
        }
    }

    private var debriefPrompt: some View {
        SectionCard(title: "What happened") {
            InlineEmptyState(
                message: "Nothing recorded from this visit yet. What was said is the part you will want later.",
                actionTitle: "Add Visit Notes",
                action: { isEditing = true }
            )
        }
    }

    @ViewBuilder
    private var medicationChangesCard: some View {
        let started = appointment.medicationsStarted.sorted { $0.startDate > $1.startDate }
        let stopped = appointment.medicationsStopped.sorted { ($0.endDate ?? .distantPast) > ($1.endDate ?? .distantPast) }

        if !started.isEmpty || !stopped.isEmpty || !appointment.medicationChanges.trimmed.isEmpty {
            SectionCard(title: "Medication changes") {
                if !appointment.medicationChanges.trimmed.isEmpty {
                    Text(appointment.medicationChanges)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    if !started.isEmpty || !stopped.isEmpty { CardDivider() }
                }

                ForEach(Array(started.enumerated()), id: \.element.id) { index, medication in
                    NavigationLink {
                        MedicationDetailView(medication: medication)
                    } label: {
                        RecordRow(
                            systemImage: "plus.circle",
                            tint: .green,
                            title: "Started \(medication.displayName)",
                            subtitle: medication.summaryLine.nilIfBlank
                        )
                    }
                    .buttonStyle(.plain)
                    if index < started.count - 1 { CardDivider() }
                }

                if !started.isEmpty, !stopped.isEmpty { CardDivider() }

                ForEach(Array(stopped.enumerated()), id: \.element.id) { index, medication in
                    NavigationLink {
                        MedicationDetailView(medication: medication)
                    } label: {
                        RecordRow(
                            systemImage: "minus.circle",
                            tint: .secondary,
                            title: "Stopped \(medication.displayName)",
                            subtitle: medication.reasonStopped.nilIfBlank
                        )
                    }
                    .buttonStyle(.plain)
                    if index < stopped.count - 1 { CardDivider() }
                }
            }
        }
    }

    /// Questions, with inline add and a one-tap "mark answered" after the
    /// visit — the loop the brief asks for.
    private var questionsCard: some View {
        SectionCard(
            title: "Questions",
            footnote: appointment.isUpcoming
                ? "Add what you want to ask. After the visit you can mark each one answered."
                : nil
        ) {
            if appointment.questions.isEmpty {
                InlineEmptyState(message: "No questions for this visit.")
                CardDivider()
            } else {
                ForEach(Array(openQuestions.enumerated()), id: \.element.id) { index, question in
                    QuestionRow(question: question) {
                        answeringQuestion = question
                    }
                    if index < openQuestions.count - 1 { CardDivider() }
                }

                if !answeredQuestions.isEmpty {
                    if !openQuestions.isEmpty { CardDivider() }
                    ForEach(Array(answeredQuestions.enumerated()), id: \.element.id) { index, question in
                        AnsweredQuestionRow(question: question)
                        if index < answeredQuestions.count - 1 { CardDivider() }
                    }
                }
                CardDivider()
            }

            HStack(spacing: AppSpacing.small) {
                TextField("Add a question", text: $newQuestionText)
                    .textFieldStyle(.plain)
                    .onSubmit(addQuestion)

                Button("Add", action: addQuestion)
                    .font(.subheadline.weight(.medium))
                    .disabled(newQuestionText.trimmed.isEmpty)
            }
            .padding(.top, AppSpacing.tiny)
        }
    }

    @ViewBuilder
    private var linkedRecordsCard: some View {
        let labs = appointment.labResults.sorted { $0.date > $1.date }
        let observations = appointment.observationsDiscussed.sorted { $0.date > $1.date }
        let notes = appointment.linkedNotes.sorted { $0.date > $1.date }

        if !labs.isEmpty || !observations.isEmpty || !notes.isEmpty {
            SectionCard(title: "Related records") {
                ForEach(labs) { result in
                    NavigationLink {
                        LabResultDetailView(result: result)
                    } label: {
                        RecordRow(
                            systemImage: "testtube.2",
                            tint: .purple,
                            title: result.displayName,
                            subtitle: Formatters.mediumDate(result.date),
                            trailing: result.valueDescription
                        )
                    }
                    .buttonStyle(.plain)
                }

                ForEach(observations) { observation in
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

    private func addQuestion() {
        let text = newQuestionText.trimmed
        guard !text.isEmpty else { return }

        let question = DoctorQuestion(text: text, doctor: appointment.doctor, askedAt: appointment)
        modelContext.insert(question)
        newQuestionText = ""
        persist()
    }

    private func persist() {
        appointment.updatedAt = Date()
        errors.perform { try PersistenceController.save(modelContext) }
    }
}

struct QuestionRow: View {
    let question: DoctorQuestion
    let onAnswer: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            Button(action: onAnswer) {
                Image(systemName: "circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mark answered: \(question.text)")

            Text(question.text)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.vertical, AppSpacing.tiny)
    }
}

struct AnsweredQuestionRow: View {
    let question: DoctorQuestion

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(.green)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(question.text)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !question.answer.trimmed.isEmpty {
                    Text(question.answer)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, AppSpacing.tiny)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Answered: \(question.text). \(question.answer)")
    }
}

/// Recording the answer to a question.
struct AnswerQuestionSheet: View {
    @Bindable var question: DoctorQuestion
    let appointment: Appointment?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ErrorPresenter.self) private var errors

    @State private var answer = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Question") {
                    Text(question.text)
                        .font(.body)
                }

                Section {
                    TextField("What were you told?", text: $answer, axis: .vertical)
                        .lineLimit(3...10)
                } header: {
                    Text("Answer")
                } footer: {
                    Text("You can mark it answered without writing anything.")
                }
            }
            .navigationTitle("Answer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Mark Answered") {
                        question.markAnswered(answer.trimmed, at: appointment)
                        if errors.perform({ try PersistenceController.save(modelContext) }) {
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear { answer = question.answer }
        }
    }
}
