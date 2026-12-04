import Foundation
import SwiftData

/// A visit to a care provider — the hub that most other records hang off.
///
/// An appointment is both a forward-looking plan (upcoming, with questions to
/// ask) and a backward-looking record (what was said, what changed). Both live
/// in one entity; `isUpcoming` is derived from `date`, not stored, so an
/// appointment moves from one to the other on its own.
@Model
final class Appointment {
    var id: UUID = UUID()

    var date: Date = Date()
    var specialty: String = ""
    var location: String = ""
    var reason: String = ""

    /// What was discussed, in the clinician's words where the user has them.
    /// Free text because an assessment does not usefully decompose into fields.
    var symptomsDiscussed: String = ""
    var assessment: String = ""
    var testsOrdered: String = ""
    var medicationChanges: String = ""
    var recommendations: String = ""
    var notes: String = ""

    var followUpDate: Date?
    /// Set when the user has filled in what happened, which is what the Home
    /// dashboard uses to nudge "add notes from your visit".
    var isDebriefed: Bool = false

    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    // MARK: Relationships

    var doctor: Doctor?

    @Relationship(deleteRule: .nullify, inverse: \Medication.startedAtAppointment)
    var medicationsStarted: [Medication] = []

    @Relationship(deleteRule: .nullify, inverse: \Medication.stoppedAtAppointment)
    var medicationsStopped: [Medication] = []

    @Relationship(deleteRule: .nullify, inverse: \LabResult.appointment)
    var labResults: [LabResult] = []

    @Relationship(deleteRule: .nullify, inverse: \HealthObservation.discussedAt)
    var observationsDiscussed: [HealthObservation] = []

    /// Questions asked at this appointment. Nullify, not cascade: deleting an
    /// appointment must not silently delete the user's questions.
    @Relationship(deleteRule: .nullify, inverse: \DoctorQuestion.askedAt)
    var questions: [DoctorQuestion] = []

    @Relationship(deleteRule: .nullify, inverse: \HealthDocument.appointment)
    var documents: [HealthDocument] = []

    @Relationship(deleteRule: .nullify, inverse: \HealthNote.appointment)
    var linkedNotes: [HealthNote] = []

    init(
        date: Date = Date(),
        specialty: String = "",
        location: String = "",
        reason: String = "",
        symptomsDiscussed: String = "",
        assessment: String = "",
        testsOrdered: String = "",
        medicationChanges: String = "",
        recommendations: String = "",
        notes: String = "",
        followUpDate: Date? = nil,
        doctor: Doctor? = nil
    ) {
        self.id = UUID()
        self.date = date
        self.specialty = specialty
        self.location = location
        self.reason = reason
        self.symptomsDiscussed = symptomsDiscussed
        self.assessment = assessment
        self.testsOrdered = testsOrdered
        self.medicationChanges = medicationChanges
        self.recommendations = recommendations
        self.notes = notes
        self.followUpDate = followUpDate
        self.doctor = doctor
        self.createdAt = Date()
        self.updatedAt = Date()
        self.isDebriefed = false
    }
}

extension Appointment {
    var isUpcoming: Bool { date > Date() }

    var displayTitle: String {
        if let doctor, !doctor.name.trimmed.isEmpty { return doctor.name }
        if !specialty.trimmed.isEmpty { return specialty }
        if !reason.trimmed.isEmpty { return reason }
        return "Appointment"
    }

    /// "Cardiology · City Heart Clinic"
    var subtitleLine: String {
        let specialtyText = specialty.trimmed.isEmpty ? (doctor?.specialty ?? "") : specialty
        return [specialtyText, location].filter { !$0.trimmed.isEmpty }.joined(separator: " · ")
    }

    /// True once there is anything recorded about what actually happened. Used
    /// to prompt a debrief rather than to block anything.
    var hasOutcomeRecorded: Bool {
        !(assessment.trimmed.isEmpty
            && recommendations.trimmed.isEmpty
            && testsOrdered.trimmed.isEmpty
            && medicationChanges.trimmed.isEmpty
            && notes.trimmed.isEmpty)
    }

    /// Every record this appointment touches, for the "linked records" section
    /// of the detail screen.
    var linkedRecordCount: Int {
        medicationsStarted.count + medicationsStopped.count + labResults.count
            + observationsDiscussed.count + questions.count + documents.count
            + linkedNotes.count
    }

    var searchableText: String {
        [
            displayTitle, specialty, location, reason, symptomsDiscussed, assessment,
            testsOrdered, medicationChanges, recommendations, notes,
            doctor?.name ?? "", doctor?.organization ?? "",
        ].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if doctor == nil, specialty.trimmed.isEmpty, reason.trimmed.isEmpty {
            issues.append(.init(
                field: "Appointment",
                message: "Add a provider, a specialty or a reason so this visit is identifiable."
            ))
        }
        if let followUpDate, followUpDate < Calendar.current.startOfDay(for: date) {
            issues.append(.init(field: "Follow-up", message: "The follow-up date is before the appointment."))
        }
        return issues
    }
}

/// A question the user wants to ask — or did ask — a provider.
///
/// Questions live outside appointments so one can be written down weeks early
/// and then attached to the visit where it was finally asked.
@Model
final class DoctorQuestion {
    var id: UUID = UUID()

    var text: String = ""
    var answer: String = ""
    var status: QuestionStatus = QuestionStatus.open
    var createdAt: Date = Date()
    var answeredAt: Date?

    // MARK: Relationships

    /// Who the question is for, when the user knows.
    var doctor: Doctor?
    /// The appointment where it was asked.
    var askedAt: Appointment?

    init(
        text: String = "",
        answer: String = "",
        status: QuestionStatus = .open,
        doctor: Doctor? = nil,
        askedAt: Appointment? = nil
    ) {
        self.id = UUID()
        self.text = text
        self.answer = answer
        self.status = status
        self.doctor = doctor
        self.askedAt = askedAt
        self.createdAt = Date()
    }
}

extension DoctorQuestion {
    func markAnswered(_ answer: String, at appointment: Appointment? = nil) {
        self.answer = answer
        self.status = .answered
        self.answeredAt = Date()
        if let appointment { self.askedAt = appointment }
    }

    func reopen() {
        status = .open
        answeredAt = nil
    }

    var searchableText: String {
        [text, answer, doctor?.name ?? ""].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        text.trimmed.isEmpty
            ? [.init(field: "Question", message: "Write the question you want to ask.")]
            : []
    }
}
