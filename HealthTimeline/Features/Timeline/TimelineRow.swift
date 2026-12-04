import SwiftUI

/// One row of the timeline: date gutter, kind icon, title, record, detail.
///
/// The date sits in a fixed-width leading gutter so rows line up down the
/// screen — that vertical rhythm is what makes a long list read as a
/// chronology rather than as a pile of cards. At accessibility text sizes the
/// gutter is abandoned and the date moves above the content, because a
/// fixed-width column cannot hold a date at those sizes.
struct TimelineRow: View {
    let entry: TimelineEntry
    /// `true` in contexts that mix years, such as search results.
    var showsYear: Bool = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var dateText: String {
        showsYear ? Formatters.mediumDate(entry.date) : Formatters.dayAndMonth(entry.date)
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            stackedLayout
        } else {
            gutterLayout
        }
    }

    private var gutterLayout: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            Text(dateText)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: showsYear ? 86 : 52, alignment: .leading)
                .padding(.top, 2)

            RecordIcon(systemName: entry.kind.symbolName, tint: entry.kind.tint, size: 30)

            content
        }
        .padding(.vertical, AppSpacing.small)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: AppSpacing.tiny) {
            Text(Formatters.mediumDate(entry.date))
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            content
        }
        .padding(.vertical, AppSpacing.small)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(entry.kind.tint == .secondary ? .secondary : entry.kind.tint)
                .textCase(.uppercase)
                .tracking(0.3)

            Text(entry.subtitle)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if let detail = entry.detail, !detail.isEmpty {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if entry.attachmentCount > 0 {
                Label(
                    "\(entry.attachmentCount)",
                    systemImage: "paperclip"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One sentence per row for VoiceOver, instead of five separate nodes.
    private var accessibilityLabel: String {
        var parts = [Formatters.mediumDate(entry.date), entry.title, entry.subtitle]
        if let detail = entry.detail, !detail.isEmpty { parts.append(detail) }
        if entry.attachmentCount > 0 {
            parts.append(Formatters.count(entry.attachmentCount, "attachment"))
        }
        return parts.joined(separator: ", ")
    }
}

/// Routes a timeline row to the record it represents. The single place that
/// maps a `TimelineReference` to a screen.
struct TimelineEntryDestination: View {
    let entry: TimelineEntry

    var body: some View {
        switch entry.reference {
        case let .medication(medication, _):
            MedicationDetailView(medication: medication)
        case let .appointment(appointment):
            AppointmentDetailView(appointment: appointment)
        case let .labResult(result):
            LabResultDetailView(result: result)
        case let .observation(observation):
            ObservationDetailView(observation: observation)
        case let .measurements(day, entries):
            MeasurementDayView(day: day, entries: entries)
        case let .vaccination(vaccination):
            VaccinationDetailView(vaccination: vaccination)
        case let .procedure(procedure):
            ProcedureDetailView(procedure: procedure)
        case let .document(document):
            DocumentDetailView(document: document)
        case let .note(note):
            HealthNoteDetailView(note: note)
        }
    }
}
