import SwiftUI

// MARK: - Page

/// A page of the panel: a bar at the top, content that scrolls, and at the bottom the current
/// message and the page's own buttons.
struct Page<Bar: View, Content: View, Footer: View>: View {
    let model: AppModel
    /// Off for pages that center what they show, such as an empty state.
    var scrolls = true
    @ViewBuilder var bar: Bar
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            bar
                .padding(.horizontal, Theme.Space.m)
                .padding(.top, Theme.Space.m)

            page
                .frame(maxHeight: .infinity)

            VStack(spacing: Theme.Space.s) {
                if let status = model.status {
                    StatusMessage(status: status)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                }
                footer
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.bottom, Theme.Space.m)
        }
        .animation(.smooth(duration: 0.25), value: model.status)
    }

    @ViewBuilder
    private var page: some View {
        if scrolls {
            ScrollView {
                content
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.vertical, Self.fade)
            }
            .scrollBounceBehavior(.basedOnSize)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Self.fade)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Self.fade)
                }
            }
        } else {
            content
                .padding(.horizontal, Theme.Space.m)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Scrolled content fades out over this distance at the top and bottom.
    private static var fade: CGFloat { Theme.Space.m }
}

extension Page where Footer == EmptyView {
    init(model: AppModel, @ViewBuilder bar: () -> Bar, @ViewBuilder content: () -> Content) {
        self.init(model: model, bar: bar, content: content, footer: { EmptyView() })
    }
}

/// Top bar of a pushed page: a round glass back button and a centered title.
struct NavBar: View {
    let title: String
    /// Whether Escape goes back. Off while a field on the page wants the key.
    var escapeGoesBack = true
    let back: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(Theme.Text.heading)
                .lineLimit(1)
                .padding(.horizontal, 44)
                .accessibilityAddTraits(.isHeader)
            HStack {
                CircleButton(symbol: "chevron.left", label: "Back", action: back)
                    .keyboardShortcut(escapeGoesBack ? .cancelAction : nil)
                Spacer()
            }
        }
    }
}

/// A round glass button with only a symbol.
struct CircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Theme.Text.button)
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.panelRound)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The result of the last action. VoiceOver reads it out from `PanelView`.
struct StatusMessage: View {
    let status: AppModel.Status

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Image(systemName: status.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(status.isError ? Theme.warning : Theme.good)
                .accessibilityHidden(true)
            Text(status.text)
                .font(Theme.Text.support)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, 10)
        .glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }
}

// MARK: - Sections

extension View {
    /// The surface that groups things on a page.
    func card() -> some View {
        background {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.card)
                .strokeBorder(Theme.cardEdge, lineWidth: 1)
        }
    }
}

/// A card of rows, with an optional heading above it and an explanation below.
struct CardSection<Content: View>: View {
    var title: String?
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(Theme.Text.row)
                    .foregroundStyle(Theme.support)
                    .padding(.leading, Theme.Space.m)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) { content }
                .padding(Theme.Space.xs)
                .card()
            if let footer {
                Text(footer)
                    .font(Theme.Text.support)
                    .foregroundStyle(Theme.support)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.Space.m)
            }
        }
    }
}

struct RowDivider: View {
    /// Lines up with the row's text.
    var inset: CGFloat = 42

    var body: some View {
        Divider()
            .opacity(0.6)
            .padding(.leading, inset)
            .padding(.trailing, Theme.Space.s)
    }
}

// MARK: - Rows

/// The soft highlight of a row under the pointer.
struct RowHighlight: View {
    let isHovering: Bool
    var isPressed = false

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
            .fill(.primary.opacity(isPressed ? 0.12 : isHovering ? 0.06 : 0))
            .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}

private struct RowLayout: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .contentShape(Rectangle())
            .contentShape(.focusEffect, RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
    }
}

/// A full-width row that does something when clicked.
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
                .modifier(RowLayout())
                .background(RowHighlight(isHovering: isHovering && isEnabled, isPressed: configuration.isPressed))
                .opacity(isEnabled ? 1 : 0.45)
                .onHover { isHovering = $0 }
        }
    }
}

/// A row's symbol. It has a colour only to say something is right or wrong.
struct RowSymbol: View {
    let name: String
    var color: Color?

    var body: some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(color ?? Theme.support)
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }
}

struct RowText: View {
    let title: String
    var subtitle: String?
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(Theme.Text.row)
                .foregroundStyle(color)
                .lineLimit(2)
            if let subtitle {
                Text(subtitle)
                    .font(Theme.Text.detail)
                    .foregroundStyle(Theme.support)
                    .lineLimit(2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A symbol, a title, an optional subtitle; does something when clicked.
struct ActionRow<Trailing: View>: View {
    /// What the mark at the end of the row promises.
    enum Destination {
        /// It happens here.
        case none
        /// Another page of the panel.
        case page
        /// Another app or window.
        case outside
    }

    let title: String
    var subtitle: String?
    let symbol: String
    /// For the symbol, when it says something is right or wrong.
    var symbolColor: Color?
    /// For the title too, as in a row that deletes.
    var isDestructive = false
    var destination: Destination = .none
    @ViewBuilder var trailing: Trailing
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                RowSymbol(name: symbol, color: isDestructive ? Theme.danger : symbolColor)
                RowText(title: title, subtitle: subtitle, color: isDestructive ? Theme.danger : .primary)
                Spacer(minLength: Theme.Space.xs)
                trailing
                if destination != .none {
                    Image(systemName: destination == .page ? "chevron.right" : "arrow.up.forward")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.support)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(RowButtonStyle())
    }
}

extension ActionRow where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, symbol: String, symbolColor: Color? = nil,
         isDestructive: Bool = false, destination: Destination = .none, action: @escaping () -> Void) {
        self.init(title: title, subtitle: subtitle, symbol: symbol, symbolColor: symbolColor,
                  isDestructive: isDestructive, destination: destination, trailing: { EmptyView() }, action: action)
    }
}

/// A picture, a title, an optional subtitle and a switch. Clicking anywhere on it flips the switch.
struct SwitchRow<Leading: View>: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool
    /// Fades the picture and text while the switch is off.
    var fadesWhenOff = false
    @ViewBuilder var leading: Leading

    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 10) {
            Group {
                leading
                RowText(title: title, subtitle: subtitle)
            }
            .opacity(isEnabled ? (fadesWhenOff && !isOn ? 0.6 : 1) : 0.45)
            .accessibilityHidden(true)
            Spacer(minLength: Theme.Space.xs)
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .accessibilityHint(subtitle ?? "")
        }
        .modifier(RowLayout())
        .background(RowHighlight(isHovering: isHovering && isEnabled))
        .onHover { isHovering = $0 }
        .onTapGesture { isOn.toggle() }
        .animation(.easeOut(duration: 0.15), value: isOn)
    }
}

/// A switch with a symbol.
struct ToggleRow: View {
    let title: String
    var subtitle: String?
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        SwitchRow(title: title, subtitle: subtitle, isOn: $isOn) {
            RowSymbol(name: symbol)
        }
    }
}

/// Something to know, with nothing to click.
struct InfoRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 10) {
            RowSymbol(name: symbol)
            RowText(title: title, subtitle: detail)
            Spacer(minLength: 0)
        }
        .modifier(RowLayout())
        .accessibilityElement(children: .combine)
    }
}

/// Something that needs attention: what it is, and the button that settles it.
struct Banner: View {
    let symbol: String
    var symbolColor: Color?
    let title: String
    let detail: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RowSymbol(name: symbol, color: symbolColor)
            RowText(title: title, subtitle: detail)
            Spacer(minLength: Theme.Space.xs)
            Button(buttonTitle, action: action)
                .buttonStyle(.panelProminent)
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, 10)
        .card()
    }
}

/// The label of a button that spans the page.
struct WideLabel: View {
    let title: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol).accessibilityHidden(true)
            }
            Text(title)
        }
        .font(Theme.Text.button)
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 3)
    }
}
