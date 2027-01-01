import AppKit

// MARK: - 앱 시작

// 권한이 정말 통하는지 새로 뜬 Teum에게 물어볼 때. 화면에는 아무것도 띄우지 않고 답만 하고 끝난다.
if CommandLine.arguments.contains(MediaKeys.question) { exit(MainActor.assumeIsolated { MediaKeys.canListen } ? 10 : 11) }

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)     // Dock 아이콘 없이 실행
    withExtendedLifetime(delegate) { app.run() }
}
