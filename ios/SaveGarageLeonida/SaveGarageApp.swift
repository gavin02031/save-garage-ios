import SwiftUI

extension Notification.Name {
    static let saveGarageXboxSignIn = Notification.Name("saveGarageXboxSignIn")
}

@main
struct SaveGarageApp: App {
    @StateObject private var library = SaveLibrary()
    @StateObject private var engine = EngineController()
    @StateObject private var xbox = XboxLiveAuth()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(engine)
                .environmentObject(xbox)
                .preferredColorScheme(.dark)
                .tint(LeonidaPalette.magenta)
                .task {
                    await engine.startIfNeeded()
                    await xbox.restore(engine: engine)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task { await engine.resume() }
                    }
                }
                .onOpenURL { url in
                    library.importFiles([url])
                }
                .onReceive(NotificationCenter.default.publisher(for: .saveGarageXboxSignIn)) { _ in
                    Task { await xbox.signIn(engine: engine) }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var xbox: XboxLiveAuth
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            HomeView(selection: $selection)
                .tabItem { Label("Garage", systemImage: "car.side.fill") }
                .tag(0)
            SaveLibraryView(selection: $selection)
                .tabItem { Label("Saves", systemImage: "externaldrive.fill") }
                .tag(1)
            EditorContainerView()
                .tabItem { Label("Editor", systemImage: "slider.horizontal.3") }
                .tag(2)
            XboxCloudView(selection: $selection)
                .tabItem { Label("Xbox Cloud", systemImage: "cloud.fill") }
                .tag(3)
        }
        .tint(LeonidaPalette.magenta)
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
        .sheet(item: $xbox.signInRequest, onDismiss: {
            xbox.cancelSignIn()
        }) { request in
            MicrosoftSignInSheet(
                url: request.url,
                onComplete: { xbox.completeSignIn($0) },
                onCancel: { xbox.cancelSignIn() }
            )
        }
    }
}
