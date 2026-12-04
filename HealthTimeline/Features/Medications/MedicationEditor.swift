import SwiftData
import SwiftUI

/// Create or edit a medication or supplement.
///
/// Edits are staged in local `@State` and written to the model only on Save, so
/// Cancel genuinely cancels. Editing a SwiftData model's properties directly
/// through `@Bindable` would mutate the stored object as the user types, and a
/// later Cancel would have nothing to undo.
struct MedicationEditor: View {
    /// `nil` creates a new record.
    let medication: Medication?
    let kind: MedicationKind

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \Doctor.name) private var doctors: [Doctor]
    @Query(sort: \Appointment.date, order: .reverse) private var appointments: [Appointment]
    @Query private var existingMedications: [Medication]

    @State private var form = MedicationForm()
    @State private var hasLoaded = false
    @State private var duplicateWarning: String?

    private var isNew: Bool { medication == nil }

    private var title: String {
        isNew ? "New \(kind.displayName)" : "Edit \(kind.displayName)"
    }

    var body: some View {
        EditorScaffold(
            title: title,
            validate: { form.validationIssues(kind: kind) },
            save: save,
            onDelete: medication == nil ? nil : delete,
            deleteTitle: "Delete This Record",
            deleteConfirmation: "This removes the whole history of this \(kind.displayName.lowercased()), including when it was started and stopped. To keep the history and just mark it as no longer taken, cancel and use Stop Taking instead."
        ) {
            Section {
                TextField("Name", text: $form.name, prompt: Text(kind == .supplement ? "Vitamin D" : "Medication name"))
                    .textInputAutocapitalization(.words)

                TextField("Generic name", text: $form.genericName, prompt: Text("Optional"))
                    .textInputAutocapitalization(.words)
            } header: {
                Text("What")
            } footer: {
                if let duplicateWarning {
                    Text(duplicateWarning)
                        .foregroundStyle(.orange)
                }
            }

            Section("Dose") {
                DecimalField(title: "Amount", value: $form.doseAmount, prompt: "Optional")
                TextField("Unit", text: $form.doseUnit, prompt: Text(kind == .supplement ? "IU" : "mg"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                EnumPicker(title: "Frequency", selection: $form.frequency)

                if form.frequency == .custom {
                    TextField("Describe the schedule", text: $form.frequencyDetail, axis: .vertical)
                        .lineLimit(1...3)
                }

                EnumPicker(title: "Route", selection: $form.route)
            }

            Section {
                DatePicker("Start date", selection: $form.startDate, displayedComponents: .date)

                EnumPicker(title: "Status", selection: $form.status)

                if form.status.isEnded {
                    DatePicker(
                        "End date",
                        selection: Binding(
                            get: { form.endDate ?? Date() },
                            set: { form.endDate = $0 }
                        ),
                        displayedComponents: .date
                    )
                }
            } header: {
                Text("When")
            } footer: {
                Text(form.status.isActive
                     ? "Leave this as Current while you are still taking it. When you stop, the record is kept and moves to your past list."
                     : "An end date is needed so this appears correctly on your timeline.")
            }

            Section("Why") {
                TextField("Reason for taking", text: $form.reasonForTaking, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)

                if form.status.isEnded {
                    TextField("Reason stopped", text: $form.reasonStopped, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...4)
                }
            }

            Section {
                DoctorPicker(title: "Prescriber", doctors: doctors, selection: $form.prescriber)

                if !pastAppointments.isEmpty {
                    Picker("Started at appointment", selection: Binding(
                        get: { form.startedAtAppointment?.id },
                        set: { id in form.startedAtAppointment = pastAppointments.first { $0.id == id } }
                    )) {
                        Text("None").tag(UUID?.none)
                        ForEach(pastAppointments) { appointment in
                            Text("\(appointment.displayTitle) · \(Formatters.mediumDate(appointment.date))")
                                .tag(UUID?.some(appointment.id))
                        }
                    }
                }

                TextField("Pharmacy", text: $form.pharmacy, prompt: Text("Optional"))
            } header: {
                Text("Who")
            } footer: {
                Text("Linking a prescriber and the visit it started at is what connects this to the rest of your history.")
            }

            Section("Your experience") {
                TextField("Side effects", text: $form.sideEffects, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
                TextField("Effectiveness", text: $form.effectivenessNotes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
            }

            Section("Notes") {
                TextField("Notes", text: $form.notes, prompt: Text("Anything else worth remembering"), axis: .vertical)
                    .lineLimit(2...8)
            }
        }
        .onAppear(perform: loadOnce)
        .onChange(of: form.name) { _, _ in checkForDuplicate() }
    }

    private var pastAppointments: [Appointment] {
        appointments.filter { $0.date <= Date() }.prefix(15).map { $0 }
    }

    // MARK: Loading

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        if let medication {
            form = MedicationForm(medication: medication)
        } else {
            form = MedicationForm()
            form.kind = kind
        }
    }

    /// Warns about a likely duplicate without blocking: starting the same
    /// medication again later is normal and must stay possible.
    private func checkForDuplicate() {
        let name = form.name.trimmed
        guard isNew, name.count >= 3 else {
            duplicateWarning = nil
            return
        }

        let matches = existingMedications.filter {
            $0.kind == kind && $0.name.trimmed.caseInsensitiveCompare(name) == .orderedSame
        }

        guard let match = matches.first else {
            duplicateWarning = nil
            return
        }

        if match.isActive {
            duplicateWarning = "You already have a current record for \(match.name), started \(Formatters.mediumDate(match.startDate)). Add this only if it is a separate course."
        } else {
            duplicateWarning = "You took \(match.name) before, until \(match.endDate.map(Formatters.mediumDate) ?? "an unrecorded date"). Adding this creates a second, separate course — which is usually what you want."
        }
    }

    // MARK: Saving

    private func save() throws {
        let target: Medication
        if let medication {
            target = medication
        } else {
            target = Medication()
            modelContext.insert(target)
        }

        form.apply(to: target, kind: kind)
        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let medication else { return }
        modelContext.delete(medication)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}

/// Editable copy of a medication's fields.
///
/// A plain struct, so the form owns its own state and the stored record is only
/// touched by `apply(to:kind:)`.
struct MedicationForm {
    var name: String = ""
    var genericName: String = ""
    var kind: MedicationKind = .medication
    var doseAmount: Double?
    var doseUnit: String = ""
    var frequency: DoseFrequency = .onceDaily
    var frequencyDetail: String = ""
    var route: MedicationRoute = .oral
    var startDate: Date = Date()
    var endDate: Date?
    var status: MedicationStatus = .current
    var reasonForTaking: String = ""
    var reasonStopped: String = ""
    var sideEffects: String = ""
    var effectivenessNotes: String = ""
    var notes: String = ""
    var pharmacy: String = ""
    var prescriber: Doctor?
    var startedAtAppointment: Appointment?

    init() {}

    init(medication: Medication) {
        name = medication.name
        genericName = medication.genericName
        kind = medication.kind
        doseAmount = medication.doseAmount
        doseUnit = medication.doseUnit
        frequency = medication.frequency
        frequencyDetail = medication.frequencyDetail
        route = medication.route
        startDate = medication.startDate
        endDate = medication.endDate
        status = medication.status
        reasonForTaking = medication.reasonForTaking
        reasonStopped = medication.reasonStopped
        sideEffects = medication.sideEffects
        effectivenessNotes = medication.effectivenessNotes
        notes = medication.notes
        pharmacy = medication.pharmacy
        prescriber = medication.prescriber
        startedAtAppointment = medication.startedAtAppointment
    }

    /// Validated against a temporary object, so the rules live on the model and
    /// are shared with any future importer rather than duplicated here.
    func validationIssues(kind: MedicationKind) -> [ValidationIssue] {
        let probe = Medication(
            name: name,
            kind: kind,
            startDate: startDate,
            endDate: status.isActive ? nil : endDate,
            status: status
        )
        return probe.validationIssues()
    }

    func apply(to medication: Medication, kind: MedicationKind) {
        medication.name = name.trimmed
        medication.genericName = genericName.trimmed
        medication.kind = kind
        medication.doseAmount = doseAmount
        medication.doseUnit = doseUnit.trimmed
        medication.frequency = frequency
        medication.frequencyDetail = frequencyDetail.trimmed
        medication.route = route
        medication.startDate = startDate
        medication.status = status
        // An active status must not keep a stale end date behind it.
        medication.endDate = status.isActive ? nil : endDate
        medication.reasonForTaking = reasonForTaking.trimmed
        medication.reasonStopped = status.isActive ? "" : reasonStopped.trimmed
        medication.sideEffects = sideEffects.trimmed
        medication.effectivenessNotes = effectivenessNotes.trimmed
        medication.notes = notes.trimmed
        medication.pharmacy = pharmacy.trimmed
        medication.prescriber = prescriber
        medication.startedAtAppointment = startedAtAppointment
        medication.updatedAt = Date()
    }
}
