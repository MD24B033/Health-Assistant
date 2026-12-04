import Foundation

/// The export file's schema.
///
/// Hand-written `Codable` structs rather than encoding the SwiftData models
/// directly, for three reasons:
///
/// 1. The models carry relationship cycles (a medication's appointment holds
///    that medication), which would make a direct encode recurse forever.
/// 2. The export format is a contract with the outside world and must be able
///    to stay stable while the internal model changes.
/// 3. Links can be flattened to ids here, which is what keeps the file
///    normalized and re-importable.
///
/// These types are also exactly what a future importer decodes, so this file
/// is the shared definition of "the portable form of a health record".
struct ExportPayload: Codable {
    let exportedAt: Date
    /// Bumped when the shape of this file changes, independently of the app
    /// version, so an importer can branch on it.
    let schemaVersion: String
    let appVersion: String
    let includesDocumentFiles: Bool

    let profile: ProfileDTO?
    let doctors: [DoctorDTO]
    let medications: [MedicationDTO]
    let appointments: [AppointmentDTO]
    let questions: [QuestionDTO]
    let observations: [ObservationDTO]
    let labResults: [LabResultDTO]
    let metrics: [MetricDTO]
    let vaccinations: [VaccinationDTO]
    let procedures: [ProcedureDTO]
    let notes: [NoteDTO]
    let documents: [DocumentDTO]

    var recordCount: Int {
        (profile == nil ? 0 : 1)
            + doctors.count + medications.count + appointments.count + questions.count
            + observations.count + labResults.count + metrics.count + vaccinations.count
            + procedures.count + notes.count + documents.count
    }
}

// MARK: - Profile

struct ProfileDTO: Codable {
    let id: UUID
    let displayName: String
    let dateOfBirth: Date?
    let bloodGroup: String?
    let heightCentimetres: Double?
    let importantInformation: String
    let notes: String
    let allergies: [AllergyDTO]
    let medicalHistory: [HistoryItemDTO]
    let emergencyContacts: [ContactDTO]

    init(_ profile: HealthProfile) {
        id = profile.id
        displayName = profile.displayName
        dateOfBirth = profile.dateOfBirth
        bloodGroup = profile.bloodGroup?.rawValue
        heightCentimetres = profile.heightCentimetres
        importantInformation = profile.importantInformation
        notes = profile.notes
        // Children are nested here, not referenced by id: an allergy has no
        // existence outside its profile, so there is nothing to normalize.
        allergies = profile.allergies.map(AllergyDTO.init)
        medicalHistory = profile.historyItems.map(HistoryItemDTO.init)
        emergencyContacts = profile.emergencyContacts.map(ContactDTO.init)
    }
}

struct AllergyDTO: Codable {
    let id: UUID
    let substance: String
    let kind: String
    let reaction: String
    let severity: String?
    let notes: String

    init(_ allergy: AllergyRecord) {
        id = allergy.id
        substance = allergy.substance
        kind = allergy.kind.rawValue
        reaction = allergy.reaction
        severity = allergy.severity?.rawValue
        notes = allergy.notes
    }
}

struct HistoryItemDTO: Codable {
    let id: UUID
    let title: String
    let kind: String
    let date: Date?
    let approximateDateText: String
    let relation: String
    let notes: String
    let isOngoing: Bool

    init(_ item: MedicalHistoryItem) {
        id = item.id
        title = item.title
        kind = item.kind.rawValue
        date = item.date
        approximateDateText = item.approximateDateText
        relation = item.relation
        notes = item.notes
        isOngoing = item.isOngoing
    }
}

struct ContactDTO: Codable {
    let id: UUID
    let name: String
    let relationship: String
    let phone: String
    let email: String
    let isPrimary: Bool
    let notes: String

    init(_ contact: EmergencyContact) {
        id = contact.id
        name = contact.name
        relationship = contact.relationship
        phone = contact.phone
        email = contact.email
        isPrimary = contact.isPrimary
        notes = contact.notes
    }
}

// MARK: - Providers

struct DoctorDTO: Codable {
    let id: UUID
    let name: String
    let specialty: String
    let organization: String
    let phone: String
    let email: String
    let address: String
    let notes: String
    let isPrimary: Bool

    init(_ doctor: Doctor) {
        id = doctor.id
        name = doctor.name
        specialty = doctor.specialty
        organization = doctor.organization
        phone = doctor.phone
        email = doctor.email
        address = doctor.address
        notes = doctor.notes
        isPrimary = doctor.isPrimary
    }
}

// MARK: - Medications

struct MedicationDTO: Codable {
    let id: UUID
    let name: String
    let genericName: String
    let kind: String
    let doseAmount: Double?
    let doseUnit: String
    let frequency: String
    let frequencyDetail: String
    let route: String
    let startDate: Date
    let endDate: Date?
    let status: String
    let reasonForTaking: String
    let reasonStopped: String
    let sideEffects: String
    let effectivenessNotes: String
    let notes: String
    let pharmacy: String

    // Relationships, as ids.
    let prescriberID: UUID?
    let startedAtAppointmentID: UUID?
    let stoppedAtAppointmentID: UUID?

    init(_ medication: Medication) {
        id = medication.id
        name = medication.name
        genericName = medication.genericName
        kind = medication.kind.rawValue
        doseAmount = medication.doseAmount
        doseUnit = medication.doseUnit
        frequency = medication.frequency.rawValue
        frequencyDetail = medication.frequencyDetail
        route = medication.route.rawValue
        startDate = medication.startDate
        endDate = medication.endDate
        status = medication.status.rawValue
        reasonForTaking = medication.reasonForTaking
        reasonStopped = medication.reasonStopped
        sideEffects = medication.sideEffects
        effectivenessNotes = medication.effectivenessNotes
        notes = medication.notes
        pharmacy = medication.pharmacy
        prescriberID = medication.prescriber?.id
        startedAtAppointmentID = medication.startedAtAppointment?.id
        stoppedAtAppointmentID = medication.stoppedAtAppointment?.id
    }
}

// MARK: - Appointments

struct AppointmentDTO: Codable {
    let id: UUID
    let date: Date
    let specialty: String
    let location: String
    let reason: String
    let symptomsDiscussed: String
    let assessment: String
    let testsOrdered: String
    let medicationChanges: String
    let recommendations: String
    let notes: String
    let followUpDate: Date?
    let doctorID: UUID?

    init(_ appointment: Appointment) {
        id = appointment.id
        date = appointment.date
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
        doctorID = appointment.doctor?.id
    }
}

struct QuestionDTO: Codable {
    let id: UUID
    let text: String
    let answer: String
    let status: String
    let createdAt: Date
    let answeredAt: Date?
    let doctorID: UUID?
    let askedAtAppointmentID: UUID?

    init(_ question: DoctorQuestion) {
        id = question.id
        text = question.text
        answer = question.answer
        status = question.status.rawValue
        createdAt = question.createdAt
        answeredAt = question.answeredAt
        doctorID = question.doctor?.id
        askedAtAppointmentID = question.askedAt?.id
    }
}

// MARK: - Observations

struct ObservationDTO: Codable {
    let id: UUID
    let kind: String
    let title: String
    let date: Date
    let severity: String?
    let durationMinutes: Int?
    let bodyLocation: String
    let possibleTrigger: String
    let notes: String
    let relatedMedicationID: UUID?
    let discussedAtAppointmentID: UUID?

    init(_ observation: HealthObservation) {
        id = observation.id
        kind = observation.kind.rawValue
        title = observation.title
        date = observation.date
        severity = observation.severity?.rawValue
        durationMinutes = observation.durationMinutes
        bodyLocation = observation.bodyLocation
        possibleTrigger = observation.possibleTrigger
        notes = observation.notes
        relatedMedicationID = observation.relatedMedication?.id
        discussedAtAppointmentID = observation.discussedAt?.id
    }
}

// MARK: - Labs

struct LabResultDTO: Codable {
    let id: UUID
    let testName: String
    /// Exported so an importer groups a series exactly as the app does.
    let canonicalKey: String
    let value: Double?
    let valueText: String
    let unit: String
    let referenceLow: Double?
    let referenceHigh: Double?
    let referenceText: String
    let date: Date
    let laboratory: String
    let notes: String
    let appointmentID: UUID?

    init(_ result: LabResult) {
        id = result.id
        testName = result.testName
        canonicalKey = result.canonicalKey
        value = result.value
        valueText = result.valueText
        unit = result.unit
        referenceLow = result.referenceLow
        referenceHigh = result.referenceHigh
        referenceText = result.referenceText
        date = result.date
        laboratory = result.laboratory
        notes = result.notes
        appointmentID = result.appointment?.id
    }
}

// MARK: - Metrics

struct MetricDTO: Codable {
    let id: UUID
    let kind: String
    let customName: String
    let value: Double
    let secondaryValue: Double?
    let unit: String
    let date: Date
    let notes: String

    init(_ entry: MetricEntry) {
        id = entry.id
        kind = entry.kind.rawValue
        customName = entry.customName
        value = entry.value
        secondaryValue = entry.secondaryValue
        unit = entry.unit
        date = entry.date
        notes = entry.notes
    }
}

// MARK: - Vaccinations

struct VaccinationDTO: Codable {
    let id: UUID
    let name: String
    let date: Date
    let doseLabel: String
    let providerName: String
    let lotNumber: String
    let nextDoseDate: Date?
    let notes: String

    init(_ vaccination: Vaccination) {
        id = vaccination.id
        name = vaccination.name
        date = vaccination.date
        doseLabel = vaccination.doseLabel
        providerName = vaccination.providerName
        lotNumber = vaccination.lotNumber
        nextDoseDate = vaccination.nextDoseDate
        notes = vaccination.notes
    }
}

// MARK: - Procedures

struct ProcedureDTO: Codable {
    let id: UUID
    let kind: String
    let name: String
    let date: Date
    let endDate: Date?
    let hospital: String
    let reason: String
    let findings: String
    let outcome: String
    let followUp: String
    let followUpDate: Date?
    let notes: String
    let doctorID: UUID?

    init(_ procedure: MedicalProcedure) {
        id = procedure.id
        kind = procedure.kind.rawValue
        name = procedure.name
        date = procedure.date
        endDate = procedure.endDate
        hospital = procedure.hospital
        reason = procedure.reason
        findings = procedure.findings
        outcome = procedure.outcome
        followUp = procedure.followUp
        followUpDate = procedure.followUpDate
        notes = procedure.notes
        doctorID = procedure.doctor?.id
    }
}

// MARK: - Notes

struct NoteDTO: Codable {
    let id: UUID
    let date: Date
    let title: String
    let body: String
    let tags: [String]
    let showsInTimeline: Bool
    let medicationID: UUID?
    let appointmentID: UUID?
    let doctorID: UUID?

    init(_ note: HealthNote) {
        id = note.id
        date = note.date
        title = note.title
        body = note.body
        tags = note.tags
        showsInTimeline = note.showsInTimeline
        medicationID = note.medication?.id
        appointmentID = note.appointment?.id
        doctorID = note.doctor?.id
    }
}

// MARK: - Documents

struct DocumentDTO: Codable {
    let id: UUID
    let title: String
    let category: String
    let documentDate: Date
    let notes: String
    let filename: String
    let typeIdentifier: String
    let byteCount: Int
    /// Where the bytes sit inside the export, relative to its root. `nil` when
    /// no file was stored for this record — which the README also lists.
    let exportedFilePath: String?

    let appointmentID: UUID?
    let medicationID: UUID?
    let labResultID: UUID?
    let procedureID: UUID?
    let vaccinationID: UUID?
    let observationID: UUID?
    let noteID: UUID?
    let doctorID: UUID?

    init(_ document: HealthDocument) {
        id = document.id
        title = document.title
        category = document.category.rawValue
        documentDate = document.documentDate
        notes = document.notes
        filename = document.filename
        typeIdentifier = document.typeIdentifier
        byteCount = document.byteCount
        exportedFilePath = document.fileData == nil ? nil : "documents/\(document.exportFilename)"
        appointmentID = document.appointment?.id
        medicationID = document.medication?.id
        labResultID = document.labResult?.id
        procedureID = document.procedure?.id
        vaccinationID = document.vaccination?.id
        observationID = document.observation?.id
        noteID = document.note?.id
        doctorID = document.doctor?.id
    }
}
