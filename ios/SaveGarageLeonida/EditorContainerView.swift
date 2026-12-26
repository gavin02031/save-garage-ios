import SwiftUI
import WebKit
import UniformTypeIdentifiers

struct EditorContainerView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var library: SaveLibrary

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                switch engine.phase {
                case .ready:
                    if let url = engine.launchURL {
                        EditorWebView(url: url, token: engine.token, pending: engine.pendingOpen)
                            .ignoresSafeArea(edges: .bottom)
                    }
                case .failed(let message):
                    VStack(spacing: 16) {
                        GlassPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Editor unavailable")
                                    .font(.title2.weight(.bold))
                                    .foregroundStyle(LeonidaPalette.shell)
                                Text(message)
                                    .foregroundStyle(LeonidaPalette.haze)
                            }
                        }
                        Button("Try again") { Task { await engine.start() } }
                            .buttonStyle(GlassButtonStyle(prominent: true))
                    }
                    .padding(20)
                default:
                    GlassPanel {
                        VStack(spacing: 12) {
                            ProgressView().tint(LeonidaPalette.magenta)
                            Text("Starting the Save Garage engine")
                                .foregroundStyle(LeonidaPalette.shell)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Editor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
    }
}

struct EditorWebView: UIViewRepresentable {
    let url: URL
    let token: String
    var pending: SaveOpenRequest?

    func makeCoordinator() -> Coordinator { Coordinator(token: token) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.userContentController.add(context.coordinator, name: "SaveGarageIOS")
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.contentInsetAdjustmentBehavior = .automatic
        context.coordinator.webView = view
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.token = token
        if let pending, context.coordinator.lastOpen != pending.name {
            context.coordinator.lastOpen = pending.name
            context.coordinator.openSave(pending)
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIDocumentPickerDelegate {
        var token: String
        weak var webView: WKWebView?
        var lastOpen: String?
        private var pickingFolder = false

        init(token: String) { self.token = token }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
            switch action {
            case "saveBase64":
                guard let name = body["name"] as? String, let data64 = body["data"] as? String,
                      let data = Data(base64Encoded: data64) else { return }
                share(data: data, name: name)
            case "download":
                guard let href = body["href"] as? String, let url = URL(string: href) else { return }
                download(url: url, name: (body["name"] as? String) ?? url.lastPathComponent)
            case "pickFolder":
                pickFolder()
            case "xboxSignIn":
                NotificationCenter.default.post(name: .saveGarageXboxSignIn, object: nil)
            case "saveFailed":
                break
            default:
                break
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(.allow)
        }

        func openSave(_ request: SaveOpenRequest) {
            let payload: [String: Any] = [
                "name": request.name,
                "type": "application/octet-stream",
                "data": request.data.base64EncodedString()
            ]
            guard let json = try? JSONSerialization.data(withJSONObject: payload),
                  let text = String(data: json, encoding: .utf8) else { return }
            webView?.evaluateJavaScript("window.SaveGarageIOS && window.SaveGarageIOS.openSave(\(text));")
        }

        private func pickFolder() {
            pickingFolder = true
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: true)
            picker.delegate = self
            picker.allowsMultipleSelection = false
            present(picker)
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard pickingFolder, let root = urls.first else { return }
            pickingFolder = false
            var items: [[String: String]] = []
            let access = root.startAccessingSecurityScopedResource()
            defer { if access { root.stopAccessingSecurityScopedResource() } }
            if let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) {
                for case let file as URL in enumerator {
                    guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                    guard let data = try? Data(contentsOf: file) else { continue }
                    let relative = root.lastPathComponent + "/" + file.path.replacingOccurrences(of: root.path + "/", with: "")
                    items.append([
                        "name": file.lastPathComponent,
                        "relativePath": relative,
                        "type": "application/octet-stream",
                        "data": data.base64EncodedString()
                    ])
                }
            }
            guard let json = try? JSONSerialization.data(withJSONObject: items),
                  let text = String(data: json, encoding: .utf8) else { return }
            webView?.evaluateJavaScript("window.SaveGarageIOS && window.SaveGarageIOS.deliverFiles(\(text));")
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            pickingFolder = false
            webView?.evaluateJavaScript("window.SaveGarageIOS && window.SaveGarageIOS.cancelPick();")
        }

        private func download(url: URL, name: String) {
            var request = URLRequest(url: url)
            request.setValue(token, forHTTPHeaderField: "X-SaveGarage-Token")
            URLSession.shared.dataTask(with: request) { data, _, _ in
                guard let data else { return }
                DispatchQueue.main.async { self.share(data: data, name: name) }
            }.resume()
        }

        private func share(data: Data, name: String) {
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try? data.write(to: dest, options: .atomic)
            let activity = UIActivityViewController(activityItems: [dest], applicationActivities: nil)
            present(activity)
        }

        private func present(_ controller: UIViewController) {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
            var top = root
            while let shown = top.presentedViewController { top = shown }
            if let pop = controller.popoverPresentationController {
                pop.sourceView = top.view
                pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
            }
            top.present(controller, animated: true)
        }
    }
}
