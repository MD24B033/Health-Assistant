import Charts
import SwiftUI

/// One plotted point. Charts are fed plain value types rather than SwiftData
/// models so the chart builder never has to unwrap an optional or touch a
/// managed object mid-render.
struct ChartPoint: Identifiable, Hashable {
    let id: UUID
    let date: Date
    let value: Double
    /// Used by blood pressure to plot systolic and diastolic as two series.
    var seriesName: String = ""
}

/// Trend chart for a lab series.
///
/// The reference range is drawn as a shaded band with dashed edges, clearly
/// behind the data and labelled as *recorded* range — it is the range the user
/// typed from their report, not a judgement the app is making. No point is
/// coloured "bad" and no threshold is editorialised.
struct LabTrendChart: View {
    let series: LabSeries
    var height: CGFloat = 200

    private var points: [ChartPoint] {
        series.numericResults.compactMap { result in
            guard let value = result.value else { return nil }
            return ChartPoint(id: result.id, date: result.date, value: value)
        }
    }

    var body: some View {
        if points.count < 2 {
            Text("Two or more numeric results are needed to show a trend.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: AppSpacing.small) {
                Chart {
                    if let low = series.referenceLow, let high = series.referenceHigh {
                        RectangleMark(
                            yStart: .value("Reference low", low),
                            yEnd: .value("Reference high", high)
                        )
                        .foregroundStyle(Color.green.opacity(0.10))
                    }
                    if let low = series.referenceLow {
                        RuleMark(y: .value("Reference low", low))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(.secondary.opacity(0.5))
                    }
                    if let high = series.referenceHigh {
                        RuleMark(y: .value("Reference high", high))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(.secondary.opacity(0.5))
                    }

                    ForEach(points) { point in
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value(series.displayName, point.value)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Color.accentColor)

                        PointMark(
                            x: .value("Date", point.date),
                            y: .value(series.displayName, point.value)
                        )
                        .foregroundStyle(Color.accentColor)
                        .symbolSize(60)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4))
                }
                .frame(height: height)
                .accessibilityLabel("\(series.displayName) trend")
                .accessibilityValue(accessibilitySummary)

                if series.referenceLow != nil || series.referenceHigh != nil {
                    Label(
                        "Shaded band is the reference range recorded with your results.",
                        systemImage: "info.circle"
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// VoiceOver cannot read a chart, so it gets the series in words.
    private var accessibilitySummary: String {
        let described = points.suffix(6).map { point in
            "\(Formatters.mediumDate(point.date)): \(Formatters.decimal(point.value, fractionDigits: 2)) \(series.unit)"
        }
        return described.joined(separator: ", ")
    }
}

/// Trend chart for a health metric.
///
/// Blood pressure plots as two labelled series; sleep and steps plot as bars,
/// because a cumulative daily total reads wrong as a continuous line.
struct MetricTrendChart: View {
    let series: MetricSeries
    var height: CGFloat = 200

    private var usesBars: Bool {
        series.kind == .sleep || series.kind == .steps
    }

    private var points: [ChartPoint] {
        if series.kind.usesSecondaryValue {
            return series.chronological.flatMap { entry -> [ChartPoint] in
                var result = [
                    ChartPoint(id: entry.id, date: entry.date, value: entry.value, seriesName: "Systolic"),
                ]
                if let secondary = entry.secondaryValue {
                    result.append(
                        ChartPoint(
                            // A distinct id so the two series do not collide.
                            id: UUID(),
                            date: entry.date,
                            value: secondary,
                            seriesName: "Diastolic"
                        )
                    )
                }
                return result
            }
        }
        return series.chronological.map {
            ChartPoint(id: $0.id, date: $0.date, value: $0.value, seriesName: series.displayName)
        }
    }

    var body: some View {
        if points.count < 2 {
            Text("Record another reading to see this as a chart.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Chart(points) { point in
                if usesBars {
                    BarMark(
                        x: .value("Date", point.date, unit: .day),
                        y: .value(series.displayName, point.value)
                    )
                    .foregroundStyle(Color.accentColor.opacity(0.75))
                    .cornerRadius(3)
                } else {
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value(series.displayName, point.value)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(by: .value("Series", point.seriesName))

                    PointMark(
                        x: .value("Date", point.date),
                        y: .value(series.displayName, point.value)
                    )
                    .foregroundStyle(by: .value("Series", point.seriesName))
                    .symbolSize(50)
                }
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
            // One series needs no legend; blood pressure does.
            .chartLegend(series.kind.usesSecondaryValue ? .visible : .hidden)
            .frame(height: height)
            .accessibilityLabel("\(series.displayName) over time")
            .accessibilityValue(accessibilitySummary)
        }
    }

    private var accessibilitySummary: String {
        series.chronological.suffix(6).map { entry in
            "\(Formatters.mediumDate(entry.date)): \(entry.valueDescription)"
        }
        .joined(separator: ", ")
    }
}

/// Tiny inline chart for dashboard cards: shape only, no axes.
struct Sparkline: View {
    let values: [Double]
    var tint: Color = .accentColor
    var height: CGFloat = 28

    private var points: [ChartPoint] {
        values.enumerated().map { index, value in
            ChartPoint(
                id: UUID(),
                // Index as a synthetic date: a sparkline shows shape, not time.
                date: Date(timeIntervalSince1970: TimeInterval(index) * 86_400),
                value: value
            )
        }
    }

    var body: some View {
        if values.count >= 2 {
            Chart(points) { point in
                LineMark(
                    x: .value("Index", point.date),
                    y: .value("Value", point.value)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(tint)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .frame(width: 64, height: height)
            // Decorative: the value it illustrates is already stated in text.
            .accessibilityHidden(true)
        }
    }
}

/// Up / down / level indicator for a change between two readings.
///
/// Deliberately neutral: an arrow and a number, never a colour that implies
/// better or worse. Whether a rise is good is not something this app knows.
struct ChangeIndicator: View {
    let change: Double
    var fractionDigits: Int = 1
    var unit: String = ""

    private var symbol: String {
        if change > 0 { return "arrow.up" }
        if change < 0 { return "arrow.down" }
        return "equal"
    }

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.caption2.weight(.semibold))
            Text(Formatters.decimal(abs(change), fractionDigits: fractionDigits))
                .font(.caption.weight(.medium))
                .monospacedDigit()
            if !unit.isEmpty {
                Text(unit).font(.caption)
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            change == 0
                ? "No change since the previous reading"
                : "\(change > 0 ? "Up" : "Down") \(Formatters.decimal(abs(change), fractionDigits: fractionDigits)) \(unit) since the previous reading"
        )
    }
}
