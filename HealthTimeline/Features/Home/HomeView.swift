import SwiftData
import SwiftUI

/// The dashboard.
///
/// The ordering is deliberate and is the whole design of this screen: what is
/// true right now (medications, critical allergies), then what is coming, then
/// what just happened, then what is outstanding. Anything that is empty is
/// omitted rather than shown as a zero — a calm dashboard is one that only
/// tells you things.
struct HomeView: View {
    let storeFailure: AppError?

    @Environment(AppRouter.self) private var router

    @Query(filter: #Predicate<Medication> { $0.endDate == nil })
    private var openMedications: [Medication]

    @Query(sort: \Appointment.date, order: .forward)
    private var appointments: [Appointment]

    @Query(sort: \LabResult.date, order: .reverse)
    private var labResults: [LabResult]

    @Query(sort: \HealthObservation.date, order: .reverse)
    private var observations: [HealthObservation]

    @Query(sort: \DoctorQuestion.createdAt, order: .reverse)
    private var questions: [DoctorQuestion]

    @Query(sort: \Vaccination.date, order: .reverse)
    private var vaccinations: [Vaccination]

    @Query private var profiles: [HealthProfile]

    private var profile: HealthProfile? { profiles.first }

    // Status is filtered in Swift rather than in the predicate: `#Predicate`
    // cannot compare a `Codable` enum property, so the query narrows on the
    // date and the rest is done here. On a personal dataset the cost is nil.
    private var currentMedications: [Medication] {
        openMedications
            .filter { $0.kind == .medication && $0.status.isActive }
            .sorted { $0.startDate > $1.startDate }
    }

    private var currentSupplements: [Medication] {
        openMedications
            .filter { $0.kind == .supplement && $0.status.isActive }
            .sorted { $0.startDate > $1.startDate }
    }

    private var upcomingAppointments: [Appointment] {
        appointments.filter { $0.date > Date() }
    }

    /// Past appointments with nothing recorded about what happened. Surfaced as
    /// a gentle nudge, never as an error.
    private var appointmentsAwaitingDebrief: [Appointment] {
        appointments
            .filter { $0.date <= Date() && !$0.hasOutcomeRecorded }
            .filter { $0.date > Date().adding(days: -30) }
            .sorted { $0.date > $1.date }
    }

    private var openQuestions: [DoctorQuestion] {
        questions.filter { $0.status == .open }
    }

    private var upcomingVaccineDoses: [Vaccination] {
        vaccinations
            .filter(\.isNextDoseDue)
            .sorted { ($0.nextDoseDate ?? .distantFuture) < ($1.nextDoseDate ?? .distantFuture) }
    }

    private var followUps: [Appointment] {
        appointments
            .filter { appointment in
                guard let followUp = appointment.followUpDate else { return false }
                return followUp >= Date().startOfDay
            }
            .sorted { ($0.followUpDate ?? .distantFuture) < ($1.followUpDate ?? .distantFuture) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.large) {
                    greeting

                    if let storeFailure {
                        StoreFailureBanner(error: storeFailure)
                    }

                    if let profile, !profile.criticalAllergies.isEmpty {
                        CriticalAllergyBanner(allergies: profile.criticalAllergies)
                    }

                    todaySection

                    if !upcomingAppointments.isEmpty || !followUps.isEmpty || !upcomingVaccineDoses.isEmpty {
                        upcomingSection
                    }

                    recentSection

                    if !labResults.isEmpty {
                        recentLabsSection
                    }

                    if !observations.isEmpty {
                        recentObservationsSection
                    }

                    if !openQuestions.isEmpty {
                        questionsSection
                    }

                    if !appointmentsAwaitingDebrief.isEmpty {
                        remindersSection
                    }

                    if isEverythingEmpty {
                        GettingStartedCard()
                    }
                }
                .padding(.horizontal, AppSpacing.regular)
                .padding(.bottom, AppSpacing.extraLarge)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    QuickAddButton()
                }
            }
        }
    }

    private var isEverythingEmpty: Bool {
        openMedications.isEmpty && appointments.isEmpty && labResults.isEmpty
            && observations.isEmpty && questions.isEmpty && vaccinations.isEmpty
    }

    // MARK: Greeting

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(greetingText)
                .font(.largeTitle.weight(.semibold))
            Text(Formatters.weekdayAndDate(Date()))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, AppSpacing.small)
        .accessibilityElement(children: .combine)
    }

    private var greetingText: String {
        let name = profile?.displayName.trimmed ?? ""
        let hour = Calendar.current.component(.hour, from: Date())
        let timeOfDay: String
        switch hour {
        case 0..<12: timeOfDay = "Good morning"
        case 12..<18: timeOfDay = "Good afternoon"
        default: timeOfDay = "Good evening"
        }
        return name.isEmpty ? timeOfDay : "\(timeOfDay), \(name)"
    }

    // MARK: Today

    private var todaySection: some View {
        SectionCard(title: "Today") {
            if currentMedications.isEmpty && currentSupplements.isEmpty {
                InlineEmptyState(
                    message: "You are not taking anything right now — or nothing has been recorded yet.",
                    actionTitle: "Add a Medication",
                    action: { router.present(.medication) }
                )
            } else {
                HStack(spacing: AppSpacing.large) {
                    if !currentMedications.isEmpty {
                        CountPill(
                            count: currentMedications.count,
                            label: Formatters.pluralize(currentMedications.count, "medication"),
                            systemImage: MedicationKind.medication.symbolName
                        )
                    }
                    if !currentSupplements.isEmpty {
                        CountPill(
                            count: currentSupplements.count,
                            label: Formatters.pluralize(currentSupplements.count, "supplement"),
                            systemImage: MedicationKind.supplement.symbolName,
                            tint: .green
                        )
                    }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, AppSpacing.small)

                ForEach(Array((currentMedications + currentSupplements).prefix(5))) { medication in
                    NavigationLink {
                        MedicationDetailView(medication: medication)
                    } label: {
                        RecordRow(
                            systemImage: medication.kind.symbolName,
                            tint: medication.kind == .supplement ? .green : .accentColor,
                            title: medication.displayName,
                            subtitle: medication.summaryLine,
                            badge: medication.status == .paused ? "Paused" : nil,
                            badgeTint: .orange
                        )
                    }
                    .buttonStyle(.plain)
                }

                if currentMedications.count + currentSupplements.count > 5 {
                    CardDivider()
                    NavigationLink("See all") {
                        MedicationListView()
                    }
                    .font(.subheadline.weight(.medium))
                }
            }
        }
    }

    // MARK: Upcoming

    private var upcomingSection: some View {
        SectionCard(title: "Upcoming") {
            ForEach(Array(upcomingAppointments.prefix(3))) { appointment in
                NavigationLink {
                    AppointmentDetailView(appointment: appointment)
                } label: {
                    RecordRow(
                        systemImage: "stethoscope",
                        tint: .blue,
                        title: appointment.displayTitle,
                        subtitle: appointment.subtitleLine.nilIfBlank ?? appointment.reason,
                        trailing: Formatters.relativeDay(appointment.date)
                    )
                }
                .buttonStyle(.plain)
            }

            ForEach(Array(followUps.prefix(2))) { appointment in
                if let followUp = appointment.followUpDate {
                    NavigationLink {
                        AppointmentDetailView(appointment: appointment)
                    } label: {
                        RecordRow(
                            systemImage: "arrow.uturn.forward",
                            tint: .teal,
                            title: "Follow-up due",
                            subtitle: appointment.displayTitle,
                            trailing: Formatters.relativeDay(followUp)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            ForEach(Array(upcomingVaccineDoses.prefix(2))) { vaccination in
                if let next = vaccination.nextDoseDate {
                    NavigationLink {
                        VaccinationDetailView(vaccination: vaccination)
                    } label: {
                        RecordRow(
                            systemImage: "syringe",
                            tint: .mint,
                            title: "Next dose due",
                            subtitle: vaccination.displayName,
                            trailing: Formatters.relativeDay(next)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Recent

    private var recentSection: some View {
        TimelineProvider { entries in
            let recent = entries.filter { $0.date <= Date() }.prefix(5)

            SectionCard(
                title: "Recent",
                accessory: AnyView(
                    Button("Timeline") { router.switchTo(.timeline) }
                        .font(.caption.weight(.medium))
                )
            ) {
                if recent.isEmpty {
                    InlineEmptyState(
                        message: "Nothing recorded yet. Your history starts with the first thing you add.",
                        actionTitle: "Add a Record",
                        action: { router.isQuickAddMenuPresented = true }
                    )
                } else {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { index, entry in
                        NavigationLink {
                            TimelineEntryDestination(entry: entry)
                        } label: {
                            CompactTimelineRow(entry: entry)
                        }
                        .buttonStyle(.plain)

                        if index < recent.count - 1 { CardDivider() }
                    }
                }
            }
        }
    }

    // MARK: Labs

    private var recentLabsSection: some View {
        SectionCard(
            title: "Recent lab results",
            accessory: AnyView(
                NavigationLink("All results") { LabResultsView() }
                    .font(.caption.weight(.medium))
            )
        ) {
            ForEach(Array(labResults.prefix(3).enumerated()), id: \.element.id) { index, result in
                NavigationLink {
                    LabResultDetailView(result: result)
                } label: {
                    RecordRow(
                        systemImage: "testtube.2",
                        tint: .purple,
                        title: result.displayName,
                        subtitle: Formatters.mediumDate(result.date),
                        trailing: result.valueDescription
                    )
                }
                .buttonStyle(.plain)

                if index < min(3, labResults.count) - 1 { CardDivider() }
            }
        }
    }

    // MARK: Observations

    private var recentObservationsSection: some View {
        SectionCard(
            title: "Recent symptoms and observations",
            accessory: AnyView(
                NavigationLink("All") { ObservationListView() }
                    .font(.caption.weight(.medium))
            )
        ) {
            ForEach(Array(observations.prefix(3).enumerated()), id: \.element.id) { index, observation in
                NavigationLink {
                    ObservationDetailView(observation: observation)
                } label: {
                    RecordRow(
                        systemImage: observation.kind.symbolName,
                        tint: .orange,
                        title: observation.displayTitle,
                        subtitle: observation.summaryLine.nilIfBlank ?? Formatters.relativeDay(observation.date),
                        trailing: Formatters.dayAndMonth(observation.date)
                    )
                }
                .buttonStyle(.plain)

                if index < min(3, observations.count) - 1 { CardDivider() }
            }
        }
    }

    // MARK: Questions

    private var questionsSection: some View {
        SectionCard(
            title: "Questions for your doctor",
            footnote: "Bring these to your next appointment.",
            accessory: AnyView(
                NavigationLink("All") { DoctorQuestionsView() }
                    .font(.caption.weight(.medium))
            )
        ) {
            ForEach(Array(openQuestions.prefix(3).enumerated()), id: \.element.id) { index, question in
                HStack(alignment: .top, spacing: AppSpacing.medium) {
                    Image(systemName: "circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 3)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(question.text)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                        if let doctor = question.doctor {
                            Text("For \(doctor.displayName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, AppSpacing.tiny)
                .accessibilityElement(children: .combine)

                if index < min(3, openQuestions.count) - 1 { CardDivider() }
            }

            if openQuestions.count > 3 {
                CardDivider()
                Text("\(openQuestions.count - 3) more")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Reminders

    private var remindersSection: some View {
        SectionCard(title: "Reminders") {
            ForEach(Array(appointmentsAwaitingDebrief.prefix(2).enumerated()), id: \.element.id) { index, appointment in
                NavigationLink {
                    AppointmentDetailView(appointment: appointment)
                } label: {
                    RecordRow(
                        systemImage: "square.and.pencil",
                        tint: .indigo,
                        title: "Add notes from your visit",
                        subtitle: "\(appointment.displayTitle) · \(Formatters.relativeDay(appointment.date))"
                    )
                }
                .buttonStyle(.plain)

                if index < min(2, appointmentsAwaitingDebrief.count) - 1 { CardDivider() }
            }
        }
    }
}

// MARK: - Supporting views

/// A denser timeline row for the dashboard, where vertical space is scarce.
struct CompactTimelineRow: View {
    let entry: TimelineEntry

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            RecordIcon(systemName: entry.kind.symbolName, tint: entry.kind.tint, size: 30)

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.subtitle)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(entry.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: AppSpacing.small)

            Text(Formatters.dayAndMonth(entry.date))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, AppSpacing.tiny)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.title), \(entry.subtitle), \(Formatters.mediumDate(entry.date))")
    }
}

/// Permanent, prominent warning when the real store could not be opened.
struct StoreFailureBanner: View {
    let error: AppError

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            Label("Your records are not being saved", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.red)

            Text("Your health record could not be opened, so the app is running on temporary storage. Anything you add now will be lost when you close the app. Restart the app to try again.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let reason = error.failureReason {
                Text(reason)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.cardPadding)
        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                .strokeBorder(Color.red.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

/// Severe and life-threatening allergies, shown unprompted on the dashboard.
struct CriticalAllergyBanner: View {
    let allergies: [AllergyRecord]

    var body: some View {
        NavigationLink {
            HealthProfileView()
        } label: {
            VStack(alignment: .leading, spacing: AppSpacing.small) {
                Label("Allergies", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)

                ForEach(allergies) { allergy in
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.small) {
                        Text(allergy.displayName)
                            .font(.body.weight(.medium))
                        if let severity = allergy.severity {
                            StatusBadge(text: severity.displayName, tint: severity.tint)
                        }
                        Spacer(minLength: 0)
                    }
                    if !allergy.reaction.trimmed.isEmpty {
                        Text(allergy.reaction)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppSpacing.cardPadding)
            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(Color.red.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your health profile")
    }
}

/// First-run orientation. Shown only while the record is completely empty.
struct GettingStartedCard: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        SectionCard(title: "Getting started") {
            Text("Your health is a timeline, not a folder of documents.")
                .font(.headline)
                .padding(.bottom, AppSpacing.small)

            Text("Record things as they happen and they connect themselves — a medication links to the appointment where it was prescribed, a result to the visit that ordered it. Start anywhere.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, AppSpacing.medium)

            VStack(alignment: .leading, spacing: AppSpacing.small) {
                startingPoint("Add a medication you take", .medication, "pills.fill")
                startingPoint("Record your last appointment", .appointment, "stethoscope")
                startingPoint("Fill in your health profile", nil, "person.text.rectangle")
            }
        }
    }

    @ViewBuilder
    private func startingPoint(_ title: String, _ destination: QuickAddDestination?, _ symbol: String) -> some View {
        if let destination {
            Button {
                router.present(destination)
            } label: {
                Label(title, systemImage: symbol)
                    .font(.subheadline)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
        } else {
            NavigationLink {
                HealthProfileView()
            } label: {
                Label(title, systemImage: symbol)
                    .font(.subheadline)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
        }
    }
}
