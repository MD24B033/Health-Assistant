import SwiftData
import SwiftUI

// MARK: - List

/// Lab results, grouped into series by test.
///
/// The list is of *tests*, not of individual results, because the useful
/// question is "how has my HbA1c moved?" rather than "what did I record on
/// 28 September?". Each row shows the latest value and the change since the
/// one before it; tapping opens the series with its chart and every result.
struct LabResultsView: View {
    @Query(sort: \LabResult.date, order: .reverse)
    private var results: [LabResult]

    @Environment(AppRouter.self) private var router
    @State private var searchText = ""

    private var series: [LabSeries] {
        let query = searchText.trimmed
        let filtered = query.isEmpty
            ? results
            : results.filter { $0.searchableText.matchesAllTokens(of: query) }
        return LabSeriesBuilder.build(from: filtered)
    }

    var body: some View {
        Group {
            if results.isEmpty {
                EmptyStateView(
                    title: EmptyStateCopy.labResults.title,
                    message: EmptyStateCopy.labResults.message,
                    systemImage: EmptyStateCopy.labResults.systemImage,
                    actionTitle: "Add Lab Result",
                    action: { router.present(.labResult) }
                )
            } else if series.isEmpty {
                NoSearchResultsView(query: searchText)
            } else {
                List {
                    Section {
                        ForEach(series) { item in
                            NavigationLink {
                                LabSeriesDetailView(seriesKey: item.key)
                            } label: {
                                LabSeriesRow(series: item)
                            }
                        }
                    } footer: {
                        Text("Values and reference ranges are exactly as you recorded them. This app does not interpret results.")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Lab Results")
        .searchable(text: $searchText, prompt: "Search tests")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.present(.labResult) } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
    }
}

struct LabSeriesRow: View {
    let series: LabSeries

    var body: some View {
        HStack(alignment: .center, spacing: AppSpacing.medium) {
            RecordIcon(systemName: "testtube.2", tint: .purple)

            VStack(alignment: .leading, spacing: 3) {
                Text(series.displayName)
                    .font(.body.weight(.medium))

                HStack(spacing: AppSpacing.small) {
                    if let latest = series.latest {
                        Text(Formatters.mediumDate(latest.date))
                    }
                    if series.results.count > 1 {
                        Text("·")
                        Text(Formatters.count(series.results.count, "result"))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: AppSpacing.small)

            VStack(alignment: .trailing, spacing: 3) {
                if let latest = series.latest {
                    Text(latest.valueDescription)
                        .font(.body.weight(.semibold))
                        .monospacedDigit()

                    if latest.comparison != .notComparable {
                        StatusBadge(
                            text: latest.comparison.shortLabel,
                            tint: latest.comparison == .withinRange ? .green : .orange
                        )
                    }
                }

                if let change = series.latestChange, change != 0 {
                    ChangeIndicator(change: change, fractionDigits: 2)
                }
            }

            if series.isChartable {
                Sparkline(values: series.numericResults.compactMap(\.value), tint: .purple)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        var parts = [series.displayName]
        if let latest = series.latest {
            parts.append("latest \(latest.valueDescription)")
            parts.append(Formatters.mediumDate(latest.date))
            if latest.comparison != .notComparable {
                parts.append(latest.comparison.displayName)
            }
        }
        parts.append(Formatters.count(series.results.count, "result"))
        return parts.joined(separator: ", ")
    }
}

// MARK: - Series detail

/// One test over time: chart, then every recorded result.
///
/// Re-reads from the store by `canonicalKey` rather than taking a `LabSeries`
/// value, so adding or editing a result updates this screen live.
struct LabSeriesDetailView: View {
    let seriesKey: String

    @Query(sort: \LabResult.date, order: .reverse)
    private var allResults: [LabResult]

    @State private var dateRange: DateRangeFilter = .all

    private var series: LabSeries? {
        LabSeriesBuilder.build(from: allResults).first { $0.key == seriesKey }
    }

    private var visibleSeries: LabSeries? {
        guard let series else { return nil }
        guard dateRange != .all else { return series }
        let filtered = series.results.filter {
            dateRange.contains($0.date, customStart: Date(), customEnd: Date())
        }
        return LabSeries(
            key: series.key,
            displayName: series.displayName,
            unit: series.unit,
            results: filtered
        )
    }

    var body: some View {
        ScrollView {
            if let series, let visible = visibleSeries {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    if series.results.count > 2 {
                        Picker("Range", selection: $dateRange) {
                            Text("All").tag(DateRangeFilter.all)
                            Text("1y").tag(DateRangeFilter.lastYear)
                            Text("6m").tag(DateRangeFilter.last6Months)
                            Text("3m").tag(DateRangeFilter.last3Months)
                        }
                        .pickerStyle(.segmented)
                    }

                    if visible.isChartable {
                        SectionCard(title: "Trend") {
                            LabTrendChart(series: visible)
                        }
                    }

                    if let latest = series.latest {
                        SectionCard(title: "Latest") {
                            LabeledValueRow(label: "Recorded value", value: latest.valueDescription)

                            if let reference = latest.referenceDescription {
                                CardDivider()
                                LabeledValueRow(label: "Reference range", value: reference)
                                CardDivider()
                                LabeledValueRow(label: "Comparison", value: latest.comparison.displayName)
                            }

                            CardDivider()
                            LabeledValueRow(label: "Date", value: Formatters.mediumDate(latest.date))
                        }
                    }

                    SectionCard(
                        title: "All results",
                        footnote: "Newest first. Tap a result for its report and notes."
                    ) {
                        ForEach(Array(visible.results.enumerated()), id: \.element.id) { index, result in
                            NavigationLink {
                                LabResultDetailView(result: result)
                            } label: {
                                LabResultHistoryRow(result: result)
                            }
                            .buttonStyle(.plain)

                            if index < visible.results.count - 1 { CardDivider() }
                        }
                    }
                }
                .padding(.horizontal, AppSpacing.regular)
                .padding(.bottom, AppSpacing.extraLarge)
            } else {
                ContentUnavailableView(
                    "Results no longer available",
                    systemImage: "testtube.2",
                    description: Text("Every result for this test has been removed.")
                )
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(series?.displayName ?? "Lab Result")
    }
}

struct LabResultHistoryRow: View {
    let result: LabResult

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Formatters.mediumDate(result.date))
                    .font(.body)
                if !result.laboratory.trimmed.isEmpty {
                    Text(result.laboratory)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Text(result.valueDescription)
                .font(.body.weight(.medium))
                .monospacedDigit()

            if !result.documents.isEmpty {
                Image(systemName: "paperclip")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Has a report attached")
            }
        }
        .padding(.vertical, AppSpacing.tiny)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Single result

struct LabResultDetailView: View {
    @Bindable var result: LabResult

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors
    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                /// The three are deliberately separated and labelled: a measured
                /// value, the lab's range, and the user's own note are different
                /// kinds of claim and must never read as one.
                SectionCard(title: "Recorded value") {
                    LabeledValueRow(label: result.displayName, value: result.valueDescription)
                    CardDivider()
                    LabeledValueRow(label: "Date", value: Formatters.mediumDate(result.date))

                    if !result.laboratory.trimmed.isEmpty {
                        CardDivider()
                        LabeledValueRow(label: "Laboratory", value: result.laboratory)
                    }
                }

                if let reference = result.referenceDescription {
                    SectionCard(
                        title: "Reference range",
                        footnote: "As printed on your report. Comparison is arithmetic against this range only — it is not a medical interpretation."
                    ) {
                        LabeledValueRow(label: "Range", value: reference)
                        CardDivider()
                        LabeledValueRow(label: "This result", value: result.comparison.displayName)
                    }
                }

                if !result.notes.trimmed.isEmpty {
                    SectionCard(title: "Your notes") {
                        Text(result.notes)
                            .font(.body)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let appointment = result.appointment {
                    SectionCard(title: "Connected records") {
                        NavigationLink {
                            AppointmentDetailView(appointment: appointment)
                        } label: {
                            RecordRow(
                                systemImage: "stethoscope",
                                tint: .blue,
                                title: appointment.displayTitle,
                                subtitle: Formatters.mediumDate(appointment.date)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                AttachmentSection(
                    documents: result.documents.sorted { $0.documentDate > $1.documentDate },
                    onAdd: { document in
                        document.labResult = result
                        if document.category == .other { document.category = .labReport }
                        modelContext.insert(document)
                        errors.perform { try PersistenceController.save(modelContext) }
                    },
                    onRemove: { document in
                        document.labResult = nil
                        errors.perform { try PersistenceController.save(modelContext) }
                    }
                )

                NavigationLink {
                    LabSeriesDetailView(seriesKey: result.canonicalKey)
                } label: {
                    Label("See all \(result.displayName) results", systemImage: "chart.xyaxis.line")
                        .font(.subheadline.weight(.medium))
                }

                TimelineContextSection(
                    date: result.date,
                    excludingID: "lab-\(result.id.uuidString)"
                )
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(result.displayName)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            LabResultEditor(result: result)
        }
    }
}

// MARK: - Editor

struct LabResultEditor: View {
    /// `nil` creates a new result.
    private let existing: LabResult?

    init(result: LabResult?) {
        self.existing = result
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(ErrorPresenter.self) private var errors

    @Query(sort: \LabResult.date, order: .reverse) private var existingResults: [LabResult]
    @Query(sort: \Appointment.date, order: .reverse) private var appointments: [Appointment]

    @State private var testName = ""
    @State private var isNumeric = true
    @State private var value: Double?
    @State private var valueText = ""
    @State private var unit = ""
    @State private var referenceLow: Double?
    @State private var referenceHigh: Double?
    @State private var referenceText = ""
    @State private var date = Date()
    @State private var laboratory = ""
    @State private var notes = ""
    @State private var appointment: Appointment?
    @State private var hasLoaded = false

    private var isNew: Bool { existing == nil }

    /// Distinct test names already in use, offered as suggestions so a series
    /// is not split by a spelling difference.
    private var knownTestNames: [String] {
        var seen = Set<String>()
        return existingResults
            .map(\.testName)
            .filter { !$0.trimmed.isEmpty && seen.insert($0.lowercased()).inserted }
            .prefix(20)
            .map { $0 }
    }

    var body: some View {
        EditorScaffold(
            title: isNew ? "New Lab Result" : "Edit Lab Result",
            validate: validate,
            save: save,
            onDelete: existing == nil ? nil : delete,
            deleteTitle: "Delete This Result",
            deleteConfirmation: "The other results for this test are kept."
        ) {
            Section {
                TextField("Test name", text: $testName, prompt: Text("HbA1c"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                if isNew, !knownTestNames.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: AppSpacing.small) {
                            ForEach(knownTestNames, id: \.self) { name in
                                Button(name) { testName = name }
                                    .font(.footnote)
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                }

                DatePicker("Date", selection: $date, displayedComponents: .date)
            } header: {
                Text("Test")
            } footer: {
                if isNew, !knownTestNames.isEmpty {
                    Text("Tap a previous test name to add to that series.")
                }
            }

            Section {
                Picker("Result type", selection: $isNumeric) {
                    Text("Number").tag(true)
                    Text("Text").tag(false)
                }
                .pickerStyle(.segmented)

                if isNumeric {
                    DecimalField(title: "Value", value: $value, unit: unit.nilIfBlank, prompt: "5.8")
                    TextField("Unit", text: $unit, prompt: Text("%, mg/dL, mmol/L"))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    TextField("Result", text: $valueText, prompt: Text("Negative"))
                }
            } header: {
                Text("Result")
            }

            if isNumeric {
                Section {
                    DecimalField(title: "Low", value: $referenceLow, prompt: "Optional")
                    DecimalField(title: "High", value: $referenceHigh, prompt: "Optional")
                    TextField("Or as printed", text: $referenceText, prompt: Text("< 5.7"))
                } header: {
                    Text("Reference range")
                } footer: {
                    Text("Optional. Recording the range lets the app show where a value sits relative to it — and nothing more.")
                }
            }

            Section("Where") {
                TextField("Laboratory", text: $laboratory, prompt: Text("Optional"))

                if !pastAppointments.isEmpty {
                    Picker("From appointment", selection: Binding(
                        get: { appointment?.id },
                        set: { id in appointment = pastAppointments.first { $0.id == id } }
                    )) {
                        Text("None").tag(UUID?.none)
                        ForEach(pastAppointments) { item in
                            Text("\(item.displayTitle) · \(Formatters.mediumDate(item.date))")
                                .tag(UUID?.some(item.id))
                        }
                    }
                }
            }

            Section {
                TextField("Your notes", text: $notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...6)
            } header: {
                Text("Notes")
            } footer: {
                Text("Kept separate from the measured value and the reference range.")
            }
        }
        .onAppear(perform: loadOnce)
    }

    private var pastAppointments: [Appointment] {
        appointments.filter { $0.date <= Date() }.prefix(15).map { $0 }
    }

    private func loadOnce() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let existing else { return }

        testName = existing.testName
        isNumeric = existing.value != nil || existing.valueText.trimmed.isEmpty
        value = existing.value
        valueText = existing.valueText
        unit = existing.unit
        referenceLow = existing.referenceLow
        referenceHigh = existing.referenceHigh
        referenceText = existing.referenceText
        date = existing.date
        laboratory = existing.laboratory
        notes = existing.notes
        appointment = existing.appointment
    }

    private func validate() -> [ValidationIssue] {
        let probe = LabResult(
            testName: testName,
            value: isNumeric ? value : nil,
            valueText: isNumeric ? "" : valueText,
            referenceLow: referenceLow,
            referenceHigh: referenceHigh,
            date: date
        )
        return probe.validationIssues()
    }

    private func save() throws {
        let target: LabResult
        if let existing {
            target = existing
        } else {
            target = LabResult()
            modelContext.insert(target)
        }

        // Through `setTestName` so `canonicalKey` — which drives series
        // grouping — cannot fall out of sync with the display name.
        target.setTestName(testName.trimmed)
        target.value = isNumeric ? value : nil
        target.valueText = isNumeric ? "" : valueText.trimmed
        target.unit = isNumeric ? unit.trimmed : ""
        target.referenceLow = isNumeric ? referenceLow : nil
        target.referenceHigh = isNumeric ? referenceHigh : nil
        target.referenceText = isNumeric ? referenceText.trimmed : ""
        target.date = date
        target.laboratory = laboratory.trimmed
        target.notes = notes.trimmed
        target.appointment = appointment

        try PersistenceController.save(modelContext)
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        errors.perform { try PersistenceController.save(modelContext) }
    }
}
