import SwiftData
import SwiftUI

/// The tab shell, wrapped in the app lock.
struct RootView: View {
    let storeFailure: AppError?

    @Environment(AppRouter.self) private var router
    @Environment(ErrorPresenter.self) private var errors
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        AppLockGate {
            TabShell(storeFailure: storeFailure)
        }
        .task {
            // Guarantees the single profile exists before any screen reads it,
            // so no view has to handle a missing profile.
            PersistenceController.profile(in: modelContext)
        }
        .sheet(isPresented: Binding(
            get: { router.isQuickAddMenuPresented },
            set: { router.isQuickAddMenuPresented = $0 }
        )) {
            QuickAddMenu()
        }
        .sheet(item: Binding(
            get: { router.quickAddDestination },
            set: { router.quickAddDestination = $0 }
        )) { destination in
            QuickAddEditor(destination: destination)
        }
        .alert(
            errors.current?.errorDescription ?? "Something went wrong",
            isPresented: Binding(
                get: { errors.current != nil },
                set: { if !$0 { errors.dismiss() } }
            ),
            presenting: errors.current
        ) { error in
            Button("OK", role: .cancel) { errors.dismiss() }
        } message: { error in
            // One `Text`: an alert's message is not a general container, so a
            // stack of labels here would not lay out as expected.
            Text([error.failureReason, error.recoverySuggestion]
                .compactMap { $0 }
                .joined(separator: "\n\n"))
        }
    }
}

private struct TabShell: View {
    let storeFailure: AppError?

    @Environment(AppRouter.self) private var router

    var body: some View {
        TabView(selection: Binding(
            get: { router.selectedTab },
            set: { router.selectedTab = $0 }
        )) {
            // Titles are literals rather than `AppTab.title` so they resolve
            // as localizable keys.
            Tab("Routine", systemImage: "checklist", value: AppTab.routine) {
                RoutineView()
            }

            Tab("Home", systemImage: "house", value: AppTab.home) {
                HomeView(storeFailure: storeFailure)
            }

            Tab("Timeline", systemImage: "list.bullet.indent", value: AppTab.timeline) {
                TimelineScreen()
            }

            Tab("Health", systemImage: "heart.text.square", value: AppTab.health) {
                HealthHubView()
            }

            Tab("Documents", systemImage: "folder", value: AppTab.documents) {
                DocumentVaultView()
            }

            // The search role gives the tab its platform-standard placement
            // and behaviour.
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                GlobalSearchView()
            }
        }
    }
}

/// Hides the app's content until the user authenticates.
///
/// The lock is a real gate, not a visual overlay: the content view is not
/// placed in the hierarchy while locked, so nothing renders behind it, nothing
/// appears in the app switcher snapshot, and no `@Query` runs against the
/// store.
struct AppLockGate<Content: View>: View {
    @ViewBuilder var content: Content

    @Environment(AppLockService.self) private var appLock

    var body: some View {
        Group {
            if appLock.isEnabled, appLock.isLocked {
                LockScreen()
                    .transition(.opacity)
            } else {
                content
            }
        }
        .animation(.easeInOut(duration: 0.2), value: appLock.isLocked)
    }
}

private struct LockScreen: View {
    @Environment(AppLockService.self) private var appLock

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            VStack(spacing: AppSpacing.large) {
                Image(systemName: appLock.availableAuthentication.symbolName)
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                VStack(spacing: AppSpacing.small) {
                    Text("Your health record is locked")
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)

                    Text("Unlock with \(appLock.availableAuthentication.displayName) to continue.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                if let error = appLock.lastError {
                    Text(error.failureReason ?? error.errorDescription ?? "")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Button {
                    Task { await appLock.authenticate() }
                } label: {
                    Label(
                        "Unlock",
                        systemImage: appLock.availableAuthentication.symbolName
                    )
                    .frame(maxWidth: 260)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(appLock.isAuthenticating)
            }
            .padding(AppSpacing.extraLarge)
        }
        .task {
            // Offer the sheet immediately so the common case is one glance and
            // no taps.
            await appLock.authenticate()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Health record locked")
    }
}
