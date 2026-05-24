import Foundation
import Combine

@MainActor
final class ShortcutRunner: ObservableObject {
    @Published private(set) var availableShortcuts: [String] = []
    private(set) var lastRunAt: Date?

    init() {
        Task { await refreshList() }
    }

    /// Runs an Apple Shortcut by name. Returns true on exit code 0.
    @discardableResult
    func run(_ name: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", name]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            lastRunAt = Date()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// Refresh the list of available shortcut names for the picker.
    func refreshList() async {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["list"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            let names = output
                .split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            self.availableShortcuts = names
        } catch {
            self.availableShortcuts = []
        }
    }
}
