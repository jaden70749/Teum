import AppKit

// MARK: - 저절로 다시 켜기

// 다시 켜야만 통하는 권한이 있어서, 쓰던 것을 넘겨주고 스스로 다시 켠다.
@MainActor
enum Restart {
    private static let store = Prefs.store

    // 혹시 다시 켜도 나아지지 않을 때 끝없이 되풀이하지 않게 한다
    static var isAllowed: Bool { Date().timeIntervalSince1970 - store.double(forKey: "restartedAt") > 600 }

    static func now(shelf: [URL], showsLevels: Bool) {
        store.set(Date().timeIntervalSince1970, forKey: "restartedAt")
        store.set(shelf.map { $0.path }, forKey: "restartShelf")
        store.set(showsLevels, forKey: "restartLevels")
        store.synchronize()
        Installer.restart()
    }

    static func resume(shelf: ShelfStore, showLevels: () -> Void) {
        let paths = store.stringArray(forKey: "restartShelf") ?? []
        shelf.add(paths.filter { FileManager.default.fileExists(atPath: $0) }.map { URL(fileURLWithPath: $0) })
        if store.bool(forKey: "restartLevels") { showLevels() }
        store.removeObject(forKey: "restartShelf")
        store.removeObject(forKey: "restartLevels")
    }
}
