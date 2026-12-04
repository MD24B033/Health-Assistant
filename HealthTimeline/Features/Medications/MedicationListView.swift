import SwiftData
import SwiftUI

/// Current and past medications and supplements.
///
/// The Current / Past split is the whole point of the screen: nothing is ever
/// deleted when it is stopped, so "what have I taken?" is answerable years
/// later. Past entries are grouped by the year they ended, which is how people
/// actually recall them.
struct MedicationListView: View {
    /// When set, the list shows only medications or only supplements.
    var restrictedTo: MedicationKind?

    @Query(sort: \Medication.startDate, order: .reverse)
    private var allItems: [Medication]

    @Environment(AppRouter.self) private var router
    @State private var searchText = ""
    @State private var showsPast = true

    private var items: [Medication] {
        var result = allItems
        if let restrictedTo {
            result = result.filter { $0.kind == restrictedTo }
        }
        let query = searchText.trimmed
        if !query.isEmpty {
            result = result.filter { $0.searchableText.matchesAllTokens(of: query) }
        }
        return result
    }

    private var current: [Medication] {
        items.filter(\.isActive)
    }

    private var past: [Medication] {
        items.filter { !$0.isActive }
            .sorted { ($0.endDate ?? $0.startDate) > ($1.endDate ?? $1.startDate) }
    }

    /// Past items grouped by the year they ended, newest year first.
    private var pastByYear: [(year: Int, items: [Medication])] {
        let grouped = Dictionary(grouping: past) { ($0.endDate ?? $0.startDate).yearComponent }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    private var title: String {
        restrictedTo?.pluralName ?? "Medications"
    }

    var body: some View {
        Group {
            if allItems.isEmpty || (restrictedTo != nil && items.isEmpty && searchText.isEmpty) {
                emptyState
            } else if items.isEmpty {
                NoSearchResultsView(query: searchText)
            } else {
                list
            }
        }
        .navigationTitle(title)
        .searchable(text: $searchText, prompt: "Search \(title.lowercased())")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.present(restrictedTo == .supplement ? .supplement : .medication)
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .accessibilityLabel("Add \(restrictedTo?.displayName.lowercased() ?? "medication")")
            }
        }
    }

    private var emptyState: some View {
        let copy = restrictedTo == .supplement ? EmptyStateCopy.supplements : EmptyStateCopy.medications
        return EmptyStateView(
            title: copy.title,
            message: copy.message,
            systemImage: copy.systemImage,
            actionTitle: restrictedTo == .supplement ? "Add Supplement" : "Add Medication",
            action: { router.present(restrictedTo == .supplement ? .supplement : .medication) }
        )
    }

    private var list: some View {
        List {
            Section {
                if current.isEmpty {
                    Text("Nothing current.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(current) { item in
                        NavigationLink {
                            MedicationDetailView(medication: item)
                        } label: {
                            MedicationRow(medication: item)
                        }
                    }
                }
            } header: {
                Text("Current")
            } footer: {
                if !current.isEmpty {
                    Text(Formatters.count(current.count, "item") + " you are taking now.")
                }
            }

            if !past.isEmpty {
                ForEach(pastByYear, id: \.year) { group in
                    Section {
                        ForEach(group.items) { item in
                            NavigationLink {
                                MedicationDetailView(medication: item)
                            } label: {
                                MedicationRow(medication: item)
                            }
                        }
                    } header: {
                        // Only the first past group carries the "Past" label;
                        // the rest are plain years under it.
                        Text(group.year == pastByYear.first?.year
                             ? "Past · \(group.year)"
                             : String(group.year))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

/// A medication row: name, dose and frequency, and the dates it covers.
struct MedicationRow: View {
    let medication: Medication
    var showsKindIcon: Bool = true

    private var dateRange: String {
        if let endDate = medication.endDate {
            return "\(Formatters.mediumDate(medication.startDate)) – \(Formatters.mediumDate(endDate))"
        }
        return "Since \(Formatters.mediumDate(medication.startDate))"
    }

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            if showsKindIcon {
                RecordIcon(
                    systemName: medication.kind.symbolName,
                    tint: medication.kind == .supplement ? .green : .accentColor
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.small) {
                    Text(medication.displayName)
                        .font(.body.weight(.medium))
                    if medication.status != .current {
                        StatusBadge(text: medication.status.displayName, tint: medication.status.tint)
                    }
                }

                if !medication.summaryLine.isEmpty {
                    Text(medication.summaryLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Text(dateRange)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        [
            medication.displayName,
            medication.kind.displayName,
            medication.summaryLine,
            medication.status.displayName,
            dateRange,
        ]
        .filter { !$0.isEmpty }
        .joined(separator: ", ")
    }
}
