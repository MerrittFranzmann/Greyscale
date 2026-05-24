import Foundation
import AppKit
import ApplicationServices
import CoreLocation
import Combine

@MainActor
final class PermissionsHelper: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var accessibilityGranted: Bool = false
    @Published private(set) var locationGranted: Bool = false

    private let locationManager = CLLocationManager()
    private var timer: Timer?

    override init() {
        super.init()
        locationManager.delegate = self
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    deinit { timer?.invalidate() }

    func refresh() {
        accessibilityGranted = AXIsProcessTrusted()
        let status = locationManager.authorizationStatus
        locationGranted = (status == .authorizedAlways || status == .authorized)
    }

    func requestAccessibility() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    func requestLocation() {
        locationManager.requestWhenInUseAuthorization()
    }

    func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    func openKeyboardShortcutSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.keyboard?Shortcuts")!
        NSWorkspace.shared.open(url)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.refresh() }
    }
}
