import Foundation

// what the G13 is doing right now, for the settings window. main thread only,
// the hid side hops over with DispatchQueue.main
final class Live: ObservableObject {
    static let shared = Live()

    @Published var connected = false
    @Published var held: UInt64 = 0
    @Published var bank = 0
    @Published var stickX = 128
    @Published var stickY = 128
    @Published var profile = ""
}
