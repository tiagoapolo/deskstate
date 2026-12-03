import SwiftUI

// Liquid Glass on macOS 26 and later, translucent materials before that.

extension View {
    /// A glass surface behind the view, clipped to `shape`.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(macOS 26, *) {
            glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            background {
                shape.fill(.regularMaterial)
                if let tint { shape.fill(tint) }
            }
            .overlay(shape.stroke(.white.opacity(0.15), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func glassButtonStyle(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }
}

/// A rounded, gradient-filled symbol tile, like an iOS Settings icon.
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [color.opacity(0.75), color], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 0.5)
            )
    }
}

enum Palette {
    static let colors: [Color] = [.blue, .purple, .pink, .orange, .teal, .indigo, .mint, .cyan]

    /// A stable colour per workspace (UUID bytes, not hashValue, which changes every launch).
    static func color(for id: UUID) -> Color {
        colors[Int(id.uuid.0) % colors.count]
    }
}
