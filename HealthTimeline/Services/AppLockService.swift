import Foundation
import LocalAuthentication
import SwiftUI

/// Device authentication for the whole app.
///
/// App Lock is off by default and the user turns it on — a health app that
/// demands biometrics before the user has put anything in it is hostile. Once
/// on, the app locks when it leaves the foreground and relocks after a grace
/// period, so switching to Photos to attach a scan does not demand a new scan
/// of your face.
///
/// `@Observable` rather than `ObservableObject` so views read `isLocked`
/// directly and only the parts that use it invalidate.
@Observable
final class AppLockService {
    /// Whether the content is currently hidden behind the lock screen.
    private(set) var isLocked: Bool
    /// Set while the system sheet is up, to avoid asking twice.
    private(set) var isAuthenticating = false
    /// The last failure, shown on the lock screen.
    private(set) var lastError: AppError?

    /// User preference. Writing it locks or unlocks immediately so the setting
    /// has a visible effect.
    var isEnabled: Bool {
        didSet {
            guard oldValue != isEnabled else { return }
            defaults.set(isEnabled, forKey: Keys.enabled)
            isLocked = isEnabled
            if !isEnabled { lastError = nil }
        }
    }

    /// Seconds in the background before the app relocks.
    var graceInterval: TimeInterval {
        didSet { defaults.set(graceInterval, forKey: Keys.grace) }
    }

    private enum Keys {
        static let enabled = "appLock.enabled"
        static let grace = "appLock.graceInterval"
    }

    private let defaults: UserDefaults
    private let contextProvider: () -> LAContext
    private var backgroundedAt: Date?

    init(
        defaults: UserDefaults = .standard,
        contextProvider: @escaping () -> LAContext = { LAContext() }
    ) {
        self.defaults = defaults
        self.contextProvider = contextProvider

        let enabled = defaults.bool(forKey: Keys.enabled)
        self.isEnabled = enabled
        // Start locked when the feature is on, so the first frame after launch
        // is never the user's health record.
        self.isLocked = enabled

        let storedGrace = defaults.double(forKey: Keys.grace)
        self.graceInterval = storedGrace > 0 ? storedGrace : 60
    }

    // MARK: - Capability

    /// What the device can actually do, which decides the button wording and
    /// whether the setting can be turned on at all.
    var availableAuthentication: AuthenticationKind {
        let context = contextProvider()
        var error: NSError?

        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            switch context.biometryType {
            case .faceID: return .faceID
            case .touchID: return .touchID
            default: return .passcode
            }
        }
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            return .passcode
        }
        return .unavailable
    }

    var isAvailable: Bool { availableAuthentication != .unavailable }

    enum AuthenticationKind {
        case faceID
        case touchID
        case passcode
        case unavailable

        var displayName: String {
            switch self {
            case .faceID: "Face ID"
            case .touchID: "Touch ID"
            case .passcode: "Device Passcode"
            case .unavailable: "Unavailable"
            }
        }

        var symbolName: String {
            switch self {
            case .faceID: "faceid"
            case .touchID: "touchid"
            case .passcode: "lock.fill"
            case .unavailable: "lock.slash"
            }
        }
    }

    // MARK: - Unlocking

    /// Presents the system authentication sheet.
    ///
    /// `deviceOwnerAuthentication` (not `...WithBiometrics`) so a failed or
    /// unavailable biometric falls back to the passcode instead of locking the
    /// user out of their own records.
    @MainActor
    func authenticate(reason: String = "Unlock your health record") async {
        guard isLocked, !isAuthenticating else { return }

        guard isAvailable else {
            // The device lost its passcode or biometrics while the setting was
            // on. Refusing to open would strand the user's data, so we unlock
            // and tell them the lock is no longer protecting anything.
            lastError = .authenticationUnavailable(
                reason: "This device no longer has Face ID, Touch ID or a passcode set up, so App Lock cannot protect your record."
            )
            isLocked = false
            isEnabled = false
            return
        }

        isAuthenticating = true
        lastError = nil
        let context = contextProvider()
        context.localizedCancelTitle = "Cancel"

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: reason
            )
            isAuthenticating = false
            if success {
                isLocked = false
                backgroundedAt = nil
            } else {
                lastError = .authenticationFailed(reason: "Authentication was not successful.")
            }
        } catch {
            isAuthenticating = false
            lastError = Self.mapAuthenticationError(error)
        }
    }

    private static func mapAuthenticationError(_ error: Error) -> AppError {
        guard let laError = error as? LAError else {
            return .authenticationFailed(reason: error.localizedDescription)
        }

        switch laError.code {
        case .userCancel, .appCancel, .systemCancel:
            // Cancelling is a choice, not a failure. No alarming message.
            return .authenticationFailed(reason: "Unlock was cancelled.")
        case .userFallback:
            return .authenticationFailed(reason: "Enter your device passcode to continue.")
        case .biometryLockout:
            return .authenticationFailed(
                reason: "Too many failed attempts. Use your device passcode to unlock."
            )
        case .biometryNotEnrolled, .passcodeNotSet:
            return .authenticationUnavailable(
                reason: "Set up Face ID, Touch ID or a passcode in Settings to use App Lock."
            )
        case .biometryNotAvailable:
            return .authenticationUnavailable(
                reason: "Biometric authentication is not available on this device."
            )
        default:
            return .authenticationFailed(reason: laError.localizedDescription)
        }
    }

    // MARK: - Lifecycle

    /// Called when the scene leaves the foreground.
    func applicationDidLeaveForeground() {
        guard isEnabled, !isLocked else { return }
        backgroundedAt = Date()
    }

    /// Called when the scene returns. Relocks only once the grace period has
    /// passed, so a quick trip to Photos does not cost another unlock.
    func applicationWillEnterForeground() {
        guard isEnabled else { return }
        guard let backgroundedAt else { return }
        if Date().timeIntervalSince(backgroundedAt) >= graceInterval {
            isLocked = true
        }
        self.backgroundedAt = nil
    }

    /// Immediate manual lock, from Settings.
    func lockNow() {
        guard isEnabled else { return }
        isLocked = true
        backgroundedAt = nil
    }

    func dismissError() { lastError = nil }

    /// Turning the setting on requires one successful authentication, so the
    /// user cannot lock themselves out with a biometric that does not work.
    @MainActor
    func enableWithVerification() async -> Bool {
        guard isAvailable else {
            lastError = .authenticationUnavailable(
                reason: "Set up Face ID, Touch ID or a passcode in Settings first."
            )
            return false
        }

        isAuthenticating = true
        let context = contextProvider()
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Confirm it is you before turning on App Lock"
            )
            isAuthenticating = false
            if success {
                isEnabled = true
                isLocked = false
                return true
            }
            return false
        } catch {
            isAuthenticating = false
            lastError = Self.mapAuthenticationError(error)
            return false
        }
    }
}

/// Grace-period choices offered in Settings.
enum LockGracePeriod: TimeInterval, CaseIterable, Identifiable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900

    var id: TimeInterval { rawValue }

    var displayName: String {
        switch self {
        case .immediately: "Immediately"
        case .oneMinute: "After 1 minute"
        case .fiveMinutes: "After 5 minutes"
        case .fifteenMinutes: "After 15 minutes"
        }
    }
}
