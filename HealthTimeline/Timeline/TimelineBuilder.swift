import Foundation

/// Everything the timeline is derived from. Views pass their `@Query` results
/// straight in, which is what keeps the timeline live: when SwiftData
/// republishes a query, the timeline rebuilds.
struct TimelineInput {
    var medications: [Medication] = []
    var appointments: [Appointment] = []
    var labResults: [LabResult] = []
    var observations: [HealthObservation] = []
    var metrics: [MetricEntry] = []
    var vaccinations: [Vaccination] = []
    var procedures: [MedicalProcedure] = []
    var documents: [HealthDocument] = []
    var notes: [HealthNote] = []

    var isEmpty: Bool {
        medications.isEmpty && appointments.isEmpty && labResults.isEmpty
            && observations.isEmpty && metrics.isEmpty && vaccinations.isEmpty
            && procedures.isEmpty && documents.isEmpty && notes.isEmpty
    }
}

/// Turns stored records into timeline rows.
///
/// Pure and synchronous: same input, same output, no store access, no side
/// effects. That makes the timeline trivially testable and means it can be
/// rebuilt freely during a view update.
///
/// Two editorial decisions are made here, both to keep a long history readable
/// rather than to save work:
///
/// 1. **Measurements are collapsed per day.** Someone weighing themselves every
///    morning would otherwise bury a year of appointments under 365 rows. One
///    row per day summarises that day's readings and opens the full list.
/// 2. **A document linked to another record does not get its own row.** It
///    already appears on the record it documents, so a second row would be a
///    duplicate. Unlinked documents — a certificate with nothing to attach to —
///    do get a row, so nothing is invisible.
enum TimelineBuilder {
    static func build(from input: TimelineInput) -> [TimelineEntry] {
        var entries: [TimelineEntry] = []
        entries.reserveCapacity(
            input.medications.count * 2 + input.appointments.count
                + input.labResults.count + input.observations.count
                + input.vaccinations.count + input.procedures.count
                + input.notes.count
        )

        entries.append(contentsOf: medicationEntries(input.medications))
        entries.append(contentsOf: appointmentEntries(input.appointments))
        entries.append(contentsOf: labEntries(input.labResults))
        entries.append(contentsOf: observationEntries(input.observations))
        entries.append(contentsOf: measurementEntries(input.metrics))
        entries.append(contentsOf: vaccinationEntries(input.vaccinations))
        entries.append(contentsOf: procedureEntries(input.procedures))
        entries.append(contentsOf: documentEntries(input.documents))
        entries.append(contentsOf: noteEntries(input.notes))

        return sort(entries)
    }

    /// Newest first. Ties are broken by kind then title so the order is stable
    /// between rebuilds — otherwise rows would shuffle on every edit.
    static func sort(_ entries: [TimelineEntry]) -> [TimelineEntry] {
        entries.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            if lhs.kind.rawValue != rhs.kind.rawValue { return lhs.kind.rawValue < rhs.kind.rawValue }
            return lhs.id < rhs.id
        }
    }

    /// Groups sorted entries into the timeline's sections: anything in the
    /// future first under "Upcoming", then one section per year, newest first.
    static func sections(from entries: [TimelineEntry]) -> [TimelineSection] {
        let now = Date()
        let upcoming = entries.filter { $0.date > now }
        let past = entries.filter { $0.date <= now }

        var sections: [TimelineSection] = []
        if !upcoming.isEmpty {
            // Soonest first inside Upcoming — the opposite of the past, because
            // "what is next" is the question being asked.
            sections.append(TimelineSection(year: nil, entries: upcoming.sorted { $0.date < $1.date }))
        }

        let byYear = Dictionary(grouping: past) { $0.date.yearComponent }
        for year in byYear.keys.sorted(by: >) {
            sections.append(TimelineSection(year: year, entries: byYear[year] ?? []))
        }
        return sections
    }

    // MARK: - Medications

    /// One row for the start, and a second for the end once there is one. This
    /// is why stopping a medication *adds* to the history instead of changing a
    /// row in place.
    private static func medicationEntries(_ medications: [Medication]) -> [TimelineEntry] {
        var entries: [TimelineEntry] = []
        for medication in medications {
            let summary = medication.summaryLine
            let name = medication.displayName
            let subtitle = summary.isEmpty ? name : "\(name) · \(summary)"

            entries.append(
                TimelineEntry(
                    id: "medication-start-\(medication.id.uuidString)",
                    date: medication.startDate,
                    kind: medication.startedEventKind,
                    title: medication.startedEventKind.displayName,
                    subtitle: subtitle,
                    detail: medication.reasonForTaking.nilIfBlank,
                    attachmentCount: medication.documents.count,
                    reference: .medication(medication, started: true),
                    searchableText: medication.searchableText
                )
            )

            if let endDate = medication.endDate {
                entries.append(
                    TimelineEntry(
                        id: "medication-stop-\(medication.id.uuidString)",
                        date: endDate,
                        kind: medication.stoppedEventKind,
                        title: medication.stoppedEventKind.displayName,
                        subtitle: subtitle,
                        detail: medication.reasonStopped.nilIfBlank,
                        attachmentCount: 0,
                        reference: .medication(medication, started: false),
                        searchableText: medication.searchableText
                    )
                )
            }
        }
        return entries
    }

    // MARK: - Appointments

    private static func appointmentEntries(_ appointments: [Appointment]) -> [TimelineEntry] {
        appointments.map { appointment in
            TimelineEntry(
                id: "appointment-\(appointment.id.uuidString)",
                date: appointment.date,
                kind: .appointment,
                title: TimelineEventKind.appointment.displayName,
                subtitle: appointment.displayTitle,
                detail: appointment.subtitleLine.nilIfBlank ?? appointment.reason.nilIfBlank,
                attachmentCount: appointment.documents.count,
                reference: .appointment(appointment),
                searchableText: appointment.searchableText
            )
        }
    }

    // MARK: - Labs

    private static func labEntries(_ results: [LabResult]) -> [TimelineEntry] {
        results.map { result in
            TimelineEntry(
                id: "lab-\(result.id.uuidString)",
                date: result.date,
                kind: .labResult,
                title: TimelineEventKind.labResult.displayName,
                subtitle: "\(result.displayName) · \(result.valueDescription)",
                detail: result.laboratory.nilIfBlank,
                attachmentCount: result.documents.count,
                reference: .labResult(result),
                searchableText: result.searchableText
            )
        }
    }

    // MARK: - Observations

    private static func observationEntries(_ observations: [HealthObservation]) -> [TimelineEntry] {
        observations.map { observation in
            TimelineEntry(
                id: "observation-\(observation.id.uuidString)",
                date: observation.date,
                kind: observation.eventKind,
                title: observation.eventKind.displayName,
                subtitle: observation.displayTitle,
                detail: observation.summaryLine.nilIfBlank,
                attachmentCount: observation.documents.count,
                reference: .observation(observation),
                searchableText: observation.searchableText
            )
        }
    }

    // MARK: - Measurements

    /// Collapsed to one row per calendar day. See the type comment for why.
    private static func measurementEntries(_ metrics: [MetricEntry]) -> [TimelineEntry] {
        guard !metrics.isEmpty else { return [] }

        let byDay = Dictionary(grouping: metrics) { $0.date.startOfDay }

        return byDay.map { day, entriesForDay -> TimelineEntry in
            let sorted = entriesForDay.sorted { $0.date > $1.date }

            // One reading that day reads better as itself than as a summary.
            let subtitle: String
            if sorted.count == 1, let only = sorted.first {
                subtitle = "\(only.displayName) · \(only.valueDescription)"
            } else {
                // Latest reading per metric, so three weigh-ins show once.
                var seen = Set<String>()
                let distinct = sorted.filter { seen.insert($0.seriesKey).inserted }
                subtitle = distinct
                    .prefix(3)
                    .map { "\($0.displayName) \($0.valueDescription)" }
                    .joined(separator: " · ")
            }

            let detail = sorted.count > 1
                ? Formatters.count(sorted.count, "reading")
                : nil

            return TimelineEntry(
                id: "measurements-\(Int(day.timeIntervalSince1970))",
                // Latest reading of the day, so the row sorts sensibly against
                // other events that day rather than sitting at midnight.
                date: sorted.first?.date ?? day,
                kind: .measurement,
                title: TimelineEventKind.measurement.displayName,
                subtitle: subtitle,
                detail: detail,
                attachmentCount: 0,
                reference: .measurements(day: day, entries: sorted),
                searchableText: sorted.map(\.searchableText).joined(separator: " ")
            )
        }
    }

    // MARK: - Vaccinations

    private static func vaccinationEntries(_ vaccinations: [Vaccination]) -> [TimelineEntry] {
        vaccinations.map { vaccination in
            TimelineEntry(
                id: "vaccination-\(vaccination.id.uuidString)",
                date: vaccination.date,
                kind: .vaccination,
                title: TimelineEventKind.vaccination.displayName,
                subtitle: vaccination.displayName,
                detail: vaccination.summaryLine.nilIfBlank,
                attachmentCount: vaccination.documents.count,
                reference: .vaccination(vaccination),
                searchableText: vaccination.searchableText
            )
        }
    }

    // MARK: - Procedures

    private static func procedureEntries(_ procedures: [MedicalProcedure]) -> [TimelineEntry] {
        procedures.map { procedure in
            var detailParts: [String] = []
            if let stay = procedure.stayDescription { detailParts.append(stay) }
            if !procedure.summaryLine.isEmpty { detailParts.append(procedure.summaryLine) }

            return TimelineEntry(
                id: "procedure-\(procedure.id.uuidString)",
                date: procedure.date,
                kind: procedure.eventKind,
                title: procedure.eventKind.displayName,
                subtitle: procedure.displayName,
                detail: detailParts.isEmpty ? nil : detailParts.joined(separator: " · "),
                attachmentCount: procedure.documents.count,
                reference: .procedure(procedure),
                searchableText: procedure.searchableText
            )
        }
    }

    // MARK: - Documents

    /// Only unlinked documents. A linked one is already visible on its record.
    private static func documentEntries(_ documents: [HealthDocument]) -> [TimelineEntry] {
        documents
            .filter { !$0.isLinked }
            .map { document in
                TimelineEntry(
                    id: "document-\(document.id.uuidString)",
                    date: document.documentDate,
                    kind: .document,
                    title: TimelineEventKind.document.displayName,
                    subtitle: document.displayTitle,
                    detail: document.category.displayName,
                    attachmentCount: 1,
                    reference: .document(document),
                    searchableText: document.searchableText
                )
            }
    }

    // MARK: - Notes

    private static func noteEntries(_ notes: [HealthNote]) -> [TimelineEntry] {
        notes
            .filter(\.showsInTimeline)
            .map { note in
                TimelineEntry(
                    id: "note-\(note.id.uuidString)",
                    date: note.date,
                    kind: .note,
                    title: TimelineEventKind.note.displayName,
                    subtitle: note.displayTitle,
                    detail: note.excerpt.nilIfBlank,
                    attachmentCount: note.documents.count,
                    reference: .note(note),
                    searchableText: note.searchableText
                )
            }
    }
}

// MARK: - Context around a date

extension TimelineBuilder {
    /// Entries within `days` either side of `date`, excluding `excludingID`.
    ///
    /// This is what answers "what else was going on when I started this
    /// medication?" — shown on every detail screen, and the reason the app is a
    /// history rather than a set of lists.
    static func context(
        around date: Date,
        in entries: [TimelineEntry],
        days: Int = 30,
        excludingID: String? = nil,
        limit: Int = 8
    ) -> [TimelineEntry] {
        let lower = date.adding(days: -days)
        let upper = date.adding(days: days)

        return entries
            .filter { entry in
                guard entry.id != excludingID else { return false }
                return entry.date >= lower && entry.date <= upper
            }
            .sorted { lhs, rhs in
                // Closest in time to the anchor date first.
                let left = abs(lhs.date.timeIntervalSince(date))
                let right = abs(rhs.date.timeIntervalSince(date))
                if left == right { return lhs.date > rhs.date }
                return left < right
            }
            .prefix(limit)
            .sorted { $0.date > $1.date }
    }
}
