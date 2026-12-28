import SwiftUI

enum Theme {
    static let ink = Color(red: 0.027, green: 0.031, blue: 0.055)
    static let mint = Color(red: 0.36, green: 1.0, blue: 0.78)
    static let aurora: [Color] = [
        mint,
        Color(red: 0.25, green: 0.62, blue: 1.0),
        Color(red: 0.55, green: 0.36, blue: 1.0),
        Color(red: 1.0, green: 0.36, blue: 0.72),
        Color(red: 1.0, green: 0.66, blue: 0.42),
    ]
}

extension Font {
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, weight: weight).width(.expanded)
    }
}

struct CardBackground: ViewModifier {
    var radius: CGFloat = 20
    var highlight: Color?

    func body(content: Content) -> some View {
        content
            .background(.white.opacity(0.06), in: .rect(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(highlight ?? .white.opacity(0.08), lineWidth: highlight == nil ? 1 : 1.5)
            }
    }
}

extension View {
    func card(radius: CGFloat = 20, highlight: Color? = nil) -> some View {
        modifier(CardBackground(radius: radius, highlight: highlight))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.mint
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isEnabled ? .black : .white.opacity(0.45))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isEnabled ? AnyShapeStyle(tint) : AnyShapeStyle(.white.opacity(0.1)), in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// Small rounded button. The padding is part of the label, so the whole shape is tappable.
struct PillButtonStyle: ButtonStyle {
    var isRound = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .fixedSize()
            .padding(.horizontal, isRound ? 0 : 14)
            .frame(minWidth: 44, minHeight: 44)
            .background(.white.opacity(0.1), in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Full-width text button for the quieter choice.
struct QuietButtonStyle: ButtonStyle {
    var color: Color = .white.opacity(0.8)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
