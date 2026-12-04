import SwiftData
import SwiftUI

@main
struct HealthTimelineApp: App {
    /// The live store, or an in-memory one if the real store cannot be opened.
    /// See `StoreLoadResult` for why the app opens at all in that case.
    private let store: StoreLoadResult

    @State private var appLock = AppLockService()
    @State private var router = AppRouter()
    @State private var errors = ErrorPresenter()

    @Environment(\.scenePhase) private var scenePhase

    init() {
        store = StoreLoadResult.load()
    }

    var body: some Scene {
        WindowGroup {
            RootView(storeFailure: store.failure)
                .environment(appLock)
                .environment(router)
                .environment(errors)
                .modelContainer(store.container)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        appLock.applicationWillEnterForeground()
                    case .inactive, .background:
                        appLock.applicationDidLeaveForeground()
                    @unknown default:
                        break
                    }
                }
        }
    }
}

/// The outcome of opening the store.
///
/// If the on-disk store cannot be opened the app still launches, on an
/// in-memory store, and says so loudly and permanently in the UI. The
/// alternative — crashing on launch — leaves the user with no way to read the
/// warning, no way to reach Export, and no idea whether their records are gone.
/// An honest degraded mode is better than a dead app.
struct StoreLoadResult {
    let container: ModelContainer
    /// Non-nil when the real store failed and this is the fallback.
    let failure: AppError?

    static func load() -> StoreLoadResult {
        do {
            return StoreLoadResult(container: try PersistenceController.makeContainer(), failure: nil)
        } catch {
            return StoreLoadResult(
                container: PersistenceController.makePreviewContainer(),
                failure: .storeUnavailable(underlying: error.localizedDescription)
            )
        }
    }
}

// MARK: - Routing

enum AppTab: String, Hashable, CaseIterable {
    case routine
    case home
    case timeline
    case health
    case documents
    case search

    var title: String {
        switch self {
        case .routine: "Routine"
        case .home: "Home"
        case .timeline: "Timeline"
        case .health: "Health"
        case .documents: "Documents"
        case .search: "Search"
        }
    }

    var symbolName: String {
        switch self {
        case .routine: "checklist"
        case .home: "house"
        case .timeline: "list.bullet.indent"
        case .health: "heart.text.square"
        case .documents: "folder"
        case .search: "magnifyingglass"
        }
    }
}

/// Cross-tab navigation and the quick-add sheet.
///
/// Kept deliberately small: per-tab navigation stays in each tab's
/// `NavigationStack`. This only handles the things that cross tab boundaries —
/// which tab is showing, and the global add flow.
@Observable
final class AppRouter {
    var selectedTab: AppTab = .routine
    var isQuickAddMenuPresented = false
    var quickAddDestination: QuickAddDestination?

    /// Opens an editor directly, skipping the quick-add menu. Used by the
    /// empty-state buttons, so "Add your first medication" goes straight to the
    /// medication form.
    func present(_ destination: QuickAddDestination) {
        isQuickAddMenuPresented = false
        quickAddDestination = destination
    }

    func switchTo(_ tab: AppTab) {
        selectedTab = tab
    }
}

/// Presents errors from anywhere without each view owning alert state.
@Observable
final class ErrorPresenter {
    var current: AppError?

    func present(_ error: AppError) {
        current = error
    }

    /// Runs a throwing operation and surfaces an `AppError` if it fails.
    /// Returns whether it succeeded, so callers can decide to dismiss.
    @discardableResult
    func perform(_ operation: () throws -> Void) -> Bool {
        do {
            try operation()
            return true
        } catch let error as AppError {
            current = error
            return false
        } catch {
            current = .saveFailed(underlying: error.localizedDescription)
            return false
        }
    }

    func dismiss() { current = nil }
}
