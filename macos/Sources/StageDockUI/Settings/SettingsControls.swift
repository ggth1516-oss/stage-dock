import StageDockCore
import SwiftUI

enum SettingsLayoutMetrics {
    static let contentWidth: CGFloat = 740
}

/// Centered scrollable Settings page matching macOS System Settings layout width and padding.
struct SettingsPageScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                content
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .frame(maxWidth: SettingsLayoutMetrics.contentWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

/// Pinned horizontal segmented sub-tab bar to eliminate long single-page scrolling.
struct SettingsSubTabHeader<Tab: Hashable & Identifiable, TitleProvider: View>: View {
    @Binding var selection: Tab
    let tabs: [Tab]
    @ViewBuilder let label: (Tab) -> TitleProvider

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selection) {
                ForEach(tabs) { tab in
                    label(tab).tag(tab)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: 540)
            .padding(.vertical, 10)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, alignment: .center)

            Divider()
        }
    }
}

/// Native-styled macOS grouped settings card without `Form.formStyle(.grouped)` row height compression bugs.
struct SettingsCardSection<Content: View>: View {
    let title: String?
    var trailingNote: String? = nil
    var footer: String? = nil
    @ViewBuilder let content: Content

    init(
        _ title: String? = nil,
        trailingNote: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.trailingNote = trailingNote
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    if let trailingNote {
                        Text(trailingNote)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 4)
            }

            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// Full-width clickable toggle row with optional `?` help tip for beginners.
struct SettingsToggleRow: View {
    let title: String
    var subtitle: String? = nil
    var helpKey: L10nKey? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Button {
                isOn.toggle()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.callout)
                        .foregroundStyle(.primary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let helpKey {
                HelpTipButton(helpKey)
            }

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

/// Two-column macOS Settings picker row with right-aligned control and optional `?` help tip.
struct SettingsPickerRow<SelectionValue: Hashable, Content: View>: View {
    let title: String
    var helpKey: L10nKey? = nil
    @Binding var selection: SelectionValue
    @ViewBuilder let options: Content

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.callout)
            if let helpKey {
                HelpTipButton(helpKey)
            }
            Spacer()
            Picker("", selection: $selection) {
                options
            }
            .labelsHidden()
            .frame(minWidth: 170, maxWidth: 280, alignment: .trailing)
        }
    }
}

/// Standard two-column macOS Settings slider row matching System Settings alignment.
struct SettingsSliderRow<T: BinaryFloatingPoint>: View where T.Stride: BinaryFloatingPoint {
    let title: String
    var helpKey: L10nKey? = nil
    @Binding var value: T
    let range: ClosedRange<T>
    var step: T.Stride = 1
    var defaultValue: T? = nil
    var format: (T) -> String

    @ObservedObject private var l10n = AppLocalization.shared

    private var snappedBinding: Binding<T> {
        Binding(
            get: { value },
            set: { newValue in
                let stepSize = T(step)
                guard stepSize > 0 else {
                    value = newValue
                    return
                }
                let snapped = range.lowerBound + ((newValue - range.lowerBound) / stepSize).rounded() * stepSize
                value = min(max(snapped, range.lowerBound), range.upperBound)
            }
        )
    }

    private var isModified: Bool {
        guard let defaultValue else { return false }
        return abs(Double(value) - Double(defaultValue)) > 0.005
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.callout)
                .lineLimit(2)

            if let helpKey {
                HelpTipButton(helpKey)
            }

            Spacer()

            HStack(spacing: 10) {
                Slider(value: snappedBinding, in: range)
                    .labelsHidden()
                    .frame(width: 200)

                Text(format(value))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 56, alignment: .trailing)

                if let defaultValue {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            value = defaultValue
                        }
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(isModified ? 1 : 0)
                    .disabled(!isModified)
                    .help(l10n.t(.restoreDefault))
                }
            }
        }
    }
}

/// Integer wrapper over `SettingsSliderRow<Double>` for millisecond/count sliders without duplicating layout.
struct SettingsIntSliderRow: View {
    let title: String
    var helpKey: L10nKey? = nil
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step: Int = 10
    var defaultValue: Int? = nil
    var format: (Int) -> String

    var body: some View {
        SettingsSliderRow(
            title: title,
            helpKey: helpKey,
            value: Binding(
                get: { Double(value) },
                set: { value = Int($0.rounded()) }
            ),
            range: Double(range.lowerBound)...Double(range.upperBound),
            step: Double(step),
            defaultValue: defaultValue.map { Double($0) }
        ) { raw in
            format(Int(raw.rounded()))
        }
    }
}
