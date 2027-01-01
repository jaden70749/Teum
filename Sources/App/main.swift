import AppKit

// MARK: - 앱 시작

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)     // Dock 아이콘 없이 실행
    withExtendedLifetime(delegate) { app.run() }
}
