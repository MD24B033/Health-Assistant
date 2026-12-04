import SwiftData
import SwiftUI

// MARK: - List

/// Health metrics, one row per series.
struct MetricsView: View {
    @Query(sort: \MetricEntry.date, order: .reverse)
    private var entries: [MetricEntry]

    @Environment(AppRouter.self) private var router

    private var series: [MetricSeries] {
        MetricSeriesBuilder.build(from: entries)
    }

    var body: some View {
        Group {
            if entries.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.metrics.title,
                    message: EmptyStateCopy.metrics.message,
                    systemImage: EmptyStateCopy.metrics.systemImage,
                    actionTitle: "Add Measurement",
                    action: { router.present(.measurement) }
                )
            } else {
                List {
                    Section {
                        ForEach(series) { item in
                            NavigationLink {
                                MetricSeriesDetailView(seriesKey: item.key)
                            } label: {
                                MetricSeriesRow(series: item)
                            }
                        }
                    } footer: {
                        Text("Changes are shown as plain differences between readings — no judgement about whether a change is good or bad.")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Measurements")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.present(.measurement) } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
    }
}

struct MetricSeriesRow: View {
    let series: MetricSeries

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            RecordIcon(systemName: series.kind.symbolName, tint: .indigo)

            VStack(alignment: .leading, spacing: 3) {
                Text(series.displayName)
                    .font(.body.weight(.medium))

                if let latest = series.latest {
                    Text("\(Formatters.relativeDay(latest.date)) · \(Formatters.count(series.entries.count, "reading"))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: AppSpacing.small)

            VStack(alignment: .trailing, spacing: 2) {
                if let latest = series.latest {
                    Text(latest.valueDescription)
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                }
                if let change = series.latestChange, change != 0 {
                    ChangeIndicator(
                        change: change,
                        fractionDigits: series.kind.fractionDigits,
                        unit: series.unit
                    )
                }
            }

            if series.isChartable {
                Sparkline(values: series.chronological.map(\.value), tint: .indigo)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [
                series.displayName,
                series.latest.map { "latest \($0.valueDescription), \(Formatters.mediumDate($0.date))" } ?? "",
                Formatters.count(series.entries.count, "reading"),
            ]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        )
    }
}

// MARK: - Series detail

struct MetricSeriesDetailView: View {
    let seriesKey: String

    @Query(sort: \MetricEntry.date, order: .reverse)
    private var allEntries: [MetricEntry]

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @State private var dateRange: DateRangeFilter = .all
    @State private var editingEntry: MetricEntry?

    private var series: MetricSeries? {
        MetricSeriesBuilder.build(from: allEntries).first { $0.key == seriesKey }
    }

    private var visibleEntries: [MetricEntry] {
        guard let series else { return [] }
        guard dateRange != .all else { return series.entries }
        return series.entries.filter {
            dateRange.contains($0.date, customStart: Date(), customEnd: Date())
        }
    }

    var body: some View {
        ScrollView {
            if let series {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    if series.entries.count > 2 {
                        Picker("Range", selection: $dateRange) {
                            Text("All").tag(DateRangeFilter.all)
                            Text("1y").tag(DateRangeFilter.lastYear)
                            Text("6m").tag(DateRangeFilter.last6Months)
                            Text("3m").tag(DateRangeFilter.last3Months)
                            Text("1m").tag(DateRangeFilter.lastMonth)
                        }
                        .pickerStyle(.segmented)
                    }

                    if visibleEntries.count >= 2 {
                        SectionCard(title: "Trend") {
                            MetricTrendChart(
                                series: MetricSeries(
                                    key: series.key,
                                    kind: series.kind,
                                    displayName: series.displayName,
                                    unit: series.unit,
                                    entries: visibleEntries
                                )
                            )
                        }
                    }

                    if !visibleEntries.isEmpty {
                        SectionCard(title: "Summary") {
                            if let latest = visibleEntries.first {
                                LabeledValueRow(label: "Latest", value: latest.valueDescription)
                                CardDivider()
                                LabeledValueRow(label: "Recorded", value: Formatters.dateAndTime(latest.date))
                            }

                            let values = visibleEntries.map(\.value)
                            if values.count > 1 {
                                CardDivider()
                                LabeledValueRow(
                                    label: "Range in this period",
                                    value: "\(Formatters.decimal(values.min() ?? 0, fractionDigits: series.kind.fractionDigits)) – \(Formatters.decimal(values.max() ?? 0, fractionDigits: series.kind.fractionDigits)) \(series.unit)"
                                )
                                CardDivider()
                                LabeledValueRow(
                                    label: "Average",
                                    value: "\(Formatters.decimal(values.reduce(0, +) / Double(values.count), fractionDigits: series.kind.fractionDigits)) \(series.unit)"
                                )
                            }
                        }
                    }

                    SectionCard(title: "All readings") {
                        if visibleEntries.isEmpty {
                            InlineEmptyState(message: "No readings in this period.")
                        } else {
                            ForEach(Array(visibleEntries.enumerated()), id: \.element.id) { index, entry in
                                Button {
                                    editingEntry = entry
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(Formatters.dateAndTime(entry.date))
                                                .font(.body)
                                                .foregroundStyle(.primary)
                                            if !entry.notes.trimmed.isEmpty {
                                                Text(entry.notes)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(2)
                                            }
                                        }
                                        Spacer()
                                        Text(entry.valueDescription)
                                            .font(.body.weight(.medium))
                                            .monospacedDigit()
                                    }
                                    .padding(.vertical, AppSpacing.tiny)
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Opens this reading for editing")

                                if index < visibleEntries.count - 1 { CardDivider() }
                            }
                        }
                    }
                }
                .padding(.horizontal, AppSpacing.regular)
                .padding(.bottom, AppSpacing.extraLarge)
            } else {
                ContentUnavailableView(
                    "No readings",
                    systemImage: "chart.xyaxis.line",
                    description: Text("Every reading for this metric has been removed.")
                )
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(series?.displayName ?? "Metric")
        .sheet(item: $editingEntry) { entry in
            MeasurementEditor(entry: entry)
        }
    }
}

/// A single day's readings, opened from a collapsed timeline row.
struct MeasurementDayView: View {
    let day: Date
    let entries: [MetricEntry]

    @State private var editingEntry: MetricEntry?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                SectionCard(title: "Readings") {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        Button {
                            editingEntry = entry
                        } label: {
                            RecordRow(
                                systemImage: entry.kind.symbolName,
                                tint: .indigo,
                                title: entry.displayName,
                                subtitle: Formatters.timeOnly(entry.date),
                                trailing: entry.valueDescription
                            )
                        }
                        .buttonStyle(.plain)

                        if index < entries.count - 1 { CardDivider() }
                    }
                }

                ForEach(Array(Set(entries.map(\.seriesKey))).sorted(), id: \.self) { key in
                    NavigationLink {
                        MetricSeriesDetailView(seriesKey: key)
                    } label: {
                        Label(
                            "See all \(entries.first(where: { $0.seriesKey == key })?.displayName ?? "") readings",
                            systemImage: "chart.xyaxis.line"
                        )
                        .font(.subheadline.weight(.medium))
                    }
                }

                TimelineContextSection(
                    date: day,
                    excludingID: "measurements-\(Int(day.startOfDay.timeIntervalSince1970))",
                    windowDays: 7
                )
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Formatters.mediumDate(day))
        .sheet(item: $editingEntry) { entry in
            MeasurementEditor(entry: entry)
        }
    }
}

// MARK: - Editor

/// Record a measurement.
///
/// Optimised for the common case: the metric kind remembers itself between
/// entries via `@AppStorage`, the unit is prefilled from the kind, and the
/// value field takes focus on open — so a daily weight is open, type, Save.
struct MeasurementEditor: View {
    private let existing: MetricEntry?

    init(entry: MetricEntry?) {
        self.existing = entry
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query private var allEntries: [MetricEntry]

    /// Remembered across entries so repeat logging of the same metric is fast.
    @AppStorage("measurement.lastKind") private var lastKindRaw = MetricKind.weight.rawValue

    @State private var kind: MetricKind = .weight
    @State private var customName = ""
    @State private var value: Double?
    @State private var secondaryValue: Double?
    @State private var unit = ""
    @State private var date = Date()
    @State private var notes = ""
    @State private var hasLoaded = false

    @FocusState private var isValueFocused: Bool

    private var isNew: Bool { existing == nil }

    /// Custom metric names already used, so a series is not split by a typo.
    private var knownCustomNames: [String] {
        var seen = Set<String>()
        return allEntries
            .filter { $0.kind == .custom }
            .map(\.customName)
            .filter { !$0.trimmed.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    var body: some View {
        EditorScaffold(
            title: isNew ? "New Measurement" : "Edit Measurement",
            validate: validate,
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Reading"
        ) {
            Section("Metric") {
                Picker("Metric", selection: $kind) {
                    ForEach(Array(MetricKind.allCases)) { option in
                        Label(option.displayName, systemImage: option.symbolName).tag(option)
                    }
                }

                if kind == .custom {
                    TextField("Metric name", text: $customName, prompt: Text("Peak flow"))
                        .textInputAutocapitalization(.sentences)

                    if !knownCustomNames.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: AppSpacing.small) {
                                ForEach(knownCustomNames, id: \.self) { name in
                                    Button(name) { customName = name }
                                        .font(.footnote)
                                        .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
            }

            Section {
                DecimalField(title: kind.primaryLabel, value: $value, unit: unit.nilIfBlank)
                    .focused($isValueFocused)

                if kind.usesSecondaryValue {
                    DecimalField(
                        title: kind.secondaryLabel ?? "Second value",
                        value: $secondaryValue,
                        unit: unit.nilIfBlank
                    )
                }

                TextField("Unit", text: $unit, prompt: Text(kind.defaultUnit))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                DatePicker("When", selection: $date)
            } header: {
                Text("Reading")
            } footer: {
                Text("The unit is saved with the reading, so changing it later does not alter past entries.")
            }

            Section("Notes") {
                TextField("Notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...5)
            }
        }
        .onAppear(perform: loadOnce)
        .onChange(of: kind) { _, newKind in
            // Follow the kind's default unit only while the user has not set
            // their own, so a deliberate "lbs" is never overwritten.
            if isNew, unit.trimmed.isEmpty || MetricKind.allCases.contains(where: { $0.defaultUnit == unit }) {
                unit = newKind.defaultUnit
            }
            if isNew { lastKindRaw = newKind.rawValue }
        }
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true

        if let existing {
            kind = existing.kind
            customName = existing.customName
            value = existing.value
            secondaryValue = existing.secondaryValue
            unit = existing.unit
            date = existing.date
            notes = existing.notes
        } else {
            kind = MetricKind(rawValue: lastKindRaw) ?? .weight
            unit = kind.defaultUnit
            isValueFocused = true
        }
    }

    private func validate() -> [ValidationIssue] {
        var issues = MetricEntry(
            kind: kind,
            customName: customName,
            value: value ?? 0,
            secondaryValue: secondaryValue,
            unit: unit,
            date: date
        ).validationIssues()

        if value == nil {
            issues.insert(
                .init(field: kind.primaryLabel, message: "Enter a value."),
                at: 0
            )
        }
        return issues
    }

    private func save() throws {
        guard let value else {
            throw AppError.validationFailed([
                .init(field: kind.primaryLabel, message: "Enter a value."),
            ])
        }

        let target: MetricEntry
        if let existing {
            target = existing
        } else {
            target = MetricEntry()
            modelContext.insert(target)
        }

        target.kind = kind
        target.customName = kind == .custom ? customName.trimmed : ""
        target.value = value
        target.secondaryValue = kind.usesSecondaryValue ? secondaryValue : nil
        target.unit = unit.trimmed.isEmpty ? kind.defaultUnit : unit.trimmed
        target.date = date
        target.notes = notes.trimmed

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
