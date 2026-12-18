import SwiftUI

@main
struct SaveGarageApp: App {
    @StateObject private var library = SaveLibrary()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            DashboardView()
                .tabItem { Label("Garage", systemImage: "car.side.fill") }
                .tag(0)
            SaveEditorView()
                .tabItem { Label("Editor", systemImage: "slider.horizontal.3") }
                .tag(1)
            XboxCloudView()
                .tabItem { Label("Xbox Cloud", systemImage: "cloud.fill") }
                .tag(2)
        }
        .tint(LeonidaPalette.hotPink)
    }
}
