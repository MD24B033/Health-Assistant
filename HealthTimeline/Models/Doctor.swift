import Foundation
import SwiftData

/// A care provider. Modelled as an entity rather than a name string so that a
/// provider's page can show their related health history: their appointments,
/// what they prescribed, what they performed, and the paperwork they produced.
@Model
final class Doctor {
    var id: UUID = UUID()

    var name: String = ""
    var specialty: String = ""
    var organization: String = ""
    var phone: String = ""
    var email: String = ""
    var address: String = ""
    var notes: String = ""
    /// Marks a primary care provider so the Health Profile can list them
    /// without a separate many-to-many relationship.
    var isPrimary: Bool = false

    var createdAt: Date = Date()

    // MARK: Relationships

    @Relationship(deleteRule: .nullify, inverse: \Appointment.doctor)
    var appointments: [Appointment] = []

    @Relationship(deleteRule: .nullify, inverse: \Medication.prescriber)
    var prescribedMedications: [Medication] = []

    @Relationship(deleteRule: .nullify, inverse: \MedicalProcedure.doctor)
    var procedures: [MedicalProcedure] = []

    @Relationship(deleteRule: .nullify, inverse: \DoctorQuestion.doctor)
    var questions: [DoctorQuestion] = []

    @Relationship(deleteRule: .nullify, inverse: \HealthDocument.doctor)
    var documents: [HealthDocument] = []

    @Relationship(deleteRule: .nullify, inverse: \HealthNote.doctor)
    var linkedNotes: [HealthNote] = []

    init(
        name: String = "",
        specialty: String = "",
        organization: String = "",
        phone: String = "",
        email: String = "",
        address: String = "",
        notes: String = "",
        isPrimary: Bool = false
    ) {
        self.id = UUID()
        self.name = name
        self.specialty = specialty
        self.organization = organization
        self.phone = phone
        self.email = email
        self.address = address
        self.notes = notes
        self.isPrimary = isPrimary
        self.createdAt = Date()
    }
}

extension Doctor {
    var displayName: String { name.trimmed.isEmpty ? "Unnamed provider" : name }

    /// "Cardiology · City Heart Clinic"
    var subtitleLine: String {
        [specialty, organization].filter { !$0.trimmed.isEmpty }.joined(separator: " · ")
    }

    var mostRecentAppointment: Appointment? {
        appointments.max(by: { $0.date < $1.date })
    }

    var openQuestions: [DoctorQuestion] {
        questions.filter { $0.status == .open }
    }

    var searchableText: String {
        [name, specialty, organization, phone, email, address, notes].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        name.trimmed.isEmpty
            ? [.init(field: "Name", message: "Give this provider a name.")]
            : []
    }
}
