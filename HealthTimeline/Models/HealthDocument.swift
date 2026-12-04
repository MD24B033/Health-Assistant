import Foundation
import SwiftData
import UniformTypeIdentifiers

/// A stored file — a lab report PDF, a prescription photo, a vaccination
/// certificate — together with what it belongs to.
///
/// **Documents are never isolated files.** Each one carries optional links to
/// the records it documents. Those links are plain to-one properties here, with
/// the matching array and `inverse:` declared on the other entity, which keeps
/// every relationship in this schema a one-to-many and avoids SwiftData's
/// many-to-many edge cases entirely.
///
/// Bytes live in `fileData` with `.externalStorage`, so SwiftData keeps them in
/// files beside the store instead of inlining them in the database. A small
/// `thumbnailData` is stored separately so a grid of documents can render
/// without faulting in every full-size file.
@Model
final class HealthDocument {
    var id: UUID = UUID()

    var title: String = ""
    var category: DocumentCategory = DocumentCategory.other
    /// When the document is *about* — the date of the report, not the import.
    var documentDate: Date = Date()
    var notes: String = ""

    var filename: String = ""
    /// UTI identifier, e.g. "com.adobe.pdf", "public.jpeg".
    var typeIdentifier: String = ""
    var byteCount: Int = 0

    @Attribute(.externalStorage)
    var fileData: Data?

    /// Small JPEG preview for images and generated page previews. Nil for files
    /// we cannot preview.
    @Attribute(.externalStorage)
    var thumbnailData: Data?

    var createdAt: Date = Date()

    // MARK: Links
    //
    // All optional. A document may be linked to nothing, or to several records
    // at once (a discharge summary that is both a procedure's and an
    // appointment's paperwork).

    var appointment: Appointment?
    var medication: Medication?
    var labResult: LabResult?
    var procedure: MedicalProcedure?
    var vaccination: Vaccination?
    var observation: HealthObservation?
    var note: HealthNote?
    var doctor: Doctor?

    init(
        title: String = "",
        category: DocumentCategory = .other,
        documentDate: Date = Date(),
        notes: String = "",
        filename: String = "",
        typeIdentifier: String = "",
        byteCount: Int = 0,
        fileData: Data? = nil,
        thumbnailData: Data? = nil
    ) {
        self.id = UUID()
        self.title = title
        self.category = category
        self.documentDate = documentDate
        self.notes = notes
        self.filename = filename
        self.typeIdentifier = typeIdentifier
        self.byteCount = byteCount
        self.fileData = fileData
        self.thumbnailData = thumbnailData
        self.createdAt = Date()
    }
}

extension HealthDocument {
    var displayTitle: String {
        if !title.trimmed.isEmpty { return title }
        if !filename.isEmpty { return filename }
        return category.displayName
    }

    var contentType: UTType? {
        typeIdentifier.isEmpty ? nil : UTType(typeIdentifier)
    }

    var isPDF: Bool { contentType?.conforms(to: .pdf) ?? false }
    var isImage: Bool { contentType?.conforms(to: .image) ?? false }

    /// `true` when the bytes are missing — an import that failed partway, or a
    /// record restored without its file. Surfaced in the UI rather than hidden,
    /// because a document that looks present but is not is worse than one
    /// labelled as missing.
    var isFileMissing: Bool { fileData == nil }

    var fileSizeDescription: String {
        byteCount > 0 ? Formatters.fileSize(byteCount) : "Unknown size"
    }

    /// Short description of what this document is attached to, e.g.
    /// "Appointment · Lab result".
    var linkSummary: String {
        var parts: [String] = []
        if appointment != nil { parts.append("Appointment") }
        if medication != nil { parts.append(medication?.kind.displayName ?? "Medication") }
        if labResult != nil { parts.append("Lab result") }
        if procedure != nil { parts.append(procedure?.kind.displayName ?? "Procedure") }
        if vaccination != nil { parts.append("Vaccination") }
        if observation != nil { parts.append(observation?.kind.displayName ?? "Observation") }
        if note != nil { parts.append("Note") }
        if doctor != nil { parts.append("Provider") }
        return parts.joined(separator: " · ")
    }

    var isLinked: Bool { !linkSummary.isEmpty }

    var searchableText: String {
        [
            title, filename, notes, category.displayName,
            appointment?.displayTitle ?? "", medication?.name ?? "",
            labResult?.testName ?? "", procedure?.name ?? "",
            vaccination?.name ?? "", doctor?.name ?? "",
        ].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if title.trimmed.isEmpty, filename.isEmpty {
            issues.append(.init(field: "Title", message: "Give this document a title."))
        }
        if fileData == nil {
            issues.append(.init(field: "File", message: "This document has no file attached."))
        }
        return issues
    }

    /// Clears every link. Used by the editor before re-applying the user's
    /// choice, so a document cannot keep a stale link.
    func clearLinks() {
        appointment = nil
        medication = nil
        labResult = nil
        procedure = nil
        vaccination = nil
        observation = nil
        note = nil
        doctor = nil
    }

    /// Filename that is safe to write into an export directory.
    var exportFilename: String {
        let base = filename.isEmpty ? displayTitle : filename
        let safe = base
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>"))
            .joined(separator: "-")
        return "\(id.uuidString)-\(safe)"
    }
}
