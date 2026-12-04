import SwiftData
import SwiftUI

/// The Health tab: one place that leads to every kind of record.
///
/// A hub rather than a fifth list, because the alternative is either a tab bar
/// with twelve tabs or records buried three levels deep. Counts are shown on
/// each row so the user can see where their history actually is.
struct HealthHubView: View {
    @Query private var medications: [Medication]
    @Query private var appointments: [Appointment]
    @Query private var labResults: [LabResult]
    @Query private var observations: [HealthObservation]
    @Query private var metrics: [MetricEntry]
    @Query private var vaccinations: [Vaccination]
    @Query private var procedures: [MedicalProcedure]
    @Query private var notes: [HealthNote]
    @Query private var doctors: [Doctor]
    @Query private var questions: [DoctorQuestion]
    @Query private var profiles: [HealthProfile]

    private var profile: HealthProfile? { profiles.first }

    private var medicationCount: Int { medications.filter { $0.kind == .medication }.count }
    private var supplementCount: Int { medications.filter { $0.kind == .supplement }.count }
    private var openQuestionCount: Int { questions.filter { $0.status == .open }.count }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        HealthProfileView()
                    } label: {
                        HubRow(
                            symbol: "person.text.rectangle",
                            tint: .accentColor,
                            title: "Health Profile",
                            subtitle: profileSubtitle,
                            badge: profile?.criticalAllergies.isEmpty == false ? "Allergies" : nil,
                            badgeTint: .red
                        )
                    }
                } header: {
                    Text("About you")
                } footer: {
                    Text("Blood group, allergies, medical history and emergency contacts.")
                }

                Section("Medications") {
                    NavigationLink {
                        MedicationListView(restrictedTo: .medication)
                    } label: {
                        HubRow(
                            symbol: MedicationKind.medication.symbolName,
                            tint: .accentColor,
                            title: "Medications",
                            count: medicationCount
                        )
                    }

                    NavigationLink {
                        MedicationListView(restrictedTo: .supplement)
                    } label: {
                        HubRow(
                            symbol: MedicationKind.supplement.symbolName,
                            tint: .green,
                            title: "Supplements",
                            count: supplementCount
                        )
                    }
                }

                Section("Care") {
                    NavigationLink {
                        AppointmentListView()
                    } label: {
                        HubRow(symbol: "stethoscope", tint: .blue, title: "Appointments", count: appointments.count)
                    }

                    NavigationLink {
                        DoctorQuestionsView()
                    } label: {
                        HubRow(
                            symbol: "questionmark.bubble",
                            tint: .teal,
                            title: "Questions for Doctor",
                            count: openQuestionCount,
                            countSuffix: "open"
                        )
                    }

                    NavigationLink {
                        DoctorListView()
                    } label: {
                        HubRow(symbol: "person.2", tint: .blue, title: "Providers", count: doctors.count)
                    }

                    NavigationLink {
                        ProcedureListView()
                    } label: {
                        HubRow(symbol: "scissors", tint: .pink, title: "Procedures & Stays", count: procedures.count)
                    }

                    NavigationLink {
                        VaccinationListView()
                    } label: {
                        HubRow(symbol: "syringe", tint: .mint, title: "Vaccinations", count: vaccinations.count)
                    }
                }

                Section("Records") {
                    NavigationLink {
                        LabResultsView()
                    } label: {
                        HubRow(symbol: "testtube.2", tint: .purple, title: "Lab Results", count: labResults.count)
                    }

                    NavigationLink {
                        MetricsView()
                    } label: {
                        HubRow(symbol: "chart.xyaxis.line", tint: .indigo, title: "Measurements", count: metrics.count)
                    }
                }

                Section("Personal") {
                    NavigationLink {
                        ObservationListView()
                    } label: {
                        HubRow(
                            symbol: "waveform.path.ecg",
                            tint: .orange,
                            title: "Symptoms & Observations",
                            count: observations.count
                        )
                    }

                    NavigationLink {
                        HealthNoteListView()
                    } label: {
                        HubRow(symbol: "note.text", tint: .cyan, title: "Notes", count: notes.count)
                    }
                }
            }
            .navigationTitle("Health")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    QuickAddButton()
                }
            }
        }
    }

    private var profileSubtitle: String {
        guard let profile, !profile.isEmpty else {
            return "Not set up yet"
        }
        var parts: [String] = []
        if let bloodGroup = profile.bloodGroup { parts.append(bloodGroup.displayName) }
        if !profile.allergies.isEmpty {
            let count = profile.allergies.count
            parts.append("\(count) \(count == 1 ? "allergy" : "allergies")")
        }
        if !profile.historyItems.isEmpty {
            parts.append(Formatters.count(profile.historyItems.count, "history item"))
        }
        return parts.isEmpty ? "Tap to complete" : parts.joined(separator: " · ")
    }
}

/// A hub row with an optional count on the trailing edge.
struct HubRow: View {
    let symbol: String
    var tint: Color = .accentColor
    let title: String
    var subtitle: String?
    var count: Int?
    var countSuffix: String?
    var badge: String?
    var badgeTint: Color = .secondary

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            RecordIcon(systemName: symbol, tint: tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: AppSpacing.small)

            if let badge {
                StatusBadge(text: badge, tint: badgeTint)
            }

            if let count {
                Text(countSuffix == nil ? "\(count)" : "\(count) \(countSuffix ?? "")")
                    .font(.subheadline)
                    .foregroundStyle(count == 0 ? .tertiary : .secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        var parts = [title]
        if let subtitle { parts.append(subtitle) }
        if let count {
            parts.append(count == 0 ? "none recorded" : "\(count) \(countSuffix ?? "")")
        }
        if let badge { parts.append(badge) }
        return parts.joined(separator: ", ")
    }
}
