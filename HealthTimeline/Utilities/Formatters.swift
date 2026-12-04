import Foundation

/// Centralized formatting.
///
/// Every date, number and duration the user sees goes through here, so the app
/// reads consistently and so locale handling lives in one place. Formatters are
/// cached because creating a `DateFormatter` per row is a measurable cost in a
/// long timeline.
enum Formatters {
    // MARK: Numbers

    /// Trims trailing zeros: 5.80 -> "5.8", 72.0 -> "72".
    ///
    /// Uses `FormatStyle` rather than a cached `NumberFormatter`. A shared
    /// mutable formatter would be a data race here: the export runs on a
    /// background task and formats numbers for the CSVs while the UI is also
    /// formatting values for the screen.
    static func decimal(_ value: Double, fractionDigits: Int = 2) -> String {
        value.formatted(.number.precision(.fractionLength(0...max(0, fractionDigits))))
    }

    /// Signed, for showing change between readings: "+0.2", "-1.5".
    static func signedDecimal(_ value: Double, fractionDigits: Int = 2) -> String {
        let magnitude = decimal(abs(value), fractionDigits: fractionDigits)
        if value > 0 { return "+\(magnitude)" }
        if value < 0 { return "-\(magnitude)" }
        return magnitude
    }

    static func fileSize(_ bytes: Int) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB]
        return formatter.string(fromByteCount: Int64(bytes))
    }

    // MARK: Dates

    /// "Sep 28, 2026"
    static func mediumDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// "Sep 28" — year omitted, for use under a year heading.
    static func dayAndMonth(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "Sep 28, 2026 at 09:15"
    static func dateAndTime(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().year().hour().minute())
    }

    static func timeOnly(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute())
    }

    /// "Monday, 28 September"
    static func weekdayAndDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    static func year(_ date: Date) -> String {
        date.formatted(.dateTime.year())
    }

    /// "Today", "Yesterday", "Tomorrow", else a medium date. Used wherever a
    /// date near today is more legible as a word.
    static func relativeDay(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return mediumDate(date)
    }

    /// "3 days ago", "in 2 weeks".
    static func relativeDescription(_ date: Date, from reference: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: reference)
    }

    // MARK: Durations

    /// "45 min", "2h", "2h 30m"
    static func duration(minutes: Int) -> String {
        guard minutes > 0 else { return "—" }
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let remainder = minutes % 60
        if remainder == 0 { return "\(hours)h" }
        return "\(hours)h \(remainder)m"
    }

    /// Human span between two dates, in the largest sensible unit.
    /// `openEnded` phrases it as an ongoing period: "3 months so far".
    static func durationBetween(_ start: Date, _ end: Date, openEnded: Bool) -> String {
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month, .day], from: start, to: end)
        let years = components.year ?? 0
        let months = components.month ?? 0
        let days = components.day ?? 0

        let base: String
        if years > 0 {
            base = months > 0
                ? "\(years) \(pluralize(years, "year")), \(months) \(pluralize(months, "month"))"
                : "\(years) \(pluralize(years, "year"))"
        } else if months > 0 {
            base = "\(months) \(pluralize(months, "month"))"
        } else if days > 0 {
            base = "\(days) \(pluralize(days, "day"))"
        } else {
            base = openEnded ? "Started today" : "Same day"
        }

        guard openEnded, days > 0 || months > 0 || years > 0 else { return base }
        return "\(base) so far"
    }

    static func pluralize(_ count: Int, _ singular: String) -> String {
        count == 1 ? singular : "\(singular)s"
    }

    /// "3 medications", "1 medication"
    static func count(_ count: Int, _ singular: String) -> String {
        "\(count) \(pluralize(count, singular))"
    }
}
