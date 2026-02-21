import AppKit

class AppearanceObserver: NSObject {
    private var observation: NSKeyValueObservation?

    override init() {
        super.init()
        observation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] app, _ in
            self?.reportCurrentMode(app.effectiveAppearance)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(handleWake),
            name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func handleWake() {
        reportCurrentMode(NSApp.effectiveAppearance)
    }

    private func reportCurrentMode(_ appearance: NSAppearance) {
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        print(isDark ? "dark" : "light")
        fflush(stdout)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

let observer = AppearanceObserver()
withExtendedLifetime(observer) {
    app.run()
}
