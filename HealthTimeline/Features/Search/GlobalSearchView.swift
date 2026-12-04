import SwiftData
import SwiftUI

/// Search across the whole health record.
struct GlobalSearchView: View {
    @Query(sort: \Medication.startDate, order: .reverse) private var medications: [Medication]
    @Query(sort: \Appointment.date, order: .reverse) private var appointments: [Appointment]
    @Query(sort: \LabResult.date, order: .reverse) private var labResults: [LabResult]
    @Query(sort: \HealthObservation.date, order: .reverse) private var observations: [HealthObservation]
    @Query(sort: \MetricEntry.date, order: .reverse) private var metrics: [MetricEntry]
    @Query(sort: \Vaccination.date, order: .reverse) private var vaccinations: [Vaccination]
    @Query(sort: \MedicalProcedure.date, order: .reverse) private var procedures: [MedicalProcedure]
    @Query(sort: \HealthDocument.documentDate, order: .reverse) private var documents: [HealthDocument]
    @Query(sort: \HealthNote.date, order: .reverse) private var notes: [HealthNote]
    @Query(sort: \Doctor.name) private var doctors: [Doctor]
    @Query(sort: \DoctorQuestion.createdAt, order: .reverse) private var questions: [DoctorQuestion]
    @Query private var profiles: [HealthProfile]

    @State private var query = ""

    private var input: SearchInput {
        SearchInput(
            medications: medications,
            appointments: appointments,
            labResults: labResults,
            observations: observations,
            metrics: metrics,
            vaccinations: vaccinations,
            procedures: procedures,
            documents: documents,
            notes: notes,
            doctors: doctors,
            questions: questions,
            profile: profiles.first
        )
    }

    private var groups: [(group: SearchGroup, results: [SearchResult])] {
        SearchService.grouped(SearchService.search(query, in: input))
    }

    private var totalCount: Int {
        groups.reduce(0) { $0 + $1.results.count }
    }

    var body: some View {
        NavigationStack {
            Group {
                if query.trimmed.count < 2 {
                    searchPrompt
                } else if groups.isEmpty {
                    NoSearchResultsView(query: query)
                } else {
                    resultsList
                }
            }
            .navigationTitle("Search")
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search your health record"
            )
            .textInputAutocapitalization(.never)
        }
    }

    private var searchPrompt: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                SectionCard(title: "Search everything") {
                    Text("One search covers medications, supplements, appointments, providers, symptoms, lab results, measurements, vaccinations, procedures, notes, questions and documents.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SectionCard(title: "Try") {
                    Text("Searching a medication name finds the medication itself, the appointments that mention it, results and notes that refer to it, and any document whose title or notes name it.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !suggestions.isEmpty {
                    SectionCard(title: "From your record") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: AppSpacing.small) {
                                ForEach(suggestions, id: \.self) { suggestion in
                                    Button(suggestion) { query = suggestion }
                                        .font(.footnote)
                                        .buttonStyle(.bordered)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
    }

    /// A few real names from the user's own record, so the prompt is not a
    /// generic placeholder.
    private var suggestions: [String] {
        var seen = Set<String>()
        var result: [String] = []

        for medication in medications.prefix(4) where !medication.name.trimmed.isEmpty {
            if seen.insert(medication.name.lowercased()).inserted { result.append(medication.name) }
        }
        for lab in labResults.prefix(3) where !lab.testName.trimmed.isEmpty {
            if seen.insert(lab.testName.lowercased()).inserted { result.append(lab.testName) }
        }
        for doctor in doctors.prefix(2) where !doctor.name.trimmed.isEmpty {
            if seen.insert(doctor.name.lowercased()).inserted { result.append(doctor.name) }
        }
        return result
    }

    private var resultsList: some View {
        List {
            Section {
                Text("\(totalCount) \(Formatters.pluralize(totalCount, "result")) for \"\(query.trimmed)\"")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            ForEach(groups, id: \.group.id) { entry in
                Section(entry.group.title) {
                    ForEach(entry.results) { result in
                        NavigationLink {
                            SearchResultDestination(destination: result.destination)
                        } label: {
                            SearchResultRow(result: result)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

struct SearchResultRow: View {
    let result: SearchResult

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            RecordIcon(systemName: result.symbolName, tint: .accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(result.title)
                    .font(.body.weight(.medium))
                    .lineLimit(2)

                if !result.subtitle.trimmed.isEmpty {
                    Text(result.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: AppSpacing.small)

            if let date = result.date {
                Text(Formatters.mediumDate(date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [result.title, result.subtitle, result.date.map(Formatters.mediumDate) ?? ""]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        )
    }
}

/// Maps a search hit to its screen.
struct SearchResultDestination: View {
    let destination: SearchDestination

    var body: some View {
        switch destination {
        case let .medication(medication):
            MedicationDetailView(medication: medication)
        case let .appointment(appointment):
            AppointmentDetailView(appointment: appointment)
        case let .labResult(result):
            LabResultDetailView(result: result)
        case let .observation(observation):
            ObservationDetailView(observation: observation)
        case let .metric(entry):
            MetricSeriesDetailView(seriesKey: entry.seriesKey)
        case let .vaccination(vaccination):
            VaccinationDetailView(vaccination: vaccination)
        case let .procedure(procedure):
            ProcedureDetailView(procedure: procedure)
        case let .document(document):
            DocumentDetailView(document: document)
        case let .note(note):
            HealthNoteDetailView(note: note)
        case let .doctor(doctor):
            DoctorDetailView(doctor: doctor)
        case let .question(question):
            // A question lives on its appointment when it has one; otherwise
            // the questions list is the only place it exists.
            if let appointment = question.askedAt {
                AppointmentDetailView(appointment: appointment)
            } else {
                DoctorQuestionsView()
            }
        case .profile:
            HealthProfileView()
        }
    }
}
