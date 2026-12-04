import Foundation
import SwiftData

/// One recorded measurement: a weight, a blood pressure, a night's sleep.
///
/// A single entity covers every metric. The kind is an enum with a `custom`
/// escape hatch, and the unit lives on the row rather than on the kind, so:
///
/// * adding a built-in metric later is additive — no migration, and rows
///   previously logged as `.custom` keep working;
/// * a user-defined metric needs no schema change at all;
/// * historical rows keep the unit they were recorded in even if the app's
///   default for that kind changes.
///
/// Blood pressure is the one built-in needing two numbers, handled by
/// `secondaryValue` rather than a parallel entity.
@Model
final class MetricEntry {
    var id: UUID = UUID()

    var kind: MetricKind = MetricKind.weight
    /// Used when `kind == .custom`; the series name for user-defined metrics.
    var customName: String = ""

    var value: Double = 0
    /// Diastolic for blood pressure; unused otherwise.
    var secondaryValue: Double?
    var unit: String = ""

    var date: Date = Date()
    var notes: String = ""

    var createdAt: Date = Date()

    init(
        kind: MetricKind = .weight,
        customName: String = "",
        value: Double = 0,
        secondaryValue: Double? = nil,
        unit: String? = nil,
        date: Date = Date(),
        notes: String = ""
    ) {
        self.id = UUID()
        self.kind = kind
        self.customName = customName
        self.value = value
        self.secondaryValue = secondaryValue
        self.unit = unit ?? kind.defaultUnit
        self.date = date
        self.notes = notes
        self.createdAt = Date()
    }
}

extension MetricEntry {
    /// Groups entries into series. Custom metrics are separated by name, so two
    /// different user-defined metrics never share a chart.
    var seriesKey: String {
        kind == .custom
            ? "custom:\(customName.lowercased().trimmed)"
            : kind.rawValue
    }

    var displayName: String {
        if kind == .custom {
            return customName.trimmed.isEmpty ? "Custom metric" : customName
        }
        return kind.displayName
    }

    /// "72.4 kg", "118/76 mmHg"
    var valueDescription: String {
        let primary = Formatters.decimal(value, fractionDigits: kind.fractionDigits)
        if kind.usesSecondaryValue, let secondaryValue {
            let secondary = Formatters.decimal(secondaryValue, fractionDigits: kind.fractionDigits)
            return unit.isEmpty ? "\(primary)/\(secondary)" : "\(primary)/\(secondary) \(unit)"
        }
        return unit.isEmpty ? primary : "\(primary) \(unit)"
    }

    var searchableText: String {
        [displayName, unit, notes, valueDescription].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if kind == .custom, customName.trimmed.isEmpty {
            issues.append(.init(field: "Metric name", message: "Name this metric so it can be tracked over time."))
        }
        if kind.usesSecondaryValue, secondaryValue == nil {
            issues.append(.init(field: kind.secondaryLabel ?? "Second value", message: "Enter both numbers for a blood pressure reading."))
        }
        if kind.usesSecondaryValue, let secondaryValue, secondaryValue > value {
            issues.append(.init(field: "Blood pressure", message: "Diastolic is higher than systolic — check the two numbers."))
        }
        if value < 0 {
            issues.append(.init(field: kind.primaryLabel, message: "This value cannot be negative."))
        }
        if date > Date().addingTimeInterval(60 * 60 * 24) {
            issues.append(.init(field: "Date", message: "This reading is dated in the future."))
        }
        return issues
    }
}

/// A read-time grouping of one metric's entries.
struct MetricSeries: Identifiable, Hashable {
    let key: String
    let kind: MetricKind
    let displayName: String
    let unit: String
    /// Newest first.
    let entries: [MetricEntry]

    var id: String { key }

    static func == (lhs: MetricSeries, rhs: MetricSeries) -> Bool { lhs.key == rhs.key }
    func hash(into hasher: inout Hasher) { hasher.combine(key) }

    var latest: MetricEntry? { entries.first }
    var chronological: [MetricEntry] { entries.reversed() }
    var isChartable: Bool { entries.count >= 2 }

    var latestChange: Double? {
        guard entries.count >= 2, let newest = entries.first?.value,
              let previous = entries.dropFirst().first?.value
        else { return nil }
        return newest - previous
    }
}

enum MetricSeriesBuilder {
    static func build(from entries: [MetricEntry]) -> [MetricSeries] {
        let grouped = Dictionary(grouping: entries, by: \.seriesKey)

        return grouped.map { key, group -> MetricSeries in
            let sorted = group.sorted { $0.date > $1.date }
            let first = sorted.first
            return MetricSeries(
                key: key,
                kind: first?.kind ?? .custom,
                displayName: first?.displayName ?? key,
                unit: sorted.first(where: { !$0.unit.trimmed.isEmpty })?.unit ?? "",
                entries: sorted
            )
        }
        .sorted { lhs, rhs in
            let left = lhs.latest?.date ?? .distantPast
            let right = rhs.latest?.date ?? .distantPast
            if left == right { return lhs.displayName < rhs.displayName }
            return left > right
        }
    }
}
