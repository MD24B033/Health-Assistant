import SwiftData
import SwiftUI

/// Create or edit an appointment.
///
/// Split into "before" and "after" the visit. For a future date the outcome
/// fields are hidden, because there is nothing to write yet and showing six
/// empty boxes makes a simple task look like paperwork.
struct AppointmentEditor: View {
    let appointment: Appointment?

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Doctor.name) private var doctors: [Doctor]

    @State private var date = Date()
    @State private var doctor: Doctor?
    @State private var specialty = ""
    @State private var location = ""
    @State private var reason = ""
    @State private var symptomsDiscussed = ""
    @State private var assessment = ""
    @State private var testsOrdered = ""
    @State private var medicationChanges = ""
    @State private var recommendations = ""
    @State private var notes = ""
    @State private var followUpDate: Date?
    @State private var hasLoaded = false
    @State private var isAddingDoctor = false

    private var isNew: Bool { appointment == nil }
    private var isFutureDate: Bool { date > Date() }

    var body: some View {
        EditorScaffold(
            title: isNew ? "New Appointment" : "Edit Appointment",
            validate: validate,
            save: save,
            onDelete: appointment == nil ? nil : delete,
            deleteTitle: "Delete This Appointment",
            deleteConfirmation: "Lab results, questions and documents linked to this visit are kept — they will just no longer be connected to it."
        ) {
            Section {
                DatePicker("Date and time", selection: $date)

                if doctors.isEmpty {
                    Button("Add a Provider First", systemImage: "person.badge.plus") {
                        isAddingDoctor = true
                    }
                } else {
                    DoctorPicker(title: "Provider", doctors: doctors, selection: $doctor)
                    Button("Add New Provider", systemImage: "person.badge.plus") {
                        isAddingDoctor = true
                    }
                    .font(.subheadline)
                }

                TextField("Specialty", text: $specialty, prompt: Text(doctor?.specialty.nilIfBlank ?? "Cardiology"))
                    .textInputAutocapitalization(.words)

                TextField("Location", text: $location, prompt: Text("Optional"))
            } header: {
                Text("Visit")
            } footer: {
                Text("A provider, a specialty or a reason is enough to identify the visit.")
            }

            Section("Reason") {
                TextField("Why are you going?", text: $reason, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
            }

            if !isFutureDate {
                Section {
                    TextField("Symptoms discussed", text: $symptomsDiscussed, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...5)

                    TextField("Diagnosis or assessment", text: $assessment, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...5)

                    TextField("Tests ordered", text: $testsOrdered, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...4)

                    TextField("Medication changes", text: $medicationChanges, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...4)

                    TextField("Recommendations", text: $recommendations, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...5)
                } header: {
                    Text("What happened")
                } footer: {
                    Text("Record what was said in your own words. To link the actual medications started or stopped, open the medication and set \"Started at appointment\".")
                }
            }

            Section {
                OptionalDateRow(
                    title: "Follow-up scheduled",
                    date: $followUpDate,
                    defaultDate: date.adding(months: 3),
                    hint: "Set this and it appears under Upcoming on your dashboard."
                )
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Anything else"), axis: .vertical)
                    .lineLimit(2...8)
            }
        }
        .onAppear(perform: loadOnce)
        .sheet(isPresented: $isAddingDoctor) {
            DoctorEditor(doctor: nil) { created in
                // Select the provider just created, so the user is not sent
                // back to the picker to find it.
                doctor = created
                if specialty.trimmed.isEmpty { specialty = created.specialty }
            }
        }
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let appointment else { return }

        date = appointment.date
        doctor = appointment.doctor
        specialty = appointment.specialty
        location = appointment.location
        reason = appointment.reason
        symptomsDiscussed = appointment.symptomsDiscussed
        assessment = appointment.assessment
        testsOrdered = appointment.testsOrdered
        medicationChanges = appointment.medicationChanges
        recommendations = appointment.recommendations
        notes = appointment.notes
        followUpDate = appointment.followUpDate
    }

    private func validate() -> [ValidationIssue] {
        let probe = Appointment(
            date: date,
            specialty: specialty,
            reason: reason,
            followUpDate: followUpDate,
            doctor: doctor
        )
        return probe.validationIssues()
    }

    private func save() throws {
        let target: Appointment
        if let appointment {
            target = appointment
        } else {
            target = Appointment()
            modelContext.insert(target)
        }

        target.date = date
        target.doctor = doctor
        target.specialty = specialty.trimmed
        target.location = location.trimmed
        target.reason = reason.trimmed
        target.symptomsDiscussed = symptomsDiscussed.trimmed
        target.assessment = assessment.trimmed
        target.testsOrdered = testsOrdered.trimmed
        target.medicationChanges = medicationChanges.trimmed
        target.recommendations = recommendations.trimmed
        target.notes = notes.trimmed
        target.followUpDate = followUpDate
        target.isDebriefed = target.hasOutcomeRecorded
        target.updatedAt = Date()

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let appointment else { return }
        modelContext.delete(appointment)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}

// MARK: - Questions list

/// All questions across every appointment.
///
/// Open questions are the point of this screen — it is the list you read in the
/// waiting room — so they come first and answered ones collapse below.
struct DoctorQuestionsView: View {
    @Query(sort: \DoctorQuestion.createdAt, order: .reverse)
    private var questions: [DoctorQuestion]

    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var router
    @Environment(ErrorPresenter.self) private var errors

    @State private var answeringQuestion: DoctorQuestion?
    @State private var showsArchived = false

    private func withStatus(_ status: QuestionStatus) -> [DoctorQuestion] {
        questions.filter { $0.status == status }
    }

    var body: some View {
        Group {
            if questions.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.questions.title,
                    message: EmptyStateCopy.questions.message,
                    systemImage: EmptyStateCopy.questions.systemImage,
                    actionTitle: "Add a Question",
                    action: { router.present(.question) }
                )
            } else {
                List {
                    Section {
                        if withStatus(.open).isEmpty {
                            Text("Nothing outstanding.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(withStatus(.open)) { question in
                                QuestionListRow(question: question)
                                    .swipeActions(edge: .trailing) {
                                        Button("Answered", systemImage: "checkmark") {
                                            answeringQuestion = question
                                        }
                                        .tint(.green)

                                        Button("Archive", systemImage: "archivebox") {
                                            question.status = .archived
                                            errors.perform { try PersistenceController.save(modelContext) }
                                        }
                                    }
                            }
                        }
                    } header: {
                        Text("Open")
                    } footer: {
                        Text("Swipe a question to mark it answered or archive it.")
                    }

                    if !withStatus(.answered).isEmpty {
                        Section("Answered") {
                            ForEach(withStatus(.answered)) { question in
                                QuestionListRow(question: question)
                                    .swipeActions(edge: .trailing) {
                                        Button("Reopen", systemImage: "arrow.uturn.backward") {
                                            question.reopen()
                                            errors.perform { try PersistenceController.save(modelContext) }
                                        }
                                    }
                            }
                        }
                    }

                    if !withStatus(.archived).isEmpty {
                        Section {
                            DisclosureGroup("Archived (\(withStatus(.archived).count))", isExpanded: $showsArchived) {
                                ForEach(withStatus(.archived)) { question in
                                    QuestionListRow(question: question)
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Questions")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.present(.question) } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
        .sheet(item: $answeringQuestion) { question in
            AnswerQuestionSheet(question: question, appointment: question.askedAt)
        }
    }
}

struct QuestionListRow: View {
    let question: DoctorQuestion

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top, spacing: AppSpacing.small) {
                Image(systemName: question.status.symbolName)
                    .foregroundStyle(question.status == .answered ? .green : .secondary)
                    .accessibilityHidden(true)

                Text(question.text)
                    .font(.body)
                    .foregroundStyle(question.status == .open ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !question.answer.trimmed.isEmpty {
                Text(question.answer)
                    .font(.subheadline)
                    .padding(.leading, 26)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let doctor = question.doctor {
                Text("For \(doctor.displayName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 26)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Create or edit a standalone question.
struct DoctorQuestionEditor: View {
    let question: DoctorQuestion?

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Doctor.name) private var doctors: [Doctor]
    @Query(sort: \Appointment.date, order: .forward) private var appointments: [Appointment]

    @State private var text = ""
    @State private var doctor: Doctor?
    @State private var askedAt: Appointment?
    @State private var status: QuestionStatus = .open
    @State private var answer = ""
    @State private var hasLoaded = false

    @FocusState private var isTextFocused: Bool

    private var upcoming: [Appointment] {
        appointments.filter(\.isUpcoming)
    }

    var body: some View {
        EditorScaffold(
            title: question == nil ? "New Question" : "Edit Question",
            validate: {
                DoctorQuestion(text: text).validationIssues()
            },
            save: save,
            onDelete: question == nil ? nil : delete,
            deleteTitle: "Delete This Question"
        ) {
            Section {
                TextField("What do you want to ask?", text: $text, axis: .vertical)
                    .lineLimit(2...6)
                    .focused($isTextFocused)
                    .textInputAutocapitalization(.sentences)
            }

            Section {
                DoctorPicker(title: "For", doctors: doctors, selection: $doctor)

                if !upcoming.isEmpty {
                    Picker("Ask at", selection: Binding(
                        get: { askedAt?.id },
                        set: { id in askedAt = upcoming.first { $0.id == id } }
                    )) {
                        Text("Next appointment").tag(UUID?.none)
                        ForEach(upcoming) { appointment in
                            Text("\(appointment.displayTitle) · \(Formatters.mediumDate(appointment.date))")
                                .tag(UUID?.some(appointment.id))
                        }
                    }
                }
            } header: {
                Text("Who and when")
            } footer: {
                Text("Attaching a question to a visit puts it on that appointment's page, ready for the day.")
            }

            if question != nil {
                Section("Status") {
                    EnumPicker(title: "Status", selection: $status)

                    if status == .answered {
                        TextField("Answer", text: $answer, axis: .vertical)
                            .lineLimit(1...6)
                    }
                }
            }
        }
        .onAppear(perform: loadOnce)
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true

        if let question {
            text = question.text
            doctor = question.doctor
            askedAt = question.askedAt
            status = question.status
            answer = question.answer
        } else {
            isTextFocused = true
        }
    }

    private func save() throws {
        let target: DoctorQuestion
        if let question {
            target = question
        } else {
            target = DoctorQuestion()
            modelContext.insert(target)
        }

        target.text = text.trimmed
        target.doctor = doctor
        target.askedAt = askedAt
        target.status = status
        target.answer = status == .answered ? answer.trimmed : ""
        if status == .answered, target.answeredAt == nil {
            target.answeredAt = Date()
        } else if status != .answered {
            target.answeredAt = nil
        }

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let question else { return }
        modelContext.delete(question)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
