import SwiftUI

@MainActor
final class XboxCloudConnectionModel: ObservableObject {
    enum State {
        case unsupportedOnIOS
    }

    @Published private(set) var state: State = .unsupportedOnIOS

    var explanation: String {
        "The upstream connector depends on the Windows Xbox app's native request-signing broker. No supported iOS equivalent is currently implemented."
    }
}
