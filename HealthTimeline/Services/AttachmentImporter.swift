import Foundation
import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Turns a picked photo or file into a `HealthDocument`.
///
/// Every failure path produces a typed `AppError` naming the file, because the
/// worst outcome here is a user who thinks their lab report is attached when it
/// is not.
enum AttachmentImporter {
    /// Per-document ceiling. Generous enough for a scanned multi-page report,
    /// low enough that the store does not become unmanageable. Bytes live in
    /// external storage, so this is about practicality, not database limits.
    static let maximumByteCount = 25 * 1024 * 1024

    static let supportedTypes: [UTType] = [.pdf, .image, .plainText, .rtf, .commaSeparatedText]

    // MARK: - Photos

    /// Loads a picked photo. `PhotosPickerItem` gives us no filename, so one is
    /// synthesised from the date — better than "Unknown".
    static func document(from item: PhotosPickerItem, suggestedTitle: String?) async throws -> HealthDocument {
        let data: Data?
        do {
            data = try await item.loadTransferable(type: Data.self)
        } catch {
            throw AppError.documentImportFailed(
                filename: suggestedTitle ?? "Photo",
                reason: error.localizedDescription
            )
        }

        guard let data else {
            throw AppError.documentImportFailed(
                filename: suggestedTitle ?? "Photo",
                reason: "The photo could not be read. It may still be downloading from iCloud — try again once it has finished."
            )
        }

        let filename = "Photo-\(Int(Date().timeIntervalSince1970)).jpg"
        try validate(byteCount: data.count, filename: filename)

        return HealthDocument(
            title: suggestedTitle ?? "Photo",
            category: .photo,
            documentDate: Date(),
            filename: filename,
            typeIdentifier: UTType.jpeg.identifier,
            byteCount: data.count,
            fileData: data,
            thumbnailData: thumbnail(forImageData: data)
        )
    }

    // MARK: - Files

    /// Reads a file chosen through `fileImporter`.
    ///
    /// Security-scoped access is started and stopped around the read: a URL
    /// from the document picker is not readable without it, and leaking the
    /// scope keeps a sandbox extension alive for the life of the process.
    static func document(from url: URL) throws -> HealthDocument {
        let filename = url.lastPathComponent
        let needsScope = url.startAccessingSecurityScopedResource()
        defer { if needsScope { url.stopAccessingSecurityScopedResource() } }

        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)
            ?? UTType(filenameExtension: url.pathExtension)

        guard let type, supportedTypes.contains(where: { type.conforms(to: $0) }) else {
            throw AppError.unsupportedFileType(filename: filename)
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw AppError.documentImportFailed(filename: filename, reason: error.localizedDescription)
        }

        try validate(byteCount: data.count, filename: filename)

        return HealthDocument(
            title: url.deletingPathExtension().lastPathComponent,
            category: suggestedCategory(for: type, filename: filename),
            documentDate: fileDate(for: url) ?? Date(),
            filename: filename,
            typeIdentifier: type.identifier,
            byteCount: data.count,
            fileData: data,
            thumbnailData: thumbnail(for: data, type: type)
        )
    }

    private static func validate(byteCount: Int, filename: String) throws {
        guard byteCount > 0 else {
            throw AppError.documentImportFailed(
                filename: filename,
                reason: "The file is empty."
            )
        }
        guard byteCount <= maximumByteCount else {
            throw AppError.documentTooLarge(
                filename: filename,
                byteCount: byteCount,
                limit: maximumByteCount
            )
        }
    }

    /// Prefers the file's own creation date, since a report's date matters more
    /// than when it was imported.
    private static func fileDate(for url: URL) -> Date? {
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        return values?.creationDate ?? values?.contentModificationDate
    }

    /// A guess from the filename, offered as a default the user can change.
    private static func suggestedCategory(for type: UTType, filename: String) -> DocumentCategory {
        let lowercased = filename.lowercased()
        if lowercased.contains("prescription") || lowercased.contains("rx") { return .prescription }
        if lowercased.contains("vaccin") || lowercased.contains("immuni") { return .vaccinationCertificate }
        if lowercased.contains("discharge") { return .dischargeSummary }
        if lowercased.contains("insurance") || lowercased.contains("policy") { return .insurance }
        if lowercased.contains("lab") || lowercased.contains("blood") || lowercased.contains("result") { return .labReport }
        if lowercased.contains("scan") || lowercased.contains("xray") || lowercased.contains("mri") || lowercased.contains("ultrasound") { return .imaging }
        if type.conforms(to: .image) { return .photo }
        return .other
    }

    // MARK: - Thumbnails

    static func thumbnail(for data: Data, type: UTType) -> Data? {
        if type.conforms(to: .pdf) { return thumbnail(forPDFData: data) }
        if type.conforms(to: .image) { return thumbnail(forImageData: data) }
        return nil
    }

    /// Downscales to a grid-sized JPEG so the document vault does not have to
    /// load full-resolution scans to draw a row.
    static func thumbnail(forImageData data: Data, maximumDimension: CGFloat = 320) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return downscale(image, maximumDimension: maximumDimension)
    }

    static func thumbnail(forPDFData data: Data, maximumDimension: CGFloat = 320) -> Data? {
        guard let document = PDFDocument(data: data),
              let page = document.page(at: 0)
        else { return nil }

        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }

        let scale = maximumDimension / max(bounds.width, bounds.height)
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        let image = page.thumbnail(of: size, for: .mediaBox)
        return image.jpegData(compressionQuality: 0.7)
    }

    private static func downscale(_ image: UIImage, maximumDimension: CGFloat) -> Data? {
        let longestSide = max(image.size.width, image.size.height)
        guard longestSide > 0 else { return nil }

        // Already small enough: re-encode rather than upscale.
        let scale = min(1, maximumDimension / longestSide)
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.7)
    }
}
