import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(AppLockService.self) private var appLock
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        List {
            Section {
                NavigationLink {
                    PrivacyAndSecurityView()
                } label: {
                    HubRow(
                        symbol: appLock.isEnabled ? "lock.fill" : "lock.open",
                        tint: appLock.isEnabled ? .green : .secondary,
                        title: "Privacy & Security",
                        subtitle: appLock.isEnabled
                            ? "App Lock on · \(appLock.availableAuthentication.displayName)"
                            : "App Lock off"
                    )
                }

                NavigationLink {
                    ExportView()
                } label: {
                    HubRow(
                        symbol: "square.and.arrow.up",
                        tint: .accentColor,
                        title: "Export My Health Data",
                        subtitle: "JSON, CSV and your documents"
                    )
                }
            }

            Section {
                NavigationLink {
                    AboutDataView()
                } label: {
                    HubRow(
                        symbol: "externaldrive",
                        tint: .secondary,
                        title: "Your Data",
                        subtitle: "\(PersistenceController.recordCount(in: modelContext)) records on this device"
                    )
                }
            }

            #if DEBUG
            Section {
                NavigationLink {
                    DeveloperToolsView()
                } label: {
                    HubRow(
                        symbol: "hammer",
                        tint: .orange,
                        title: "Developer Tools",
                        subtitle: "Debug builds only"
                    )
                }
            } header: {
                Text("Development")
            } footer: {
                Text("This section is compiled out of release builds, along with the sample data it loads.")
            }
            #endif

            Section {
                LabeledContent("Version") {
                    Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                }
            } footer: {
                Text("Your health information is stored on this device and is not sent anywhere.")
            }
        }
        .navigationTitle("Settings")
    }
}

// MARK: - Privacy

/// Privacy and security, written to be read rather than skipped.
///
/// The claims here are specific and checkable, because a health app that says
/// "we take your privacy seriously" and nothing else has said nothing.
struct PrivacyAndSecurityView: View {
    @Environment(AppLockService.self) private var appLock
    @Environment(ErrorPresenter.self) private var errors

    @State private var isWorking = false

    private var graceSelection: LockGracePeriod {
        LockGracePeriod(rawValue: appLock.graceInterval) ?? .oneMinute
    }

    var body: some View {
        List {
            Section {
                Toggle(isOn: Binding(
                    get: { appLock.isEnabled },
                    set: { toggleLock(to: $0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("App Lock")
                        Text(appLock.isAvailable
                             ? "Require \(appLock.availableAuthentication.displayName) to open the app"
                             : "Unavailable on this device")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!appLock.isAvailable || isWorking)

                if appLock.isEnabled {
                    Picker("Lock after", selection: Binding(
                        get: { graceSelection },
                        set: { appLock.graceInterval = $0.rawValue }
                    )) {
                        ForEach(LockGracePeriod.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }

                    Button("Lock Now", systemImage: "lock") {
                        appLock.lockNow()
                    }
                }
            } header: {
                Text("App Lock")
            } footer: {
                if appLock.isAvailable {
                    Text("A grace period means a quick trip to Photos to attach a report does not ask you to authenticate again. App Lock protects the app's screens — it is not a substitute for a device passcode, which is what encrypts the data at rest.")
                } else {
                    Text("Set up Face ID, Touch ID or a device passcode in iOS Settings to use App Lock.")
                }
            }

            Section("What this app does") {
                PrivacyPoint(
                    symbol: "iphone",
                    title: "Everything stays on this device",
                    detail: "Your records are stored in a local database. There is no account, no server and no sync."
                )
                PrivacyPoint(
                    symbol: "wifi.slash",
                    title: "No network requests",
                    detail: "The app makes none. It works fully in airplane mode."
                )
                PrivacyPoint(
                    symbol: "chart.bar.xaxis",
                    title: "No analytics and no advertising",
                    detail: "Nothing about your health, and nothing about your use of the app, is collected or measured."
                )
                PrivacyPoint(
                    symbol: "brain",
                    title: "No automated interpretation",
                    detail: "Results are shown as you recorded them. Where a value is compared against a reference range, that is arithmetic against the range you typed in, and it is labelled as such."
                )
                PrivacyPoint(
                    symbol: "square.and.arrow.up",
                    title: "You can take your data out",
                    detail: "Export produces a complete, readable copy with your documents included."
                )
                PrivacyPoint(
                    symbol: "trash",
                    title: "You can delete everything",
                    detail: "One action removes every record from this device, permanently."
                )
            }

            Section {
                NavigationLink("Export My Health Data") { ExportView() }
                NavigationLink("Delete All Health Data") { DeleteAllDataView() }
                    .foregroundStyle(.red)
            } header: {
                Text("Your data")
            }
        }
        .navigationTitle("Privacy & Security")
    }

    private func toggleLock(to enabled: Bool) {
        if enabled {
            // Turning it on requires one successful authentication, so a user
            // whose biometrics do not work cannot lock themselves out.
            isWorking = true
            Task {
                let success = await appLock.enableWithVerification()
                isWorking = false
                if !success, let error = appLock.lastError {
                    errors.present(error)
                }
            }
        } else {
            appLock.isEnabled = false
        }
    }
}

struct PrivacyPoint: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(.tint)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Data

struct AboutDataView: View {
    @Environment(\.modelContext) private var modelContext

    @Query private var medications: [Medication]
    @Query private var appointments: [Appointment]
    @Query private var labResults: [LabResult]
    @Query private var observations: [HealthObservation]
    @Query private var metrics: [MetricEntry]
    @Query private var vaccinations: [Vaccination]
    @Query private var procedures: [MedicalProcedure]
    @Query private var notes: [HealthNote]
    @Query private var documents: [HealthDocument]
    @Query private var doctors: [Doctor]

    private var documentBytes: Int {
        documents.reduce(0) { $0 + $1.byteCount }
    }

    var body: some View {
        List {
            Section("Records") {
                LabeledContent("Medications & supplements") { Text("\(medications.count)") }
                LabeledContent("Appointments") { Text("\(appointments.count)") }
                LabeledContent("Lab results") { Text("\(labResults.count)") }
                LabeledContent("Symptoms & observations") { Text("\(observations.count)") }
                LabeledContent("Measurements") { Text("\(metrics.count)") }
                LabeledContent("Vaccinations") { Text("\(vaccinations.count)") }
                LabeledContent("Procedures & stays") { Text("\(procedures.count)") }
                LabeledContent("Notes") { Text("\(notes.count)") }
                LabeledContent("Providers") { Text("\(doctors.count)") }
            }

            Section {
                LabeledContent("Documents") { Text("\(documents.count)") }
                LabeledContent("Document storage") { Text(Formatters.fileSize(documentBytes)) }
            } header: {
                Text("Files")
            } footer: {
                Text("Document files are stored alongside the database, on this device.")
            }

            Section {
                NavigationLink("Export My Health Data") { ExportView() }
                NavigationLink("Delete All Health Data") { DeleteAllDataView() }
                    .foregroundStyle(.red)
            }
        }
        .navigationTitle("Your Data")
    }
}

/// Permanent deletion, behind a typed confirmation.
struct DeleteAllDataView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ErrorPresenter.self) private var errors

    @State private var typed = ""
    @State private var isConfirming = false
    @State private var isDeleted = false

    private let phrase = "DELETE"

    private var isConfirmed: Bool {
        typed.trimmed.caseInsensitiveCompare(phrase) == .orderedSame
    }

    var body: some View {
        List {
            if isDeleted {
                Section {
                    Label("Everything has been deleted", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Your health record on this device is now empty.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    Text("This permanently removes every record and every document file from this device. It cannot be undone, and there is no backup unless you have exported your data.")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } header: {
                    Label("This cannot be undone", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }

                Section {
                    NavigationLink("Export My Health Data First") { ExportView() }
                } footer: {
                    Text("Recommended. An export is the only way to get these records back.")
                }

                Section {
                    TypedConfirmationField(phrase: phrase, entered: $typed)

                    Button("Delete All Health Data", role: .destructive) {
                        isConfirming = true
                    }
                    .disabled(!isConfirmed)
                }
            }
        }
        .navigationTitle("Delete All Data")
        .confirmationDialog(
            "Delete everything?",
            isPresented: $isConfirming,
            titleVisibility: .visible
        ) {
            Button("Delete Everything", role: .destructive) { performDelete() }
        } message: {
            Text("Every medication, appointment, result, measurement, note and document will be removed from this device.")
        }
    }

    private func performDelete() {
        let succeeded = errors.perform {
            try PersistenceController.deleteAllData(in: modelContext)
        }
        if succeeded {
            // Recreate the empty profile so the rest of the app has one.
            PersistenceController.profile(in: modelContext)
            isDeleted = true
            typed = ""
        }
    }
}
