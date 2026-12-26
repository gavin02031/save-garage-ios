import SwiftUI

/// Save Garage / savegarage.dev night palette (ui/tokens.css): Vice City at blue hour.
enum LeonidaPalette {
    static let night950 = Color(red: 0.020, green: 0.020, blue: 0.027)   // #050507
    static let night900 = Color(red: 0.039, green: 0.039, blue: 0.055)   // #0a0a0e
    static let night850 = Color(red: 0.075, green: 0.075, blue: 0.098)   // #131319
    static let night800 = Color(red: 0.106, green: 0.106, blue: 0.137)   // #1b1b23
    static let magenta = Color(red: 0.980, green: 0.157, blue: 0.537)    // #fa2889
    static let coral = Color(red: 0.992, green: 0.365, blue: 0.384)      // #fd5d62
    static let tangerine = Color(red: 1.000, green: 0.580, blue: 0.235)  // #ff943c
    static let flamingo = Color(red: 1.000, green: 0.576, blue: 0.737)   // #ff93bc
    static let orchid = Color(red: 0.780, green: 0.592, blue: 0.992)     // #c797fd
    static let lagoon = Color(red: 0.275, green: 0.871, blue: 0.839)     // #46ded6
    static let cash = Color(red: 0.420, green: 0.894, blue: 0.612)       // #6be49c
    static let shell = Color(red: 0.973, green: 0.941, blue: 0.910)      // #f8f0e8
    static let haze = Color(red: 0.769, green: 0.757, blue: 0.847)       // #c4c1d8
    static let smoke = Color(red: 0.635, green: 0.624, blue: 0.733)      // #a29fbb
    static let gold = Color(red: 0.984, green: 0.824, blue: 0.420)       // #fbd26b

    static let sunset = LinearGradient(
        colors: [magenta, coral, tangerine],
        startPoint: .leading,
        endPoint: .trailing
    )
    static let dusk = LinearGradient(
        colors: [
            Color(red: 0.086, green: 0.071, blue: 0.239),
            Color(red: 0.200, green: 0.094, blue: 0.353),
            Color(red: 0.490, green: 0.145, blue: 0.412),
            Color(red: 0.839, green: 0.247, blue: 0.420)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

struct LeonidaBackground: View {
    var body: some View {
        ZStack {
            LeonidaPalette.night900.ignoresSafeArea()
            LeonidaPalette.dusk.opacity(0.28).ignoresSafeArea()
            Circle()
                .fill(LeonidaPalette.magenta.opacity(0.22))
                .frame(width: 280, height: 280)
                .blur(radius: 90)
                .offset(x: 150, y: -300)
            Circle()
                .fill(LeonidaPalette.lagoon.opacity(0.12))
                .frame(width: 240, height: 240)
                .blur(radius: 90)
                .offset(x: -150, y: 260)
        }
    }
}

struct GlassPanel<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .saveGarageGlass(cornerRadius: 25)
    }
}

struct GlassButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(prominent ? Color(red: 0.161, green: 0.031, blue: 0.102) : LeonidaPalette.shell)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background {
                if prominent {
                    // Clip the sunset fill to the same rounded shape as the glass rim,
                    // otherwise the gradient's square corners peek past the border.
                    LeonidaPalette.sunset
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                } else {
                    Color.clear
                }
            }
            .saveGarageGlass(cornerRadius: 18)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

extension View {
    /// Liquid Glass on the iOS 26 SDK, with a blurred material, specular rim and Leonida tint on Xcode 16 / earlier iOS.
    @ViewBuilder
    func saveGarageGlass(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay { glassRim(shape) }
                .glassEffect(.regular, in: shape)
        } else {
            saveGarageGlassFallback(shape)
        }
        #else
        saveGarageGlassFallback(shape)
        #endif
    }

    @ViewBuilder
    private func saveGarageGlassFallback(_ shape: RoundedRectangle) -> some View {
        self
            .background(.ultraThinMaterial, in: shape)
            .background(LeonidaPalette.night850.opacity(0.28), in: shape)
            .overlay { glassRim(shape) }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [.white.opacity(0.34), LeonidaPalette.flamingo.opacity(0.10), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 1.5)
                    .padding(.horizontal, 16)
                    .padding(.top, 1)
                    .allowsHitTesting(false)
            }
    }

    private func glassRim(_ shape: RoundedRectangle) -> some View {
        shape.stroke(
            LinearGradient(
                colors: [
                    .white.opacity(0.42),
                    LeonidaPalette.magenta.opacity(0.22),
                    LeonidaPalette.coral.opacity(0.16),
                    .white.opacity(0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: 1
        )
    }
}
