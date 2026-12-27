import SwiftUI

enum HoverPalette {
    static func opacity(dark: Bool, increasedContrast: Bool) -> Double {
        if increasedContrast { return dark ? 0.15 : 0.11 }
        return dark ? 0.085 : 0.055
    }
}

struct InteractiveHoverState: Equatable {
    let isVisible: Bool
    let usesAnimatedTransition: Bool

    static func resolve(
        isHovering: Bool,
        explicitEnabled: Bool,
        environmentEnabled: Bool,
        reduceMotion: Bool
    ) -> InteractiveHoverState {
        InteractiveHoverState(
            isVisible: isHovering && explicitEnabled && environmentEnabled,
            usesAnimatedTransition: !reduceMotion
        )
    }
}

extension View {
    func interactiveHover(
        isEnabled: Bool = true,
        cornerRadius: CGFloat = 8
    ) -> some View {
        modifier(InteractiveHoverModifier(isEnabled: isEnabled, cornerRadius: cornerRadius))
    }
}

private struct InteractiveHoverModifier: ViewModifier {
    @Environment(\.isEnabled) private var environmentEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    @Environment(\.backgroundProminence) private var prominence
    @State private var isHovering = false

    let isEnabled: Bool
    let cornerRadius: CGFloat

    private var state: InteractiveHoverState {
        InteractiveHoverState.resolve(
            isHovering: isHovering,
            explicitEnabled: isEnabled,
            environmentEnabled: environmentEnabled && prominence != .increased,
            reduceMotion: reduceMotion
        )
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if state.isVisible {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.primary.opacity(HoverPalette.opacity(
                            dark: scheme == .dark, increasedContrast: contrast == .increased
                        )))
                        .padding(.horizontal, 1)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .animation(
                state.usesAnimatedTransition ? .easeOut(duration: 0.10) : nil,
                value: state.isVisible
            )
            .onHover { isHovering = $0 }
            .onDisappear { isHovering = false }
    }
}
