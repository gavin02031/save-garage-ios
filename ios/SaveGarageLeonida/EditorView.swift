import SwiftUI
import WebKit

struct EditorView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                VStack(spacing: 0) {
                    HStack {
                        Image(systemName: "slider.horizontal.3")
                            .foregroundStyle(LeonidaPalette.hotPink)
                        Text("SAVE GARAGE WEB EDITOR")
                            .font(.caption.weight(.bold))
                            .tracking(1.2)
                        Spacer()
                        Text("ONLINE")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(LeonidaPalette.aqua)
                    }
                    .padding(12)
                    .background(.ultraThinMaterial)
                    SaveGarageWebView()
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .padding(8)
                }
            }
            .navigationTitle("Editor")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct SaveGarageWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0.075, green: 0.055, blue: 0.16, alpha: 1)
        view.scrollView.backgroundColor = view.backgroundColor
        view.load(URLRequest(url: URL(string: "https://savegarage.dev")!))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
