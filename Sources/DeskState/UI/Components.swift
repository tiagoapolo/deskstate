import SwiftUI

/// Small uppercase heading above a grouped section, as in iOS Settings.
struct SectionLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An inset grouped list section on a glass card.
struct GlassSection<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(4)
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct RowDivider: View {
    var inset: CGFloat = 46

    var body: some View {
        Divider()
            .opacity(0.6)
            .padding(.leading, inset)
            .padding(.trailing, 8)
    }
}

/// A full-width list row with a soft highlight on hover and press.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }

    private struct RowBody: View {
        let configuration: Configuration
        @State private var isHovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(.primary.opacity(highlight))
                )
                .opacity(isEnabled ? 1 : 0.45)
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }

        private var highlight: Double {
            if configuration.isPressed { return 0.12 }
            return isHovering && isEnabled ? 0.07 : 0
        }
    }
}

/// An icon, a title, an optional subtitle; does something when clicked.
struct ActionRow: View {
    let title: String
    var subtitle: String?
    let symbol: String
    let color: Color
    var showsChevron = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                IconTile(symbol: symbol, color: color, size: 28)
                RowText(title: title, subtitle: subtitle)
                Spacer(minLength: 4)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(RowButtonStyle())
    }
}

/// An icon, a title, an optional subtitle and a switch.
struct ToggleRow: View {
    let title: String
    var subtitle: String?
    let symbol: String
    let color: Color
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol, color: color, size: 28)
            RowText(title: title, subtitle: subtitle)
            Spacer(minLength: 4)
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .onTapGesture { isOn.toggle() }
    }
}

struct RowText: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Top bar of a pushed page: a round glass back button and a centered title.
struct NavBar: View {
    let title: String
    let back: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 44)
            HStack {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 20, height: 20)
                }
                .glassButtonStyle()
                .buttonBorderShape(.circle)
                .keyboardShortcut(.cancelAction)
                .help("Back")
                Spacer()
            }
        }
    }
}

struct StatusToast: View {
    let status: AppModel.Status

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: status.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(status.isError ? .orange : .green)
            Text(status.text)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .glassSurface(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
