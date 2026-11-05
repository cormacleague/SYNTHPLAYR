import SwiftUI

enum Theme {
    static let ink = Color(red: 0.04, green: 0.04, blue: 0.06)
    static let panelTop = Color(red: 0.17, green: 0.17, blue: 0.19)
    static let panelBottom = Color(red: 0.09, green: 0.09, blue: 0.11)
    static let engraving = Color.white.opacity(0.6)
    static let readout = Color(red: 0.72, green: 0.95, blue: 0.82)
    static let labelFont = Font.system(size: 10, weight: .semibold, design: .monospaced)

    static func accent(_ profile: Profile) -> Color {
        switch profile {
        case .matriarch: Color(red: 1.0, green: 0.62, blue: 0.2)
        case .sirin: Color(red: 0.25, green: 0.8, blue: 1.0)
        case .software: Color.mint
        case .phase8: Color(red: 1.0, green: 0.3, blue: 0.62)
        }
    }
}

/// Lets neighboring glass shapes blend into each other, where Liquid Glass is available.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    func glassPanel() -> some View {
        glassSurface(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// The dark inset behind hardware-style displays.
    func recessed() -> some View {
        background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.65))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1))
        )
    }

    /// A glass button, or a standard bordered one on older compilers and systems.
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else {
            borderedButton(prominent: prominent)
        }
        #else
        borderedButton(prominent: prominent)
        #endif
    }

    @ViewBuilder
    private func borderedButton(prominent: Bool) -> some View {
        if prominent {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }

    /// Liquid Glass when built with the macOS 26 SDK and running on macOS 26.
    /// Older compilers and systems get a material, so the macOS 13 target still works.
    @ViewBuilder
    func glassSurface<S: Shape>(_ shape: S, tint: Color? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            glassEffect(Glass.regular.tint(tint), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
        }
        #else
        background(.ultraThinMaterial, in: shape)
        #endif
    }
}
