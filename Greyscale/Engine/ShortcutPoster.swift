import Foundation
import AppKit
import Carbon.HIToolbox

struct ParsedShortcut: Equatable {
    var keyCode: CGKeyCode
    var modifierFlags: CGEventFlags
}

@MainActor
final class ShortcutPoster: ObservableObject {
    /// nil when the user has not configured a Color Filters shortcut.
    @Published private(set) var shortcut: ParsedShortcut?

    /// Symbolic hotkey identifier for "Toggle Color Filters" on macOS 14+.
    /// Verified via: defaults read com.apple.symbolichotkeys AppleSymbolicHotKeys
    private static let symbolicHotkeyID = 159

    private(set) var lastSelfPostedAt: Date?
    private(set) var lastSelfPostedKeyCode: CGKeyCode?

    init() { reload() }

    /// Reload the configured shortcut from user defaults.
    func reload() {
        let defaults = UserDefaults(suiteName: "com.apple.symbolichotkeys")
        guard let map = defaults?.dictionary(forKey: "AppleSymbolicHotKeys") else {
            shortcut = nil; return
        }
        guard let entry = map[String(Self.symbolicHotkeyID)] as? [String: Any],
              let enabled = entry["enabled"] as? Bool, enabled,
              let value = entry["value"] as? [String: Any],
              let parameters = value["parameters"] as? [NSNumber], parameters.count >= 3 else {
            shortcut = nil; return
        }
        let keyCode = CGKeyCode(parameters[1].intValue)
        let modifiersRaw = parameters[2].uint64Value
        var flags: CGEventFlags = []
        let ns = NSEvent.ModifierFlags(rawValue: UInt(modifiersRaw))
        if ns.contains(.command)  { flags.insert(.maskCommand) }
        if ns.contains(.option)   { flags.insert(.maskAlternate) }
        if ns.contains(.control)  { flags.insert(.maskControl) }
        if ns.contains(.shift)    { flags.insert(.maskShift) }
        shortcut = ParsedShortcut(keyCode: keyCode, modifierFlags: flags)
    }

    /// Post the configured shortcut. Returns false if no shortcut is configured.
    @discardableResult
    func postToggle() -> Bool {
        guard let s = shortcut else { return false }
        let src = CGEventSource(stateID: .combinedSessionState)
        guard let down = CGEvent(keyboardEventSource: src, virtualKey: s.keyCode, keyDown: true),
              let up   = CGEvent(keyboardEventSource: src, virtualKey: s.keyCode, keyDown: false) else {
            return false
        }
        down.flags = s.modifierFlags
        up.flags = s.modifierFlags
        lastSelfPostedAt = Date()
        lastSelfPostedKeyCode = s.keyCode
        down.post(tap: .cgSessionEventTap)
        up.post(tap: .cgSessionEventTap)
        return true
    }
}
