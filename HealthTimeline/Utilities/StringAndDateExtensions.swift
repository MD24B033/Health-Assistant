import Foundation

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfBlank: String? {
        trimmed.isEmpty ? nil : self
    }

    /// Diacritic- and case-insensitive containment, so searching "jose" finds
    /// "José" and "vitamin d" finds "Vitamin D".
    func matchesSearch(_ query: String) -> Bool {
        let needle = query.trimmed
        guard !needle.isEmpty else { return true }
        return range(
            of: needle,
            options: [.caseInsensitive, .diacriticInsensitive]
        ) != nil
    }

    /// All query tokens must appear somewhere, in any order: "vit d" matches
    /// "Vitamin D3". Keeps multi-word search useful without a search index.
    func matchesAllTokens(of query: String) -> Bool {
        let tokens = query
            .components(separatedBy: .whitespacesAndNewlines)
            .map { $0.trimmed }
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return true }
        return tokens.allSatisfy { matchesSearch($0) }
    }
}

extension Date {
    var startOfDay: Date {
        Calendar.current.startOfDay(for: self)
    }

    var endOfDay: Date {
        let calendar = Calendar.current
        let next = calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? self
        return next.addingTimeInterval(-1)
    }

    var yearComponent: Int {
        Calendar.current.component(.year, from: self)
    }

    func adding(days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: self) ?? self
    }

    func adding(months: Int) -> Date {
        Calendar.current.date(byAdding: .month, value: months, to: self) ?? self
    }

    func isSameDay(as other: Date) -> Bool {
        Calendar.current.isDate(self, inSameDayAs: other)
    }
}

/// A closed date window used by the timeline, charts and metric history.
///
/// `all` is modelled as a case rather than as an optional range so that call
/// sites read as a choice rather than as a nil check.
enum DateRangeFilter: String, CaseIterable, Identifiable, Hashable {
    case all
    case lastMonth
    case last3Months
    case last6Months
    case lastYear
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: "All time"
        case .lastMonth: "Last month"
        case .last3Months: "Last 3 months"
        case .last6Months: "Last 6 months"
        case .lastYear: "Last year"
        case .custom: "Custom range"
        }
    }

    /// Months back from today, or nil for `all` / `custom`.
    var monthsBack: Int? {
        switch self {
        case .all, .custom: nil
        case .lastMonth: 1
        case .last3Months: 3
        case .last6Months: 6
        case .lastYear: 12
        }
    }

    /// Resolves to an actual interval. `customStart`/`customEnd` are only
    /// consulted for `.custom`.
    func interval(customStart: Date, customEnd: Date) -> DateInterval? {
        switch self {
        case .all:
            return nil
        case .custom:
            let lower = min(customStart, customEnd).startOfDay
            let upper = max(customStart, customEnd).endOfDay
            return DateInterval(start: lower, end: upper)
        default:
            guard let months = monthsBack else { return nil }
            let now = Date()
            // The upper bound is deliberately far future, not `now`: a date
            // filter on the timeline should still show upcoming appointments.
            return DateInterval(start: now.adding(months: -months).startOfDay, end: .distantFuture)
        }
    }

    func contains(_ date: Date, customStart: Date, customEnd: Date) -> Bool {
        guard let interval = interval(customStart: customStart, customEnd: customEnd) else {
            return true
        }
        return interval.contains(date) || date == interval.start
    }
}
