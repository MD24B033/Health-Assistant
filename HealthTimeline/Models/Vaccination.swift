import Foundation
import SwiftData

/// One administered dose of a vaccine.
///
/// A record per dose rather than per vaccine: a three-dose course is three
/// rows, which is what puts each dose in the right place on the timeline and
/// makes "when is the next one due" a property of the last dose.
@Model
final class Vaccination {
    var id: UUID = UUID()

    var name: String = ""
    var date: Date = Date()
    /// "Dose 1", "Booster", "Annual" — free text because dose naming is not
    /// consistent between vaccines.
    var doseLabel: String = ""
    var providerName: String = ""
    var lotNumber: String = ""
    var nextDoseDate: Date?
    var notes: String = ""

    var createdAt: Date = Date()

    // MARK: Relationships

    @Relationship(deleteRule: .nullify, inverse: \HealthDocument.vaccination)
    var documents: [HealthDocument] = []

    init(
        name: String = "",
        date: Date = Date(),
        doseLabel: String = "",
        providerName: String = "",
        lotNumber: String = "",
        nextDoseDate: Date? = nil,
        notes: String = ""
    ) {
        self.id = UUID()
        self.name = name
        self.date = date
        self.doseLabel = doseLabel
        self.providerName = providerName
        self.lotNumber = lotNumber
        self.nextDoseDate = nextDoseDate
        self.notes = notes
        self.createdAt = Date()
    }
}

extension Vaccination {
    var displayName: String { name.trimmed.isEmpty ? "Vaccination" : name }

    /// "Dose 2 · City Pharmacy"
    var summaryLine: String {
        [doseLabel, providerName].filter { !$0.trimmed.isEmpty }.joined(separator: " · ")
    }

    var isNextDoseDue: Bool {
        guard let nextDoseDate else { return false }
        return nextDoseDate >= Calendar.current.startOfDay(for: Date())
    }

    var certificate: HealthDocument? {
        documents.first(where: { $0.category == .vaccinationCertificate }) ?? documents.first
    }

    var searchableText: String {
        [name, doseLabel, providerName, lotNumber, notes].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if name.trimmed.isEmpty {
            issues.append(.init(field: "Vaccine", message: "Name the vaccine."))
        }
        if let nextDoseDate, nextDoseDate < date {
            issues.append(.init(field: "Next dose", message: "The next dose is dated before this one."))
        }
        return issues
    }
}
