import Foundation
import AppKit

enum BuiltInShortcuts {
    static let names = ["Greyscale On", "Greyscale Off"]

    static var areBundled: Bool {
        names.allSatisfy { bundleURL(for: $0) != nil }
    }

    static func install() {
        for name in names {
            guard let url = bundleURL(for: name) else { continue }
            NSWorkspace.shared.open(url)
        }
    }

    private static func bundleURL(for name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "shortcut")
    }
}
