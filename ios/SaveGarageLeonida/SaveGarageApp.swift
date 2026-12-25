import SwiftUI

@main
struct SaveGarageApp: App {
    @StateObject private var library = SaveLibrary()
    @StateObject private var engine = EngineController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(engine)
                .preferredColorScheme(.dark)
                .tint(LeonidaPalette.magenta)
                .task { await engine.startIfNeeded() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task { await engine.resume() }
                    }
                }
                .onOpenURL { url in
                    library.importFiles([url])
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var engine: EngineController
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
            XboxCloudView()
                .tabItem { Label("Xbox Cloud", systemImage: "cloud.fill") }
                .tag(3)
        }
        .tint(LeonidaPalette.magenta)
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
    }
}
