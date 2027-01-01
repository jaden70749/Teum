import AppKit
import ServiceManagement

// MARK: - 로그인할 때 켜기

@MainActor
enum Installer {
    // 터미널에서 프로그램만 켠 것이 아니라 진짜 앱으로 켰는지
    static var isInstalled: Bool { Bundle.main.bundleIdentifier == AppInfo.bundleID }

    static func restart() {
        guard isInstalled else { return }
        let options = NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: options) { @Sendable _, _ in
            DispatchQueue.main.async { NSApplication.shared.terminate(nil) }
        }
    }

    // 손쉬운 사용 목록에서 Teum의 기록만 지운다
    nonisolated static func forgetAccess() { _ = Updater.run("/usr/bin/tccutil", ["reset", "Accessibility", AppInfo.bundleID]) }

    static var opensAtLogin: Bool {
        get {
            if #available(macOS 13.0, *) { return SMAppService.mainApp.status == .enabled }
            return false
        }
        set {
            guard #available(macOS 13.0, *) else { return }
            if newValue { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
        }
    }
}

// MARK: - 업데이트
// GitHub에 새 릴리스가 있는지 확인한다. 설치는 설정 창에서 업데이트를 눌렀을 때만 한다.

@MainActor
final class Updater {
    struct Found: Equatable, Sendable {
        let version: String
        let file: URL
    }
    enum State: Equatable { case idle, checking, latest, found(Found), installing, failed }

    private(set) var state = State.idle { didSet { if state != oldValue { onChange?() } } }
    var onChange: (() -> Void)?
    var onFound: (() -> Void)?
    private var lastCheck = Date.distantPast
    private var announced = ""

    var message: String {
        switch state {
        case .idle: return ""
        case .checking: return tr("확인하는 중…", "Checking…")
        case .latest: return tr("최신 버전", "Up to date")
        case .found(let found): return tr("새 버전 \(found.version)", "Version \(found.version)")
        case .installing: return tr("설치하는 중…", "Installing…")
        case .failed: return tr("설치 실패", "Could not install")
        }
    }

    func checkIfNeeded() {
        guard Prefs[.autoUpdate], Installer.isInstalled, Date().timeIntervalSince(lastCheck) > 6 * 3600 else { return }
        check()
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: URL
        }
        let tag_name: String
        let assets: [Asset]
    }

    func check() {
        guard state != .installing, state != .checking,
              let url = URL(string: "https://api.github.com/repos/\(AppInfo.repository)/releases/latest") else { return }
        lastCheck = Date()
        if case .found = state {} else { state = .checking }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            let found = data.flatMap { Updater.newer(in: $0) }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                guard let found = found else { return self.state = .latest }
                self.state = .found(found)
                if found.version != self.announced {
                    self.announced = found.version
                    self.onFound?()
                }
            }
        }.resume()
    }

    // 지금 것보다 새 버전이고 앱 파일이 들어 있을 때만 돌려준다
    nonisolated private static func newer(in data: Data) -> Found? {
        guard let release = try? JSONDecoder().decode(Release.self, from: data) else { return nil }
        let version = release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
        guard version.compare(AppInfo.version, options: .numeric) == .orderedDescending,
              let asset = release.assets.first(where: { $0.name == "Teum.zip" }) else { return nil }
        return Found(version: version, file: asset.browser_download_url)
    }

    func install() {
        guard case .found(let found) = state, Installer.isInstalled else { return }
        state = .installing
        let current = Bundle.main.bundleURL
        URLSession.shared.downloadTask(with: found.file) { file, _, _ in
            // 받은 파일은 이 함수가 끝나면 지워지므로 여기서 바로 풀어 바꿔 놓는다
            let isDone = file.map { Updater.replace(current, with: $0) } ?? false
            DispatchQueue.main.async { [weak self] in
                if isDone { Installer.restart() } else { self?.state = .failed }
            }
        }.resume()
    }

    nonisolated private static func replace(_ current: URL, with archive: URL) -> Bool {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("Teum-\(UUID().uuidString)")
        let new = folder.appendingPathComponent("Teum.app")
        defer { try? files.removeItem(at: folder) }
        guard (try? files.createDirectory(at: folder, withIntermediateDirectories: true)) != nil,
              run("/usr/bin/ditto", ["-x", "-k", archive.path, folder.path]),
              Bundle(url: new)?.bundleIdentifier == AppInfo.bundleID,
              run("/usr/bin/codesign", ["--verify", "--strict", new.path]) else { return false }
        let keeps = keepsAccess(from: current, to: new)
        // 서명이 이어지지 않으면 예전 권한이 통하지 않으므로, Teum의 기록만 지워서 새로 물어보게 한다.
        // 앱을 바꾼 바로 뒤에는 맥이 Teum을 찾지 못해 지워지지 않으므로 바꾸기 전에 지운다.
        if !keeps { Installer.forgetAccess() }
        return (try? files.replaceItemAt(current, withItemAt: new)) != nil
    }

    // 맥은 권한을 줄 때 앱의 서명 조건을 적어 둔다. 새 앱이 그 조건에 맞으면 권한이 그대로 이어진다.
    nonisolated private static func keepsAccess(from old: URL, to new: URL) -> Bool {
        var oldCode: SecStaticCode?, newCode: SecStaticCode?, rule: SecRequirement?
        guard SecStaticCodeCreateWithPath(old as CFURL, [], &oldCode) == errSecSuccess, let oldCode = oldCode,
              SecCodeCopyDesignatedRequirement(oldCode, [], &rule) == errSecSuccess, let rule = rule,
              SecStaticCodeCreateWithPath(new as CFURL, [], &newCode) == errSecSuccess, let newCode = newCode else { return false }
        return SecStaticCodeCheckValidity(newCode, [], rule) == errSecSuccess
    }

    #if DEMO
    nonisolated static func demoReplace(with archive: URL) -> Bool { replace(Bundle.main.bundleURL, with: archive) }
    #endif

    nonisolated fileprivate static func run(_ path: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
