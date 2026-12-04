import Foundation
import SwiftData

/// One measured lab value.
///
/// **Why there is no separate `LabTest` entity.** An earlier shape had
/// `LabTest` (the name, unit, reference range) owning many `LabResult` rows.
/// In practice reference ranges and units change between labs and over time, so
/// they belong on the measurement, not on a shared parent — and a shared parent
/// has to be found-or-created on every entry, which is the classic source of
/// near-duplicate rows ("HbA1c" vs "HbA1C"). Instead each result carries its
/// own full context, and results are grouped for trends by `canonicalKey`, a
/// normalized form of the test name. Trends are then a read-time concern and no
/// write can corrupt them.
@Model
final class LabResult {
    var id: UUID = UUID()

    var testName: String = ""
    /// Normalized `testName` used to group a series. Maintained by
    /// `setTestName(_:)` — never set this directly.
    var canonicalKey: String = ""

    /// Numeric value, when the result is numeric.
    var value: Double?
    /// Non-numeric results: "Negative", "Trace", "Not detected".
    var valueText: String = ""
    var unit: String = ""

    /// Reference range as given by the lab. Low/high are optional because many
    /// ranges are one-sided ("< 5.7").
    var referenceLow: Double?
    var referenceHigh: Double?
    /// The range exactly as printed, when it is not two numbers.
    var referenceText: String = ""

    var date: Date = Date()
    var laboratory: String = ""
    /// The user's own notes. Kept strictly separate from the measured value and
    /// from the reference range so the three are never conflated in the UI.
    var notes: String = ""

    var createdAt: Date = Date()

    // MARK: Relationships

    var appointment: Appointment?

    @Relationship(deleteRule: .nullify, inverse: \HealthDocument.labResult)
    var documents: [HealthDocument] = []

    init(
        testName: String = "",
        value: Double? = nil,
        valueText: String = "",
        unit: String = "",
        referenceLow: Double? = nil,
        referenceHigh: Double? = nil,
        referenceText: String = "",
        date: Date = Date(),
        laboratory: String = "",
        notes: String = "",
        appointment: Appointment? = nil
    ) {
        self.id = UUID()
        self.testName = testName
        self.canonicalKey = LabResult.canonicalKey(for: testName)
        self.value = value
        self.valueText = valueText
        self.unit = unit
        self.referenceLow = referenceLow
        self.referenceHigh = referenceHigh
        self.referenceText = referenceText
        self.date = date
        self.laboratory = laboratory
        self.notes = notes
        self.appointment = appointment
        self.createdAt = Date()
    }
}

// MARK: - Naming and grouping

extension LabResult {
    /// Lowercased, punctuation- and whitespace-folded, so that "HbA1c",
    /// "HBA1C" and "Hb A1c" land in the same series.
    static func canonicalKey(for name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined()
    }

    /// Always use this rather than assigning `testName`, so `canonicalKey`
    /// cannot drift out of sync with the display name.
    func setTestName(_ newValue: String) {
        testName = newValue
        canonicalKey = LabResult.canonicalKey(for: newValue)
    }
}

// MARK: - Interpretation

/// Where a value sits relative to the recorded reference range.
///
/// This is arithmetic against the range the user typed in, not a medical
/// judgement, and the UI labels it as such. It never produces a diagnosis.
enum ReferenceComparison: String {
    case below
    case withinRange
    case above
    /// No numeric value, or no numeric range to compare against.
    case notComparable

    var displayName: String {
        switch self {
        case .below: "Below recorded range"
        case .withinRange: "Within recorded range"
        case .above: "Above recorded range"
        case .notComparable: "No range recorded"
        }
    }

    var shortLabel: String {
        switch self {
        case .below: "Low"
        case .withinRange: "In range"
        case .above: "High"
        case .notComparable: "—"
        }
    }
}

extension LabResult {
    var hasNumericValue: Bool { value != nil }

    var comparison: ReferenceComparison {
        guard let value else { return .notComparable }
        if let low = referenceLow, value < low { return .below }
        if let high = referenceHigh, value > high { return .above }
        if referenceLow == nil, referenceHigh == nil { return .notComparable }
        return .withinRange
    }

    /// "5.8 %" or "Negative".
    var valueDescription: String {
        if let value {
            let number = Formatters.decimal(value, fractionDigits: 2)
            return unit.isEmpty ? number : "\(number) \(unit)"
        }
        return valueText.trimmed.isEmpty ? "—" : valueText
    }

    /// "4.0 – 5.6 %", "< 5.7", or the printed text.
    var referenceDescription: String? {
        if !referenceText.trimmed.isEmpty { return referenceText }
        let low = referenceLow.map { Formatters.decimal($0, fractionDigits: 2) }
        let high = referenceHigh.map { Formatters.decimal($0, fractionDigits: 2) }
        let range: String?
        switch (low, high) {
        case let (.some(l), .some(h)): range = "\(l) – \(h)"
        case let (.some(l), .none): range = "≥ \(l)"
        case let (.none, .some(h)): range = "≤ \(h)"
        case (.none, .none): range = nil
        }
        guard let range else { return nil }
        return unit.isEmpty ? range : "\(range) \(unit)"
    }

    var displayName: String { testName.trimmed.isEmpty ? "Lab result" : testName }

    var searchableText: String {
        [testName, valueText, unit, referenceText, laboratory, notes].joined(separator: " ")
    }

    func validationIssues() -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if testName.trimmed.isEmpty {
            issues.append(.init(field: "Test name", message: "Name the test, for example HbA1c."))
        }
        if value == nil, valueText.trimmed.isEmpty {
            issues.append(.init(field: "Result", message: "Enter a numeric value or a result such as \"Negative\"."))
        }
        if let low = referenceLow, let high = referenceHigh, low > high {
            issues.append(.init(field: "Reference range", message: "The low end of the range is above the high end."))
        }
        if date > Date().addingTimeInterval(60 * 60 * 24) {
            issues.append(.init(field: "Date", message: "This result is dated in the future."))
        }
        return issues
    }
}

// MARK: - Series

/// A read-time grouping of results for one test, newest first.
///
/// A value type, built on demand by `LabSeriesBuilder`. Nothing is persisted,
/// so a series can never disagree with the results it summarizes.
struct LabSeries: Identifiable, Hashable {
    let key: String
    let displayName: String
    let unit: String
    let results: [LabResult]

    var id: String { key }

    static func == (lhs: LabSeries, rhs: LabSeries) -> Bool { lhs.key == rhs.key }
    func hash(into hasher: inout Hasher) { hasher.combine(key) }

    /// Newest result in the series.
    var latest: LabResult? { results.first }

    /// Oldest first — the order a chart wants.
    var chronological: [LabResult] { results.reversed() }

    var numericResults: [LabResult] {
        chronological.filter { $0.hasNumericValue }
    }

    var isChartable: Bool { numericResults.count >= 2 }

    /// Change between the two most recent numeric values, if both exist.
    var latestChange: Double? {
        let numeric = results.filter { $0.hasNumericValue }
        guard numeric.count >= 2,
              let newest = numeric.first?.value,
              let previous = numeric.dropFirst().first?.value
        else { return nil }
        return newest - previous
    }

    /// The most recently recorded reference range in the series, used to draw
    /// range guides on the chart.
    var referenceLow: Double? { chronological.reversed().compactMap(\.referenceLow).first }
    var referenceHigh: Double? { chronological.reversed().compactMap(\.referenceHigh).first }
}

enum LabSeriesBuilder {
    /// Groups results into series by `canonicalKey`. Each series is sorted
    /// newest first; series are ordered by their most recent result.
    static func build(from results: [LabResult]) -> [LabSeries] {
        let grouped = Dictionary(grouping: results) { result -> String in
            result.canonicalKey.isEmpty
                ? LabResult.canonicalKey(for: result.testName)
                : result.canonicalKey
        }

        return grouped.map { key, group -> LabSeries in
            let sorted = group.sorted { $0.date > $1.date }
            // Prefer the newest spelling of the name and the newest non-empty unit.
            let name = sorted.first?.testName ?? key
            let unit = sorted.first(where: { !$0.unit.trimmed.isEmpty })?.unit ?? ""
            return LabSeries(key: key, displayName: name, unit: unit, results: sorted)
        }
        .sorted { lhs, rhs in
            let left = lhs.latest?.date ?? .distantPast
            let right = rhs.latest?.date ?? .distantPast
            if left == right { return lhs.displayName < rhs.displayName }
            return left > right
        }
    }
}
