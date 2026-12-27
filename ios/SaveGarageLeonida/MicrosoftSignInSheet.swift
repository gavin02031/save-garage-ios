import SwiftUI
import WebKit

struct MicrosoftSignInRequest: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

struct MicrosoftSignInSheet: View {
    let url: URL
    var onComplete: (URL) -> Void
    var onCancel: () -> Void

    @State private var loading = true
    @State private var progress = 0.0

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                MicrosoftSignInWebView(
                    url: url,
                    loading: $loading,
                    progress: $progress,
                    onCallback: onComplete
                )
                if loading {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(LeonidaPalette.magenta)
                }
            }
            .background(LeonidaPalette.night900.ignoresSafeArea())
            .navigationTitle("Sign in with Microsoft")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .principal) {
                    if loading {
                        ProgressView()
                            .tint(LeonidaPalette.magenta)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(LeonidaPalette.magenta)
    }
}

struct MicrosoftSignInWebView: UIViewRepresentable {
    let url: URL
    @Binding var loading: Bool
    @Binding var progress: Double
    var onCallback: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(loading: $loading, progress: $progress, onCallback: onCallback)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        context.coordinator.observe(view)
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.onCallback = onCallback
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.stopObserving()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var onCallback: (URL) -> Void
        private var loading: Binding<Bool>
        private var progress: Binding<Double>
        private var progressObservation: NSKeyValueObservation?
        private var urlObservation: NSKeyValueObservation?
        private var finished = false

        init(loading: Binding<Bool>, progress: Binding<Double>, onCallback: @escaping (URL) -> Void) {
            self.loading = loading
            self.progress = progress
            self.onCallback = onCallback
        }

        func observe(_ view: WKWebView) {
            progressObservation = view.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
                DispatchQueue.main.async {
                    self?.progress.wrappedValue = webView.estimatedProgress
                    self?.loading.wrappedValue = webView.estimatedProgress < 1
                }
            }
            urlObservation = view.observe(\.url, options: [.new]) { [weak self] webView, _ in
                DispatchQueue.main.async {
                    self?.capture(webView.url)
                }
            }
        }

        func stopObserving() {
            progressObservation = nil
            urlObservation = nil
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if capture(navigationAction.request.url) {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
            capture(webView.url)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loading.wrappedValue = false
            capture(webView.url)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            loading.wrappedValue = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            loading.wrappedValue = false
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if capture(navigationAction.request.url) {
                return nil
            }
            if navigationAction.targetFrame == nil || navigationAction.targetFrame?.isMainFrame == false {
                webView.load(navigationAction.request)
            }
            return nil
        }

        @discardableResult
        private func capture(_ url: URL?) -> Bool {
            guard let url, XboxLiveAuth.isDesktopRedirect(url) else { return false }
            guard !finished else { return true }
            finished = true
            onCallback(url)
            return true
        }
    }
}
