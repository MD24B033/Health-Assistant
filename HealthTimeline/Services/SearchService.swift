import Foundation
import SwiftData

/// One search hit, with enough to render a row and open the record.
struct SearchResult: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let date: Date?
    let symbolName: String
    let destination: SearchDestination

    /// Which group it belongs to in the results list.
    let group: SearchGroup
}

/// Where a result opens. Carries the model object, like `TimelineReference`.
enum SearchDestination {
    case medication(Medication)
    case appointment(Appointment)
    case labResult(LabResult)
    case observation(HealthObservation)
    case metric(MetricEntry)
    case vaccination(Vaccination)
    case procedure(MedicalProcedure)
    case document(HealthDocument)
    case note(HealthNote)
    case doctor(Doctor)
    case question(DoctorQuestion)
    case profile
}

/// Result groups, in the order they are shown.
///
/// Ordered by what a search is usually *for*: the thing itself first
/// (medications, results), then the care around it, then the paperwork.
enum SearchGroup: Int, CaseIterable, Identifiable, Comparable {
    case medications
    case labResults
    case appointments
    case observations
    case measurements
    case vaccinations
    case procedures
    case notes
    case questions
    case documents
    case providers
    case profile

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .medications: "Medications & supplements"
        case .labResults: "Lab results"
        case .appointments: "Appointments"
        case .observations: "Symptoms & observations"
        case .measurements: "Measurements"
        case .vaccinations: "Vaccinations"
        case .procedures: "Procedures & stays"
        case .notes: "Notes"
        case .questions: "Questions"
        case .documents: "Documents"
        case .providers: "Providers"
        case .profile: "Health profile"
        }
    }

    static func < (lhs: SearchGroup, rhs: SearchGroup) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// Global search across every kind of record.
///
/// **Why this is in-memory rather than `#Predicate`.** A predicate-based search
/// would need a dozen separate fetches with `||` chains over every text field,
/// and SwiftData's predicates cannot reach through relationships or compare
/// enum-backed properties — so "appointments mentioning Vitamin D" would be
/// impossible to express. Instead each model exposes one `searchableText`, and
/// matching happens here with diacritic- and case-insensitive, all-tokens
/// logic. For a personal health record — hundreds to low thousands of rows —
/// this is instant, and it is the only approach that makes the brief's example
/// (searching "Vitamin D" finding the medication, the appointments that mention
/// it, related results, notes and documents) actually work.
enum SearchService {
    static func search(_ rawQuery: String, in input: SearchInput) -> [SearchResult] {
        let query = rawQuery.trimmed
        guard query.count >= 2 else { return [] }

        var results: [SearchResult] = []

        for item in input.medications where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "medication-\(item.id.uuidString)",
                title: item.displayName,
                subtitle: [item.summaryLine, item.status.displayName]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · "),
                date: item.startDate,
                symbolName: item.kind.symbolName,
                destination: .medication(item),
                group: .medications
            ))
        }

        for item in input.labResults where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "lab-\(item.id.uuidString)",
                title: item.displayName,
                subtitle: item.valueDescription,
                date: item.date,
                symbolName: "testtube.2",
                destination: .labResult(item),
                group: .labResults
            ))
        }

        for item in input.appointments where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "appointment-\(item.id.uuidString)",
                title: item.displayTitle,
                subtitle: item.subtitleLine.nilIfBlank ?? item.reason,
                date: item.date,
                symbolName: "stethoscope",
                destination: .appointment(item),
                group: .appointments
            ))
        }

        for item in input.observations where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "observation-\(item.id.uuidString)",
                title: item.displayTitle,
                subtitle: item.summaryLine,
                date: item.date,
                symbolName: item.kind.symbolName,
                destination: .observation(item),
                group: .observations
            ))
        }

        for item in input.metrics where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "metric-\(item.id.uuidString)",
                title: item.displayName,
                subtitle: item.valueDescription,
                date: item.date,
                symbolName: item.kind.symbolName,
                destination: .metric(item),
                group: .measurements
            ))
        }

        for item in input.vaccinations where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "vaccination-\(item.id.uuidString)",
                title: item.displayName,
                subtitle: item.summaryLine,
                date: item.date,
                symbolName: "syringe",
                destination: .vaccination(item),
                group: .vaccinations
            ))
        }

        for item in input.procedures where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "procedure-\(item.id.uuidString)",
                title: item.displayName,
                subtitle: item.summaryLine,
                date: item.date,
                symbolName: item.kind.symbolName,
                destination: .procedure(item),
                group: .procedures
            ))
        }

        for item in input.notes where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "note-\(item.id.uuidString)",
                title: item.displayTitle,
                subtitle: item.excerpt,
                date: item.date,
                symbolName: "note.text",
                destination: .note(item),
                group: .notes
            ))
        }

        for item in input.questions where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "question-\(item.id.uuidString)",
                title: item.text,
                subtitle: item.status.displayName,
                date: item.createdAt,
                symbolName: "questionmark.bubble",
                destination: .question(item),
                group: .questions
            ))
        }

        for item in input.documents where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "document-\(item.id.uuidString)",
                title: item.displayTitle,
                subtitle: [item.category.displayName, item.linkSummary]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · "),
                date: item.documentDate,
                symbolName: item.category.symbolName,
                destination: .document(item),
                group: .documents
            ))
        }

        for item in input.doctors where item.searchableText.matchesAllTokens(of: query) {
            results.append(SearchResult(
                id: "doctor-\(item.id.uuidString)",
                title: item.displayName,
                subtitle: item.subtitleLine,
                date: nil,
                symbolName: "person.text.rectangle",
                destination: .doctor(item),
                group: .providers
            ))
        }

        // The profile is reached through its own searchable children as well as
        // its own fields, so an allergy to penicillin is findable by name.
        if let profile = input.profile {
            let matchesProfile = profile.searchableText.matchesAllTokens(of: query)
            let matchingAllergies = profile.allergies.filter { $0.searchableText.matchesAllTokens(of: query) }
            let matchingHistory = profile.historyItems.filter { $0.searchableText.matchesAllTokens(of: query) }
            let matchingContacts = profile.emergencyContacts.filter { $0.searchableText.matchesAllTokens(of: query) }

            for allergy in matchingAllergies {
                results.append(SearchResult(
                    id: "allergy-\(allergy.id.uuidString)",
                    title: "Allergy: \(allergy.displayName)",
                    subtitle: allergy.summaryLine,
                    date: nil,
                    symbolName: "exclamationmark.triangle",
                    destination: .profile,
                    group: .profile
                ))
            }

            for item in matchingHistory {
                results.append(SearchResult(
                    id: "history-\(item.id.uuidString)",
                    title: "\(item.kind.displayName): \(item.displayName)",
                    subtitle: item.summaryLine,
                    date: item.date,
                    symbolName: item.kind.symbolName,
                    destination: .profile,
                    group: .profile
                ))
            }

            for contact in matchingContacts {
                results.append(SearchResult(
                    id: "contact-\(contact.id.uuidString)",
                    title: "Contact: \(contact.displayName)",
                    subtitle: contact.summaryLine,
                    date: nil,
                    symbolName: "person.crop.circle",
                    destination: .profile,
                    group: .profile
                ))
            }

            if matchesProfile, matchingAllergies.isEmpty, matchingHistory.isEmpty, matchingContacts.isEmpty {
                results.append(SearchResult(
                    id: "profile",
                    title: "Health profile",
                    subtitle: "Matches your profile details",
                    date: nil,
                    symbolName: "person.text.rectangle",
                    destination: .profile,
                    group: .profile
                ))
            }
        }

        return results
    }

    /// Groups results for display, newest first within each group.
    static func grouped(_ results: [SearchResult]) -> [(group: SearchGroup, results: [SearchResult])] {
        let byGroup = Dictionary(grouping: results, by: \.group)
        return byGroup.keys.sorted().map { group in
            let sorted = (byGroup[group] ?? []).sorted { lhs, rhs in
                switch (lhs.date, rhs.date) {
                case let (.some(left), .some(right)): return left > right
                case (.some, .none): return true
                case (.none, .some): return false
                case (.none, .none): return lhs.title < rhs.title
                }
            }
            return (group, sorted)
        }
    }
}

/// Everything search reads. Mirrors `TimelineInput`: views pass their `@Query`
/// results straight in.
struct SearchInput {
    var medications: [Medication] = []
    var appointments: [Appointment] = []
    var labResults: [LabResult] = []
    var observations: [HealthObservation] = []
    var metrics: [MetricEntry] = []
    var vaccinations: [Vaccination] = []
    var procedures: [MedicalProcedure] = []
    var documents: [HealthDocument] = []
    var notes: [HealthNote] = []
    var doctors: [Doctor] = []
    var questions: [DoctorQuestion] = []
    var profile: HealthProfile?
}
