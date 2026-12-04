import Foundation

/// A single field-level problem with a record the user is editing.
///
/// Validation returns these rather than throwing, so a form can show every
/// problem at once, inline, instead of surfacing them one modal at a time.
struct ValidationIssue: Identifiable, Hashable {
    let id = UUID()
    let field: String
    let message: String
}

/// Every user-facing failure in the app.
///
/// The rule this type exists to enforce: **health information is never
/// silently discarded.** Each case carries a message that says what happened
/// and, where relevant, that the user's data was left untouched.
enum AppError: LocalizedError, Identifiable {
    /// A record failed validation and was not saved.
    case validationFailed([ValidationIssue])
    /// The store could not be written.
    case saveFailed(underlying: String)
    /// The store could not be created at launch.
    case storeUnavailable(underlying: String)
    /// A file could not be read from Photos or Files.
    case documentImportFailed(filename: String, reason: String)
    /// A file was larger than the app will store inline.
    case documentTooLarge(filename: String, byteCount: Int, limit: Int)
    /// The file's type is not something we can store meaningfully.
    case unsupportedFileType(filename: String)
    /// Export could not complete.
    case exportFailed(reason: String)
    /// Biometric or passcode authentication did not succeed.
    case authenticationFailed(reason: String)
    /// Device authentication is not available but app lock is on.
    case authenticationUnavailable(reason: String)
    /// Photos or Files access was refused.
    case permissionDenied(what: String)
    /// A likely duplicate was detected; the user decides.
    case possibleDuplicate(description: String)

    var id: String { errorDescription ?? UUID().uuidString }

    var errorDescription: String? {
        switch self {
        case let .validationFailed(issues):
            if issues.count == 1 { return issues[0].message }
            return "This record is missing some information."
        case .saveFailed:
            return "Your changes could not be saved."
        case .storeUnavailable:
            return "Your health record could not be opened."
        case let .documentImportFailed(filename, _):
            return "\(filename) could not be imported."
        case let .documentTooLarge(filename, _, _):
            return "\(filename) is too large to store."
        case let .unsupportedFileType(filename):
            return "\(filename) is not a supported file type."
        case .exportFailed:
            return "Your export could not be created."
        case .authenticationFailed:
            return "Unlock failed."
        case .authenticationUnavailable:
            return "App Lock is unavailable."
        case let .permissionDenied(what):
            return "\(what) access is not allowed."
        case .possibleDuplicate:
            return "This looks like a record you already have."
        }
    }

    var failureReason: String? {
        switch self {
        case let .validationFailed(issues):
            guard issues.count > 1 else { return nil }
            return issues.map { "• \($0.field): \($0.message)" }.joined(separator: "\n")
        case let .saveFailed(underlying):
            return "Nothing was lost — your entry is still on screen. \(underlying)"
        case let .storeUnavailable(underlying):
            return underlying
        case let .documentImportFailed(_, reason):
            return reason
        case let .documentTooLarge(_, byteCount, limit):
            return "The file is \(Formatters.fileSize(byteCount)); the limit is \(Formatters.fileSize(limit)) per document."
        case .unsupportedFileType:
            return "Attach a PDF, an image, or a text file."
        case let .exportFailed(reason):
            return reason
        case let .authenticationFailed(reason):
            return reason
        case let .authenticationUnavailable(reason):
            return reason
        case let .permissionDenied(what):
            return "Allow \(what.lowercased()) access in Settings to attach files from there."
        case let .possibleDuplicate(description):
            return description
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .validationFailed:
            "Fill in the highlighted fields and try again."
        case .saveFailed:
            "Try saving again. If it keeps failing, export your data from Settings before making more changes."
        case .storeUnavailable:
            "Restart the app. If this continues, your data may need to be restored from an export."
        case .documentImportFailed:
            "Try choosing the file again, or pick a different copy of it."
        case .documentTooLarge:
            "Attach a smaller file, or a photo instead of a scan."
        case .unsupportedFileType:
            nil
        case .exportFailed:
            "Try again. If it keeps failing, export fewer documents by turning off Include Documents."
        case .authenticationFailed:
            "Try again, or use your device passcode."
        case .authenticationUnavailable:
            "Set up Face ID, Touch ID or a passcode in Settings to use App Lock."
        case .permissionDenied:
            "Open Settings to change this."
        case .possibleDuplicate:
            "Save it anyway if it is a separate record — repeat courses of the same medication are normal."
        }
    }

    /// Validation problems, for inline field highlighting.
    var issues: [ValidationIssue] {
        if case let .validationFailed(issues) = self { return issues }
        return []
    }

    /// `true` when the user can reasonably choose to proceed regardless.
    var isAdvisory: Bool {
        if case .possibleDuplicate = self { return true }
        return false
    }
}
