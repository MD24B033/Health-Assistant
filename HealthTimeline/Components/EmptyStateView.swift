import SwiftUI

/// The app's empty state.
///
/// Every list has one, and each one says what the section is *for* and offers
/// the action that fills it — a blank screen with a grey icon tells the user
/// nothing. Built on `ContentUnavailableView` so it inherits the platform's
/// layout, centring and Dynamic Type behaviour.
struct EmptyStateView: View {
    let title: String
    let message: String
    let systemImage: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

/// A compact empty state for use *inside* a card on the dashboard, where a
/// full-screen `ContentUnavailableView` would be far too large.
struct InlineEmptyState: View {
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Shown when a search returns nothing.
struct NoSearchResultsView: View {
    let query: String

    var body: some View {
        ContentUnavailableView.search(text: query)
    }
}

/// Copy for every empty state in the app, in one place.
///
/// Centralized so the wording stays consistent and so each one is easy to
/// review as *writing* rather than as something buried in a view.
enum EmptyStateCopy {
    static let medications = (
        title: "No medications yet",
        message: "Add your first medication to begin building your medication history. Stopped medications are kept, so you will always be able to see what you have taken and when.",
        systemImage: "pills"
    )

    static let supplements = (
        title: "No supplements yet",
        message: "Record the supplements you take so they appear alongside your medications and on your timeline.",
        systemImage: "leaf"
    )

    static let timeline = (
        title: "Your timeline is empty",
        message: "As you record medications, appointments, results and observations, they appear here in order — so you can see what happened, and when.",
        systemImage: "list.bullet.indent"
    )

    static let appointments = (
        title: "No appointments yet",
        message: "Record a visit to keep what was said, what was ordered and what changed — and to see it in the context of the rest of your history.",
        systemImage: "stethoscope"
    )

    static let observations = (
        title: "Nothing logged yet",
        message: "Log a symptom or an observation in a few seconds. Only a description and a date are required.",
        systemImage: "waveform.path.ecg"
    )

    static let labResults = (
        title: "No lab results yet",
        message: "Add a result to start a series. Once you have two or more of the same test, you will see how it has changed over time.",
        systemImage: "testtube.2"
    )

    static let metrics = (
        title: "No measurements yet",
        message: "Record a weight, a blood pressure or any measurement you want to follow. Each one builds a chart over time.",
        systemImage: "chart.xyaxis.line"
    )

    static let vaccinations = (
        title: "No vaccinations yet",
        message: "Record each dose you have had, with its certificate, so your vaccination history is in one place.",
        systemImage: "syringe"
    )

    static let procedures = (
        title: "No procedures or hospital stays",
        message: "Record a procedure or a hospital stay, with its findings and follow-up, to keep it in your history.",
        systemImage: "stethoscope"
    )

    static let documents = (
        title: "No documents yet",
        message: "Add reports, prescriptions, letters and certificates. Link each one to the appointment or result it belongs to so it is never just a loose file.",
        systemImage: "folder"
    )

    static let doctors = (
        title: "No providers yet",
        message: "Add a doctor or clinic to see their appointments, what they prescribed and the paperwork they produced, all in one place.",
        systemImage: "person.text.rectangle"
    )

    static let questions = (
        title: "No questions yet",
        message: "Write down what you want to ask before your next appointment, then mark each one answered afterwards.",
        systemImage: "questionmark.bubble"
    )

    static let notes = (
        title: "No notes yet",
        message: "Keep a health journal, recovery notes, or anything you want to remember to mention.",
        systemImage: "note.text"
    )

    static let profileAllergies = (
        title: "No allergies recorded",
        message: "Recording your allergies — especially to medications — makes them available at a glance when it matters.",
        systemImage: "exclamationmark.triangle"
    )
}
