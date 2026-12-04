import SwiftUI

/// Spacing scale.
///
/// Fixed points rather than scaled values: Dynamic Type grows the *text*, and
/// letting the gaps grow with it as well is what makes large-text layouts fall
/// apart. The generous baseline is the "calm, spacious" half of the brief.
enum AppSpacing {
    static let tiny: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let regular: CGFloat = 16
    static let large: CGFloat = 24
    static let extraLarge: CGFloat = 32

    /// Standard inset for cards and sections.
    static let cardPadding: CGFloat = 16
    /// Leading inset that lines content up with a 28pt icon column.
    static let iconColumn: CGFloat = 28
}

enum AppRadius {
    static let card: CGFloat = 14
    static let small: CGFloat = 8
}

/// A grouped container with a quiet header.
///
/// Used instead of `Section` in scroll views so Home and the detail screens get
/// card grouping without a `List`'s row chrome. The header is an uppercase
/// caption — the native "quiet section label" idiom, which keeps the dashboard
/// calm rather than colourful.
struct SectionCard<Content: View>: View {
    let title: String?
    var footnote: String?
    var accessory: AnyView?
    @ViewBuilder var content: Content

    init(
        title: String? = nil,
        footnote: String? = nil,
        accessory: AnyView? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.footnote = footnote
        self.accessory = accessory
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            if title != nil || accessory != nil {
                HStack(alignment: .firstTextBaseline) {
                    if let title {
                        Text(title.uppercased())
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .tracking(0.5)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: AppSpacing.small)
                    if let accessory {
                        accessory
                    }
                }
                .padding(.horizontal, AppSpacing.tiny)
            }

            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(AppSpacing.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )

            if let footnote {
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, AppSpacing.tiny)
            }
        }
    }
}

/// Thin separator for use between rows inside a `SectionCard`.
struct CardDivider: View {
    var body: some View {
        Divider()
            .padding(.vertical, AppSpacing.small)
    }
}

/// A small coloured pill, for statuses and flags.
struct StatusBadge: View {
    let text: String
    var tint: Color = .secondary
    var systemImage: String?

    var body: some View {
        HStack(spacing: AppSpacing.tiny) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2)
            }
            Text(text)
                .font(.caption.weight(.medium))
        }
        .padding(.horizontal, AppSpacing.small)
        .padding(.vertical, 3)
        .background(tint.opacity(0.14), in: Capsule())
        .foregroundStyle(tint == .secondary ? Color.secondary : tint)
        // One element to VoiceOver, so a badge is not read as separate
        // image and text nodes.
        .accessibilityElement(children: .combine)
    }
}

/// A label / value pair, the workhorse of every detail screen.
///
/// Switches from a side-by-side row to a stacked one at accessibility text
/// sizes, which is the difference between a readable detail page and two
/// columns of three-character-wide text.
struct LabeledValueRow: View {
    let label: String
    let value: String
    var valueIsMultiline: Bool = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize || valueIsMultiline {
            VStack(alignment: .leading, spacing: AppSpacing.tiny) {
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.body)
                    .textSelection(.enabled)
            }
            .padding(.vertical, AppSpacing.tiny)
            .accessibilityElement(children: .combine)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.regular) {
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: AppSpacing.small)
                Text(value)
                    .font(.body)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
            .padding(.vertical, AppSpacing.tiny)
            .accessibilityElement(children: .combine)
        }
    }
}

/// A label / value pair that is omitted entirely when the value is blank.
///
/// Detail screens use this throughout: a health record with empty rows reads
/// as incomplete, and padding it with "Not recorded" everywhere is noise.
struct OptionalValueRow: View {
    let label: String
    let value: String?
    var valueIsMultiline: Bool = false

    var body: some View {
        if let value, !value.trimmed.isEmpty {
            LabeledValueRow(label: label, value: value, valueIsMultiline: valueIsMultiline)
        }
    }
}

/// Leading icon in a tinted rounded square. Used in list rows and on the
/// timeline so each kind of record is recognisable at a glance.
struct RecordIcon: View {
    let systemName: String
    var tint: Color = .accentColor
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A row with an icon, a title, an optional subtitle and an optional trailing
/// value. The shape most lists in the app use.
struct RecordRow: View {
    let systemImage: String
    var tint: Color = .accentColor
    let title: String
    var subtitle: String?
    var trailing: String?
    var badge: String?
    var badgeTint: Color = .secondary

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            if !dynamicTypeSize.isAccessibilitySize {
                RecordIcon(systemName: systemImage, tint: tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)

                if let subtitle, !subtitle.trimmed.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let badge {
                    StatusBadge(text: badge, tint: badgeTint)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let trailing, !trailing.isEmpty {
                Text(trailing)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, AppSpacing.tiny)
        .contentShape(Rectangle())
    }
}

/// Count chip used by Home and the Health hub.
struct CountPill: View {
    let count: Int
    let label: String
    let systemImage: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: AppSpacing.small) {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(tint)
            Text("\(count)")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(count) \(label)")
    }
}
