import Foundation
import SwiftData

/// A free-form health note: a journal entry, a recovery log, something to
/// remember to mention.
///
/// Notes are the escape hatch of the schema — the place for anything that does
/// not fit a structured record. They can be linked to a medication, an
/// appointment or a provider, and `showsInTimeline` lets the user decide
/// whether a note is part of their health story or just a scratch note.
@Model
final class HealthNote {
    var id: UUID = UUID()

    var date: Date = Date()
    var title: String = ""
    var body: String = ""
    /// Lowercased on write by `setTags(_:)` so tag matching is case-stable.
    var tags: [String] = []
    var showsInTimeline: Bool = true

    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    // MARK: Relationships

    var medication: Medication?
    var appointment: Appointment?
    var doctor: Doctor?

    @Relationship(deleteRule: .nullify, inverse: \HealthDocument.note)
    var documents: [HealthDocument] = []

    init(
        date: Date = Date(),
        title: String = "",
        body: String = "",
        tags: [String] = [],
        showsInTimeline: Bool = true,
        medication: Medication? = nil,
        appointment: Appointment? = nil,
        doctor: Doctor? = nil
    ) {
        self.id = UUID()
        self.date = date
        self.title = title
        self.body = body
        self.tags = HealthNote.normalize(tags)
        self.showsInTimeline = showsInTimeline
        self.medication = medication
        self.appointment = appointment
        self.doctor = doctor
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

extension HealthNote {
    static func normalize(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        return tags
            .map { $0.trimmed.lowercased() }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Accepts "sleep, recovery" or "sleep recovery" and normalizes.
    func setTags(fromText text: String) {
        let parts = text
            .components(separatedBy: CharacterSet(charactersIn: ",#\n"))
            .flatMap { $0.components(separatedBy: " ") }
        tags = HealthNote.normalize(parts)
        updatedAt = Date()
    }

    var tagsText: String { tags.joined(separator: ", ") }

    var displayTitle: String {
        if !title.trimmed.isEmpty { return title }
        let firstLine = body.components(separatedBy: .newlines).first?.trimmed ?? ""
        if !firstLine.isEmpty { return String(firstLine.prefix(60)) }
        return "Note"
    }

    /// First line or two of the body, for list rows.
    var excerpt: String {
        body.replacingOccurrences(of: "\n", with: " ").trimmed
    }

    var searchableText: String {
        ([title, body] + tags + [medication?.name ?? "", doctor?.name ?? ""])
            .joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        title.trimmed.isEmpty && body.trimmed.isEmpty
            ? [.init(field: "Note", message: "Write a title or some text before saving.")]
            : []
    }
}
