import SwiftUI

enum LeonidaPalette {
    static let midnight = Color(red: 0.075, green: 0.055, blue: 0.16)
    static let violet = Color(red: 0.34, green: 0.20, blue: 0.54)
    static let hotPink = Color(red: 1.0, green: 0.24, blue: 0.60)
    static let sunset = Color(red: 1.0, green: 0.43, blue: 0.43)
    static let peach = Color(red: 1.0, green: 0.68, blue: 0.62)
    static let aqua = Color(red: 0.35, green: 0.85, blue: 0.84)

    static let gradient = LinearGradient(
        colors: [hotPink, sunset, violet, midnight],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct LeonidaBackground: View {
    var body: some View {
        ZStack {
            LeonidaPalette.midnight.ignoresSafeArea()
            LeonidaPalette.gradient
                .opacity(0.30)
                .ignoresSafeArea()
            Circle()
                .fill(LeonidaPalette.hotPink.opacity(0.24))
                .frame(width: 280, height: 280)
                .blur(radius: 90)
                .offset(x: 150, y: -300)
            Circle()
                .fill(LeonidaPalette.aqua.opacity(0.13))
                .frame(width: 240, height: 240)
                .blur(radius: 90)
                .offset(x: -150, y: 260)
        }
    }
}

struct GlassPanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(18)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 25, style: .continuous)
                    .stroke(.white.opacity(0.13), lineWidth: 1)
            }
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
    }
}
