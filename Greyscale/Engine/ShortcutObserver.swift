import Foundation
import AppKit
import Combine

@MainActor
final class ShortcutObserver: ObservableObject {
    /// Publishes a tick every time we detect a user-initiated press of the configured shortcut.
    let manualPressDetected = PassthroughSubject<Void, Never>()

    private weak var poster: ShortcutPoster?
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    init(poster: ShortcutPoster) {
        self.poster = poster
    }

    deinit {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let tap = tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
    }

    func start() {
        guard tap == nil else { return }
        let mask: CGEventMask = 1 << CGEventType.keyDown.rawValue
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
                let observer = Unmanaged<ShortcutObserver>.fromOpaque(refcon).takeUnretainedValue()
                if type == .keyDown {
                    Task { @MainActor in observer.handle(event: event) }
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: refcon
        ) else { return }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        self.tap = newTap
        self.runLoopSource = source
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        runLoopSource = nil
        if let tap = tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        tap = nil
    }

    private func handle(event: CGEvent) {
        guard let poster = poster, let configured = poster.shortcut else { return }
        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        guard keyCode == configured.keyCode else { return }
        let mods = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
        guard mods == configured.modifierFlags else { return }

        // Distinguish our own posts: if we posted within the last 200 ms with the same keycode, ignore.
        if let postedAt = poster.lastSelfPostedAt,
           let postedKey = poster.lastSelfPostedKeyCode,
           postedKey == keyCode,
           Date().timeIntervalSince(postedAt) < 0.2 {
            return
        }
        manualPressDetected.send(())
    }
}
