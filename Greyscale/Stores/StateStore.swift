import Foundation
import GreyscaleCore

final class StateStore {
    private let url: URL
    private let queue = DispatchQueue(label: "net.onehope.Greyscale.StateStore")
    private(set) var state: PersistentState

    init(url: URL = StateStore.defaultURL()) {
        self.url = url
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(PersistentState.self, from: data) {
            self.state = decoded
        } else {
            self.state = .initial
        }
    }

    func update(_ mutate: (inout PersistentState) -> Void) {
        queue.sync {
            mutate(&state)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(state) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    static func defaultURL() -> URL {
        let appSupport = try! FileManager.default.url(for: .applicationSupportDirectory,
                                                      in: .userDomainMask,
                                                      appropriateFor: nil,
                                                      create: true)
        return appSupport.appendingPathComponent("Greyscale/state.json")
    }
}
