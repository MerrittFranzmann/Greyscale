import Foundation
import Combine
import GreyscaleCore

@MainActor
final class RuleStore: ObservableObject {
    @Published var rules: [Rule] = []
    private let url: URL

    init(url: URL = RuleStore.defaultURL()) {
        self.url = url
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Rule].self, from: data) else {
            rules = []
            return
        }
        rules = decoded
    }

    func save() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(rules) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func add(_ rule: Rule) { rules.append(rule); save() }

    func remove(_ id: UUID) {
        rules.removeAll { $0.id == id }
        save()
    }

    func update(_ rule: Rule) {
        guard let idx = rules.firstIndex(where: { $0.id == rule.id }) else { return }
        rules[idx] = rule
        save()
    }

    func toggle(_ id: UUID) {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[idx].isEnabled.toggle()
        save()
    }

    nonisolated static func defaultURL() -> URL {
        let appSupport = try! FileManager.default.url(for: .applicationSupportDirectory,
                                                      in: .userDomainMask,
                                                      appropriateFor: nil,
                                                      create: true)
        return appSupport.appendingPathComponent("Greyscale/rules.json")
    }
}
