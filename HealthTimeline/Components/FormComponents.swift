import SwiftUI

/// A numeric field backed by an optional `Double`.
///
/// Health forms are full of numbers that may legitimately be absent — a dose
/// with no amount, a one-sided reference range. `TextField(value:format:)`
/// cannot express "empty means nil", so this keeps the typed text as the source
/// of truth while editing and writes `nil` the moment the field is cleared. The
/// user's keystrokes are never reformatted underneath them.
struct DecimalField: View {
    let title: String
    @Binding var value: Double?
    var unit: String?
    var prompt: String?

    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            TextField(title, text: $text, prompt: prompt.map(Text.init))
                .keyboardType(.decimalPad)
                .focused($isFocused)
                .onChange(of: text) { _, newValue in
                    commit(newValue)
                }
                .onAppear {
                    // Only seed from the model when not editing, so an
                    // in-progress "5." is not rewritten to "5".
                    if !isFocused { text = Self.display(value) }
                }
                .onChange(of: value) { _, newValue in
                    if !isFocused { text = Self.display(newValue) }
                }

            if let unit, !unit.isEmpty {
                Text(unit)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Unit: \(unit)")
            }
        }
    }

    private func commit(_ raw: String) {
        let cleaned = raw.trimmed.replacingOccurrences(of: ",", with: ".")
        if cleaned.isEmpty {
            value = nil
        } else if let parsed = Double(cleaned) {
            value = parsed
        }
        // An unparseable intermediate state such as "5." leaves the previous
        // value alone rather than destroying it.
    }

    private static func display(_ value: Double?) -> String {
        guard let value else { return "" }
        return Formatters.decimal(value, fractionDigits: 3)
    }
}

/// An integer field backed by an optional `Int`, same contract as
/// `DecimalField`.
struct IntegerField: View {
    let title: String
    @Binding var value: Int?
    var unit: String?

    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack {
            TextField(title, text: $text)
                .keyboardType(.numberPad)
                .focused($isFocused)
                .onChange(of: text) { _, newValue in
                    let digits = newValue.filter(\.isNumber)
                    if digits != newValue { text = digits }
                    value = digits.isEmpty ? nil : Int(digits)
                }
                .onAppear {
                    if !isFocused { text = value.map(String.init) ?? "" }
                }

            if let unit, !unit.isEmpty {
                Text(unit).foregroundStyle(.secondary)
            }
        }
    }
}

/// A date that may be absent: a toggle that reveals a picker.
///
/// Used for end dates, follow-ups and next doses. Clearing the toggle sets the
/// date to `nil` rather than to a sentinel date, so "not recorded" and "today"
/// are never confused.
struct OptionalDateRow: View {
    let title: String
    @Binding var date: Date?
    var defaultDate: Date = Date()
    var displayedComponents: DatePickerComponents = .date
    /// Shown under the toggle when no date is set.
    var hint: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.tiny) {
            Toggle(title, isOn: Binding(
                get: { date != nil },
                set: { isOn in date = isOn ? (date ?? defaultDate) : nil }
            ))

            if let date = Binding($date) {
                DatePicker(
                    title,
                    selection: date,
                    displayedComponents: displayedComponents
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let hint {
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Picker over any `HealthEnum`.
struct EnumPicker<T: HealthEnum>: View {
    let title: String
    @Binding var selection: T

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(Array(T.allCases)) { option in
                Text(option.displayName).tag(option)
            }
        }
    }
}

/// Picker over an optional `HealthEnum`, with a "Not recorded" choice.
struct OptionalEnumPicker<T: HealthEnum>: View {
    let title: String
    @Binding var selection: T?
    var noneLabel: String = "Not recorded"

    var body: some View {
        Picker(title, selection: $selection) {
            Text(noneLabel).tag(T?.none)
            ForEach(Array(T.allCases)) { option in
                Text(option.displayName).tag(T?.some(option))
            }
        }
    }
}

/// Multi-line text entry with a label above it, for notes fields.
struct NotesField: View {
    let title: String
    @Binding var text: String
    var prompt: String?
    var minHeight: CGFloat = 80

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.tiny) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            TextField(
                title,
                text: $text,
                prompt: prompt.map(Text.init),
                axis: .vertical
            )
            .lineLimit(3...12)
            .frame(minHeight: minHeight, alignment: .topLeading)
            .accessibilityLabel(title)
        }
    }
}

/// Inline validation summary at the top of a form.
///
/// Shown only after the user has attempted to save, so a form does not shout
/// at someone who has simply not finished typing yet.
struct ValidationBanner: View {
    let issues: [ValidationIssue]

    var body: some View {
        if !issues.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.small) {
                ForEach(issues) { issue in
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.small) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                        Text(issue.message)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppSpacing.medium)
            .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(issues.count) \(Formatters.pluralize(issues.count, "problem")) to fix")
        }
    }
}

/// Segmented severity control with its colour coding.
struct SeverityPicker: View {
    @Binding var severity: Severity?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            Text("Severity")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: AppSpacing.small) {
                ForEach(Array(Severity.allCases)) { option in
                    Button {
                        // Tapping the current value clears it: severity is
                        // optional and there must be a way back to "not
                        // recorded".
                        severity = (severity == option) ? nil : option
                    } label: {
                        Text(option.displayName)
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, AppSpacing.medium)
                            .padding(.vertical, AppSpacing.small)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                                    .fill(severity == option
                                          ? option.tint.opacity(0.22)
                                          : Color(.tertiarySystemFill))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                                    .strokeBorder(severity == option ? option.tint : .clear, lineWidth: 1.5)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.displayName)
                    .accessibilityAddTraits(severity == option ? [.isSelected, .isButton] : .isButton)
                }
            }
        }
    }
}

/// Reusable "which provider?" picker, with a "None" option.
struct DoctorPicker: View {
    let title: String
    let doctors: [Doctor]
    @Binding var selection: Doctor?

    var body: some View {
        if doctors.isEmpty {
            LabeledContent(title) {
                Text("No providers added")
                    .foregroundStyle(.secondary)
            }
        } else {
            Picker(title, selection: Binding(
                get: { selection?.id },
                set: { newID in
                    selection = doctors.first(where: { $0.id == newID })
                }
            )) {
                Text("None").tag(UUID?.none)
                ForEach(doctors) { doctor in
                    Text(doctor.displayName).tag(UUID?.some(doctor.id))
                }
            }
        }
    }
}

/// A destructive confirmation that requires reading, used for Delete All.
struct TypedConfirmationField: View {
    let phrase: String
    @Binding var entered: String

    var isConfirmed: Bool {
        entered.trimmed.caseInsensitiveCompare(phrase) == .orderedSame
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            Text("Type **\(phrase)** to confirm.")
                .font(.subheadline)
            TextField(phrase, text: $entered)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Type \(phrase) to confirm")
        }
    }
}
