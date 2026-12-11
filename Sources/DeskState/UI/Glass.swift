import AppKit
import SwiftUI

// Liquid Glass on macOS 26 and later, translucent materials before that. Glass is for what floats
// over a page (buttons, bars, messages); the page itself is made of cards, see `card()`.

extension View {
    /// A glass surface behind the view, clipped to `shape`.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.stroke(.white.opacity(0.15), lineWidth: 0.5))
        }
    }
}

/// Every button of the panel that isn't a row. They all darken under the pointer, and more when pressed.
struct PanelButtonStyle: ButtonStyle {
    enum Kind {
        /// The one thing a page or a workspace is about: solid, because tinted glass takes its
        /// brightness from what is behind it, and can end up as pale as its label.
        case prominent(Color)
        case glass
        /// Glass around a lone symbol.
        case round
    }

    var kind: Kind = .glass

    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(configuration: configuration, kind: kind)
    }

    private struct ButtonBody: View {
        let configuration: Configuration
        let kind: Kind

        @State private var isHovering = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize

        private var isHighlighted: Bool { isHovering && isEnabled }

        private var height: CGFloat {
            switch controlSize {
            case .mini, .small: 22
            case .large, .extraLarge: 34
            default: 28
            }
        }

        private var padding: CGFloat {
            if case .round = kind { return 0 }
            return controlSize == .small ? 10 : Theme.Space.m
        }

        var body: some View {
            let shape = Capsule()
            configuration.label
                .font(controlSize == .small ? Theme.Text.detail : Theme.Text.button)
                .padding(.horizontal, padding)
                .frame(minWidth: height, minHeight: height)
                .modifier(Surface(kind: kind, shape: shape, isHighlighted: isHighlighted, isPressed: configuration.isPressed))
                .contentShape(shape)
                .contentShape(.focusEffect, shape)
                .opacity(isEnabled ? 1 : 0.45)
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }
    }

    private struct Surface: ViewModifier {
        let kind: Kind
        let shape: Capsule
        let isHighlighted: Bool
        let isPressed: Bool

        func body(content: Content) -> some View {
            if case let .prominent(color) = kind {
                content
                    .foregroundStyle(Color(nsColor: .alternateSelectedControlTextColor))
                    .background {
                        shape.fill(color)
                        // A little black deepens the accent, so white text reads on it.
                        shape.fill(.black.opacity(isPressed ? 0.5 : isHighlighted ? 0.4 : 0.22))
                    }
            } else {
                content
                    .foregroundStyle(.primary)
                    .glassSurface(in: shape)
                    // Over the glass, which would wash it out from behind.
                    .overlay {
                        shape
                            .fill(Color.primary.opacity(isPressed ? 0.22 : isHighlighted ? 0.13 : 0))
                            .strokeBorder(Color.primary.opacity(isHighlighted ? 0.35 : 0.1), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
            }
        }
    }
}

extension ButtonStyle where Self == PanelButtonStyle {
    static var panelProminent: Self { Self(kind: .prominent(.accentColor)) }
    static var panelGlass: Self { Self() }
    static var panelRound: Self { Self(kind: .round) }
}

/// The translucent background of the panel when it opens as a window, to match the menu bar's.
struct WindowGlass: View {
    var body: some View {
        // The tint keeps text readable over a wallpaper of the opposite brightness.
        BehindWindowBlur()
            .overlay(Color(nsColor: .windowBackgroundColor).opacity(0.85))
            .ignoresSafeArea()
    }
}

private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
