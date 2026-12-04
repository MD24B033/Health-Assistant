import SwiftData
import SwiftUI

/// Supplies built timeline entries to its content.
///
/// All nine queries live here once rather than being repeated in every screen
/// that needs the timeline. Because they are `@Query`, SwiftData republishes on
/// any relevant change and the entries rebuild — which is what makes "the
/// timeline updates automatically" hold without a single manual refresh call.
struct TimelineProvider<Content: View>: View {
    @Query(sort: \Medication.startDate, order: .reverse)
    private var medications: [Medication]

    @Query(sort: \Appointment.date, order: .reverse)
    private var appointments: [Appointment]

    @Query(sort: \LabResult.date, order: .reverse)
    private var labResults: [LabResult]

    @Query(sort: \HealthObservation.date, order: .reverse)
    private var observations: [HealthObservation]

    @Query(sort: \MetricEntry.date, order: .reverse)
    private var metrics: [MetricEntry]

    @Query(sort: \Vaccination.date, order: .reverse)
    private var vaccinations: [Vaccination]

    @Query(sort: \MedicalProcedure.date, order: .reverse)
    private var procedures: [MedicalProcedure]

    @Query(sort: \HealthDocument.documentDate, order: .reverse)
    private var documents: [HealthDocument]

    @Query(sort: \HealthNote.date, order: .reverse)
    private var notes: [HealthNote]

    @ViewBuilder var content: ([TimelineEntry]) -> Content

    var body: some View {
        content(TimelineBuilder.build(from: TimelineInput(
            medications: medications,
            appointments: appointments,
            labResults: labResults,
            observations: observations,
            metrics: metrics,
            vaccinations: vaccinations,
            procedures: procedures,
            documents: documents,
            notes: notes
        )))
    }
}

/// "What else was happening then" — shown on detail screens.
///
/// This is the connective tissue of the product: on a medication's page it
/// answers "what happened around the time I started this?", and on an
/// appointment's page it shows what the visit sat between.
struct TimelineContextSection: View {
    let date: Date
    var excludingID: String?
    var title: String = "Around this time"
    var windowDays: Int = 30

    var body: some View {
        TimelineProvider { entries in
            let context = TimelineBuilder.context(
                around: date,
                in: entries,
                days: windowDays,
                excludingID: excludingID
            )

            if !context.isEmpty {
                SectionCard(
                    title: title,
                    footnote: "Records within \(windowDays) days, nearest first. Proximity in time is not a link between them."
                ) {
                    ForEach(Array(context.enumerated()), id: \.element.id) { index, entry in
                        NavigationLink {
                            TimelineEntryDestination(entry: entry)
                        } label: {
                            TimelineRow(entry: entry, showsYear: true)
                        }
                        .buttonStyle(.plain)

                        if index < context.count - 1 {
                            CardDivider()
                        }
                    }
                }
            }
        }
    }
}
