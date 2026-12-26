import SwiftUI

struct EditorContainerView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var store: EditorStore
    @Binding var selection: Int

    var body: some View {
        NativeEditorView(selection: $selection)
            .onChange(of: engine.pendingOpen) { _, req in
                guard let req else { return }
                engine.pendingOpen = nil
                Task {
                    await store.openLocalSave(name: req.name, data: req.data, engine: engine)
                }
            }
    }
}
