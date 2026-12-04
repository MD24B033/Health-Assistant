import SwiftData
import SwiftUI

/// The daily routine: today's schedule as a checklist, habits, food spend,
/// study hours against the 10-day target, and reminders.
struct RoutineView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \RoutineDayLog.day) private var logs: [RoutineDayLog]

    @AppStorage("routine.remindersEnabled") private var remindersEnabled = false
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: Date())
    @State private var spentText: String = ""
    @State private var reminderMessage: String?

    private var calendar: Calendar { .current }

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                List {
                    summarySection(now: context.date)
                    scheduleSection(now: context.date)
                    habitsSection
                    spendSection
                    remindersSection
                    Section {
                        NavigationLink {
                            RoutineGuideView()
                        } label: {
                            Label("Gym, sprints, skin and root causes", systemImage: "text.book.closed")
                        }
                    }
                }
            }
            .navigationTitle("Routine")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        moveDay(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel("Previous day")

                    Button {
                        moveDay(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .accessibilityLabel("Next day")
                }
            }
            .onAppear { loadSpent() }
            .onChange(of: selectedDay) { _, _ in loadSpent() }
        }
    }

    // MARK: - Sections

    private func summarySection(now: Date) -> some View {
        let isToday = calendar.isDate(selectedDay, inSameDayAs: now)
        let dayMinutes = log(for: selectedDay)?.studyMinutes ?? 0
        let planHours = Double(planStudyMinutes) / 60

        return Section {
            VStack(alignment: .leading, spacing: AppSpacing.small) {
                Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.title3.weight(.semibold))

                if isToday {
                    let pair = RoutineCatalog.nowAndNext(at: now)
                    if let current = pair.now {
                        Text("Now: \(current.title)")
                            .font(.headline)
                            .foregroundStyle(.tint)
                    }
                    if let next = pair.next {
                        Text("Next at \(next.timeText): \(next.title)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                ProgressView(value: Double(dayMinutes), total: Double(RoutineCatalog.fullDayStudyMinutes)) {
                    Text("Study today: \(hoursText(dayMinutes)) of \(hoursText(RoutineCatalog.fullDayStudyMinutes)) h")
                        .font(.subheadline)
                }

                ProgressView(value: min(planHours, RoutineCatalog.studyTargetHours), total: RoutineCatalog.studyTargetHours) {
                    Text("10-day plan: \(String(format: "%.1f", planHours)) of \(Int(RoutineCatalog.studyTargetHours)) h")
                        .font(.subheadline)
                }
            }
            .padding(.vertical, AppSpacing.tiny)
        }
    }

    private func scheduleSection(now: Date) -> some View {
        let items = RoutineCatalog.items(for: selectedDay)
        let isToday = calendar.isDate(selectedDay, inSameDayAs: now)
        let currentID = isToday ? RoutineCatalog.nowAndNext(at: now).now?.id : nil

        return Section("Schedule") {
            ForEach(items) { item in
                Button {
                    toggle(item.id)
                } label: {
                    RoutineItemRow(
                        item: item,
                        isDone: log(for: selectedDay)?.isDone(item.id) ?? false,
                        isCurrent: item.id == currentID
                    )
                }
                .buttonStyle(.plain)
                .listRowBackground(item.id == currentID ? Color.accentColor.opacity(0.12) : nil)
            }
        }
    }

    private var habitsSection: some View {
        Section("Daily habits") {
            ForEach(RoutineCatalog.habits) { habit in
                let done = log(for: selectedDay)?.isDone(habit.id) ?? false
                Button {
                    toggle(habit.id)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.medium) {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(done ? Color.green : Color.secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(habit.title)
                            Text(habit.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(done ? .isSelected : [])
            }
        }
    }

    private var spendSection: some View {
        Section {
            HStack {
                Text("Spent on food, ₹")
                Spacer()
                TextField("0", text: $spentText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 100)
                    .onChange(of: spentText) { _, newValue in saveSpent(newValue) }
            }
        } footer: {
            Text("Budget ₹300 a day.")
        }
    }

    private var remindersSection: some View {
        Section {
            Toggle("Routine reminders", isOn: Binding(
                get: { remindersEnabled },
                set: { newValue in Task { await setReminders(newValue) } }
            ))
        } footer: {
            Text(reminderMessage ?? "\(RoutineNotificationService.requestCount) reminders a week: wake-up, the main study blocks, gym, night skincare and lights out. Notifications follow the silent switch, so also set 05:30 in the Clock app.")
        }
    }

    // MARK: - Data

    private func log(for day: Date) -> RoutineDayLog? {
        logs.first { calendar.isDate($0.day, inSameDayAs: day) }
    }

    private func logCreatingIfNeeded(for day: Date) -> RoutineDayLog {
        if let existing = log(for: day) {
            return existing
        }
        let created = RoutineDayLog(day: day)
        modelContext.insert(created)
        return created
    }

    private var planStudyMinutes: Int {
        guard let range = RoutineCatalog.planDates() else { return 0 }
        return logs
            .filter { range.contains(calendar.startOfDay(for: $0.day)) }
            .reduce(0) { $0 + $1.studyMinutes }
    }

    private func toggle(_ id: String) {
        let entry = logCreatingIfNeeded(for: selectedDay)
        entry.toggle(id)
        errors.perform { try PersistenceController.save(modelContext) }
    }

    private func loadSpent() {
        if let value = log(for: selectedDay)?.spentRupees {
            spentText = String(value)
        } else {
            spentText = ""
        }
    }

    private func saveSpent(_ text: String) {
        let digits = text.filter(\.isNumber)
        let value = Int(digits)
        let existing = log(for: selectedDay)
        if existing == nil && value == nil { return }
        if existing?.spentRupees == value { return }
        let entry = existing ?? logCreatingIfNeeded(for: selectedDay)
        entry.spentRupees = value
        entry.updatedAt = Date()
        errors.perform { try PersistenceController.save(modelContext) }
    }

    private func moveDay(by days: Int) {
        if let moved = calendar.date(byAdding: .day, value: days, to: selectedDay) {
            selectedDay = calendar.startOfDay(for: moved)
        }
    }

    private func setReminders(_ enabled: Bool) async {
        if enabled {
            let granted = await RoutineNotificationService.requestAuthorization()
            guard granted else {
                remindersEnabled = false
                reminderMessage = "Notifications are off for this app. Turn them on in Settings ▸ Notifications ▸ Timeline, then try again."
                return
            }
            do {
                try await RoutineNotificationService.scheduleAll()
                remindersEnabled = true
                reminderMessage = nil
            } catch {
                remindersEnabled = false
                reminderMessage = "Reminders could not be scheduled: \(error.localizedDescription)"
            }
        } else {
            await RoutineNotificationService.removeAll()
            remindersEnabled = false
            reminderMessage = nil
        }
    }

    private func hoursText(_ minutes: Int) -> String {
        let hours = Double(minutes) / 60
        return hours == hours.rounded() ? String(Int(hours)) : String(format: "%.1f", hours)
    }
}

private struct RoutineItemRow: View {
    let item: RoutineItem
    let isDone: Bool
    let isCurrent: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.medium) {
            Text(item.timeText)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: AppSpacing.small) {
                    Image(systemName: item.kind.symbolName)
                        .foregroundStyle(item.isStudy ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                    Text(item.title)
                        .fontWeight(isCurrent ? .semibold : .regular)
                    if item.isStudy {
                        Text("\(item.durationMinutes) min")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.tint)
                    }
                }
                Text(item.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: AppSpacing.small)

            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(isDone ? Color.green : Color.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isDone ? .isSelected : [])
    }
}

/// Reference guidance: gym sessions, sprints, height, fat loss, tretinoin and
/// the root-cause checklist.
struct RoutineGuideView: View {
    var body: some View {
        List {
            ForEach(RoutineCatalog.guide) { section in
                Section(section.title) {
                    ForEach(section.points, id: \.self) { point in
                        Text(point)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Section {
                Text("General guidance, not a diagnosis. Take the test list and any skin questions to a doctor or dermatologist.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Guide")
    }
}
