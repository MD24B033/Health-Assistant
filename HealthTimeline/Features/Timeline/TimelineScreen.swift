import SwiftData
import SwiftUI

/// The universal health timeline — the app's centre of gravity.
struct TimelineScreen: View {
    @Environment(AppRouter.self) private var router

    @State private var filter = TimelineFilter()
    @State private var isFilterPresented = false

    var body: some View {
        NavigationStack {
            TimelineProvider { entries in
                let filtered = entries.filter(filter.accepts)
                let sections = TimelineBuilder.sections(from: filtered)

                Group {
                    if entries.isEmpty {
                        EmptyStateView(
                            title: EmptyStateCopy.timeline.title,
                            message: EmptyStateCopy.timeline.message,
                            systemImage: EmptyStateCopy.timeline.systemImage,
                            actionTitle: "Add a Record",
                            action: { router.isQuickAddMenuPresented = true }
                        )
                    } else if filtered.isEmpty {
                        noMatchesState
                    } else {
                        timelineList(sections: sections, totalCount: entries.count, shownCount: filtered.count)
                    }
                }
            }
            .navigationTitle("Timeline")
            .searchable(
                text: $filter.searchText,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: "Search your timeline"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isFilterPresented = true
                    } label: {
                        Label("Filter", systemImage: filter.activeCriteriaCount > 0
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel(
                        filter.activeCriteriaCount > 0
                            ? "Filter, \(filter.activeCriteriaCount) active"
                            : "Filter"
                    )
                }

                ToolbarItem(placement: .topBarTrailing) {
                    QuickAddButton()
                }
            }
            .sheet(isPresented: $isFilterPresented) {
                TimelineFilterSheet(filter: $filter)
            }
        }
    }

    private var noMatchesState: some View {
        VStack(spacing: AppSpacing.regular) {
            if filter.searchText.trimmed.isEmpty {
                ContentUnavailableView(
                    "Nothing matches these filters",
                    systemImage: "line.3.horizontal.decrease.circle",
                    description: Text("Your records are still here — the filters are just hiding them.")
                )
            } else {
                NoSearchResultsView(query: filter.searchText)
            }

            Button("Clear Filters") { filter.reset() }
                .buttonStyle(.bordered)
        }
    }

    private func timelineList(sections: [TimelineSection], totalCount: Int, shownCount: Int) -> some View {
        List {
            if filter.isActive {
                Section {
                    HStack {
                        Text("Showing \(shownCount) of \(totalCount)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Clear") { filter.reset() }
                            .font(.footnote.weight(.medium))
                    }
                }
            }

            ForEach(sections) { section in
                Section {
                    ForEach(section.entries) { entry in
                        NavigationLink {
                            TimelineEntryDestination(entry: entry)
                        } label: {
                            TimelineRow(entry: entry)
                        }
                    }
                } header: {
                    TimelineSectionHeader(section: section)
                }
            }
        }
        .listStyle(.plain)
    }
}

private struct TimelineSectionHeader: View {
    let section: TimelineSection

    var body: some View {
        HStack(spacing: AppSpacing.small) {
            if section.isUpcoming {
                Image(systemName: "calendar.badge.clock")
                    .font(.caption)
                    .accessibilityHidden(true)
            }
            Text(section.title)
                .font(.headline)
                .foregroundStyle(section.isUpcoming ? Color.accentColor : .primary)
            Spacer()
            Text("\(section.entries.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.vertical, AppSpacing.tiny)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(section.title), \(Formatters.count(section.entries.count, "record"))")
    }
}

/// Filter sheet: kinds grouped into four buckets, plus a date range.
///
/// Grouped rather than a flat list of fourteen toggles, with "Medications",
/// "Care", "Records" and "Personal" selectable as a whole — the common case is
/// "show me only appointments and results", not a hand-picked set.
struct TimelineFilterSheet: View {
    @Binding var filter: TimelineFilter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Date range") {
                    Picker("Range", selection: $filter.dateRange) {
                        ForEach(DateRangeFilter.allCases) { range in
                            Text(range.displayName).tag(range)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()

                    if filter.dateRange == .custom {
                        DatePicker("From", selection: $filter.customStart, displayedComponents: .date)
                        DatePicker("To", selection: $filter.customEnd, displayedComponents: .date)
                    }
                }

                Section {
                    if filter.kinds.isEmpty {
                        Text("All kinds of record are shown.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Show All Kinds") { filter.kinds = [] }
                    }
                } header: {
                    Text("Event types")
                }

                group("Medications and supplements", kinds: TimelineEventKind.medicationGroup)
                group("Care", kinds: TimelineEventKind.careGroup)
                group("Records", kinds: TimelineEventKind.recordGroup)
                group("Personal", kinds: TimelineEventKind.personalGroup)
            }
            .navigationTitle("Filter Timeline")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") { filter.reset() }
                        .disabled(!filter.isActive)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func group(_ title: String, kinds: [TimelineEventKind]) -> some View {
        Section {
            ForEach(kinds) { kind in
                Button {
                    filter.toggle(kind)
                } label: {
                    HStack {
                        Label(kind.displayName, systemImage: kind.symbolName)
                            .foregroundStyle(.primary)
                        Spacer()
                        if filter.kinds.contains(kind) {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                                .fontWeight(.semibold)
                        }
                    }
                }
                .accessibilityAddTraits(filter.kinds.contains(kind) ? [.isSelected] : [])
            }
        } header: {
            HStack {
                Text(title)
                Spacer()
                Button(allSelected(kinds) ? "None" : "All") {
                    if allSelected(kinds) {
                        kinds.forEach { filter.kinds.remove($0) }
                    } else {
                        kinds.forEach { filter.kinds.insert($0) }
                    }
                }
                .font(.caption.weight(.medium))
                .textCase(nil)
            }
        }
    }

    private func allSelected(_ kinds: [TimelineEventKind]) -> Bool {
        kinds.allSatisfy { filter.kinds.contains($0) }
    }
}
