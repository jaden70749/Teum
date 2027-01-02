import AppKit

// MARK: - 앱 본체
// 음악, 타이머, 파일처럼 하나뿐인 것들을 갖고, 화면마다 노치를 만들고 없앤다.

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let timer = TimerModel()
    let music = MusicModel()
    let mirror = Mirror()
    let agenda = Agenda()
    let clips = ClipStore()
    let shelfStore = ShelfStore()

    private(set) var notches: [ScreenNotch] = []
    private(set) var settings: SettingsWindowController!
    private let updater = Updater()
    private let screenshots = ScreenshotWatcher()
    private let hotKey = HotKey()
    private let levels = LevelMonitor()
    private let mediaKeys = MediaKeys()
    private let keyboard = KeyboardWatcher()
    private var lastPercent: Int?

    private var artworkWasOn = true
    private var timerStart = 0
    private var wasFixed = true
    private var awakeActivity: NSObjectProtocol?
    private var wasPluggedIn: Bool?
    private var clockTimer: Timer?
    private var monitors: [Any] = []

    // 마우스가 있는 화면의 노치. 없으면 첫 번째 것.
    private var current: ScreenNotch? { notches.first { $0.hasPointer } ?? notches.first }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.prepare()
        makeMainMenu()
        makeSettings()
        connect()
        wasFixed = Prefs[.stayFixed]
        applyPrefs()
        askForMediaKeys()
        Restart.resume(shelf: shelfStore) { [weak self] in self?.settings.show(section: .levels) }

        let ticker = Timer(timeInterval: 0.25, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(ticker, forMode: .common)
        clockTimer = ticker
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        #if DEMO
        Demo.start(self)
        #else
        if !Prefs.store.bool(forKey: "welcomed") { showWelcome() }
        #endif
    }

    // MARK: 처음 안내

    private(set) var welcome: WelcomeController?
    var guideNotch: ScreenNotch? { current }
    // 안내에서 무엇을 고르는 동안에는 다른 곳을 눌러도 노치를 접지 않는다
    var isGuiding: Bool { welcome?.holdsNotch == true }

    func showWelcome() {
        guard welcome == nil else { return }
        settings.close()
        let new = WelcomeController(app: self)
        welcome = new
        new.start()
    }

    func welcomeEnded(_ old: WelcomeController) { if welcome === old { welcome = nil } }

    func greet() { announce(tr("준비 완료", "Ready when you are"), symbol: "sparkles") }

    // 이미 켜져 있는 앱의 아이콘을 다시 누르면 설정 창을 연다
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if welcome == nil { settings.show() }
        return true
    }

    // 위젯들이 쓸 정보 묶음. 화면마다, 그리고 설정 창의 미리보기에 하나씩 준다.
    func makeContext() -> WidgetContext {
        let context = WidgetContext(music: music, timer: timer, mirror: mirror, agenda: agenda, clips: clips)
        context.prefsChanged = { [weak self] in self?.applyPrefs() }
        context.editWidgets = { [weak self] in self?.editWidgets() }
        return context
    }

    private func makeSettings() {
        settings = SettingsWindowController(title: tr("Teum 설정", "Teum Settings"), context: makeContext(), updater: updater)
        settings.onChange = { [weak self] in
            self?.applyPrefs()
            self?.askForMediaKeys()
        }
        settings.onLevelPreview = { [weak self] in self?.showVolume(SystemVolume.read() ?? 0.7, muted: false) }
        settings.onMotionPreview = { [weak self] in self?.current?.previewMotion() }
        settings.onWelcome = { [weak self] in self?.showWelcome() }
        settings.onRestart = { [weak self] in self?.restart(showsLevels: true) }
        settings.onLanguage = { [weak self] in self?.changeLanguage() }
    }

    // 언어를 바꾸면 글자가 들어 있는 것을 모두 새로 만들고, 설정 창은 보던 자리에 다시 연다
    func changeLanguage() {
        guard let old = settings else { return }
        notches.forEach { $0.remove() }
        notches = []
        makeMainMenu()
        makeSettings()
        applyPrefs()
        if let place = old.window?.frame.origin { settings.window?.setFrameOrigin(place) }
        if old.window?.isVisible == true { settings.show(section: old.section) }
        old.close()
    }

    // MARK: 어느 화면에 띄울지

    // 설정에 맞게 노치를 만들고, 옮기고, 없앤다
    private func syncScreens() {
        if wasFixed != Prefs[.stayFixed] {
            // 고정 방식이 바뀌면 창을 새로 만들어야 한다
            wasFixed = Prefs[.stayFixed]
            notches.forEach { $0.remove() }
            notches = []
        }
        let wanted = Displays.wanted()
        if Prefs.displayMode == .pointer, notches.count == 1, let target = wanted.first {
            // 마우스를 따라다닐 때는 새로 만들지 않고 옮긴다. 펼쳐져 있는 동안에는 그대로 둔다.
            if !notches[0].isOpen { notches[0].move(to: NotchInfo(target)) }
            return
        }
        for notch in notches where !wanted.contains(where: { $0.displayKey == notch.info.key }) { notch.remove() }
        notches = wanted.map { screen in
            let info = NotchInfo(screen)
            if let same = notches.first(where: { $0.info.key == info.key }) {
                if !same.info.matches(info) { same.move(to: info) }
                return same
            }
            return ScreenNotch(info: info, app: self)
        }
    }

    @objc private func screenChanged() {
        levels.display = Displays.brightnessTarget
        syncScreens()
        settings.showDisplays()
        welcome?.fitScreen()
    }

    func closeAll(except kept: ScreenNotch? = nil) {
        for notch in notches where notch !== kept { notch.close() }
    }

    func updateMirror() {
        mirror.setOn(notches.contains { $0.wantsMirror })
        updatePages()
    }

    private func updatePages() { notches.forEach { $0.updatePages() } }

    private func announce(_ text: String, symbol: String? = nil) { notches.forEach { $0.announce(text, symbol: symbol) } }

    // MARK: 서로 이어 주기

    private func connect() {
        keyboard.onChange = { [weak self] symbol, text in self?.notches.forEach { $0.flash(symbol, text) } }
        mirror.onChange = { [weak self] in self?.updatePages() }
        music.onChange = { [weak self] in self?.refresh() }
        music.onNewSong = { [weak self] in self?.peekSong() }
        clips.onChange = { [weak self] in self?.updatePages() }
        shelfStore.onChange = { [weak self] in self?.refresh() }
        screenshots.onShot = { [weak self] file in
            self?.shelfStore.add([file])
            self?.announce(tr("스크린샷 보관함에 저장됨", "Screenshot added to the shelf"), symbol: "camera.viewfinder")
        }
        HotKey.onPress = { [weak self] in
            guard let self = self else { return }
            if self.notches.contains(where: { $0.isOpen }) { self.closeAll() } else { self.current?.open() }
        }
        agenda.onChange = { [weak self] in self?.updatePages() }
        agenda.onSoon = { [weak self] item in
            self?.announce(Agenda.when(item) + " · " + item.title, symbol: "calendar")
        }
        timer.onFinish = { [weak self] in
            NSSound(named: Prefs.sound)?.play()
            guard let self = self else { return }
            if self.timer.isPomodoro {
                self.announce(self.timer.roundMessage, symbol: self.timer.phase == .rest ? "cup.and.saucer.fill" : "timer")
            } else if Prefs[.openWhenDone] {
                self.current?.openTimer()
            }
        }
        connectLevels()
        updater.onChange = { [weak self] in self?.settings.showUpdate() }
        updater.onFound = { [weak self] in self?.announce(tr("새 버전 있음 · 설정에서 업데이트", "New version found · update in Settings")) }

        // 다른 곳을 클릭하거나 Esc를 누르면 접는다
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            self?.closeAll()
            self?.dragStamp = self?.dragBoard.changeCount ?? 0
        }) { monitors.append(outside) }
        if let dragging = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged, handler: { [weak self] _ in
            self?.trackFileDrag()
        }) { monitors.append(dragging) }
        if let release = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] _ in
            self?.endFileDrag()
        }) { monitors.append(release) }
        if let inside = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown], handler: { [weak self] event in
            guard let self = self, let open = self.notches.first(where: { $0.isOpen }) else { return event }
            if event.type == .keyDown {
                guard event.keyCode == 53, !self.isGuiding else { return event }
                if !open.cancelChoice() { open.close() }       // 고르는 중이면 그것부터 푼다
                return nil
            }
            if event.window !== open.panel { open.close() }
            return event
        }) { monitors.append(inside) }
    }

    // MARK: 파일 끌기 알아채기
    // 화면 맨 위까지 끌고 가면 Mission Control이 먼저 열린다.
    // 그래서 파일을 끌기 시작한 것을 알아채고, 맨 위에 닿기 전에 노치를 아래로 펼친다.

    private let dragBoard = NSPasteboard(name: .drag)
    private lazy var dragStamp = dragBoard.changeCount      // 켜기 전에 끌었던 파일을 지금 끄는 것으로 착각하지 않는다
    private(set) var isDraggingFile = false

    private func trackFileDrag() {
        guard Prefs[.shelf] else { return }
        if !isDraggingFile {
            guard dragBoard.changeCount != dragStamp, dragBoard.types?.contains(.fileURL) == true else { return }
            startFileDrag()
        }
        let mouse = NSEvent.mouseLocation
        notches.forEach { $0.followDrag(mouse) }
    }

    func endFileDrag() {
        dragStamp = dragBoard.changeCount
        guard isDraggingFile else { return }
        isDraggingFile = false
        notches.forEach { $0.dragEnded() }
        // 놓은 파일은 손을 뗀 바로 다음에 전해지므로 조금 있다가 치운다
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard let self = self, !self.isDraggingFile else { return }
            self.notches.forEach { $0.stopCatching() }
        }
    }

    // 보관함에서 꺼낼 때는 우리 앱 안의 일이라 따로 불러 준다
    func startFileDrag() {
        isDraggingFile = true
        notches.forEach { $0.startCatching() }
    }

    // MARK: AirDrop

    private var sharing: NSSharingService?          // 보내는 창이 떠 있는 동안 붙잡아 둔다

    func airDrop(_ urls: [URL]) {
        let files = urls.filter { FileManager.default.fileExists(atPath: $0.path) }     // 그사이 지워진 파일은 뺀다
        #if DEMO
        FileHandle.standardError.write(Data("airdrop \(files.map { $0.lastPathComponent })\n".utf8))
        #endif
        closeAll()
        guard !files.isEmpty, let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: files) else {
            NSSound.beep()
            return announce(tr("AirDrop 사용 불가 · Wi-Fi와 Bluetooth 확인", "AirDrop unavailable · check Wi-Fi and Bluetooth"), symbol: "wifi.exclamationmark")
        }
        sharing = service
        NSApplication.shared.activate(ignoringOtherApps: true)      // 그래야 보내는 창이 앞에 뜬다
        service.perform(withItems: files)
    }

    // MARK: 밝기, 음량, 충전 표시

    private func connectLevels() {
        levels.onVolume = { [weak self] value, muted in if Prefs[.hud] { self?.showVolume(value, muted: muted) } }
        levels.onBrightness = { [weak self] value in if Prefs[.hud] { self?.showBrightness(value) } }
        levels.onEarphones = { [weak self] name in self?.welcomeEarphones(name) }
        mediaKeys.onKey = { [weak self] key, isFine in self?.handle(key, isFine: isFine) ?? false }
    }

    // 이름부터 보여 주고, 배터리는 알게 되는 대로 채운다. 연결된 직후에는 맥도 아직 모를 때가 있다.
    private func welcomeEarphones(_ name: String) {
        var device = NotchView.Device(name: name, symbol: Self.earphoneSymbol(name), battery: nil)
        notches.forEach { $0.show(device, seconds: 4.5) }
        Task { @MainActor [weak self] in
            for pause in [0.3, 0.9, 1.4] {
                try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
                guard let battery = await Earbuds.battery(of: name) else { continue }
                device.battery = battery
                self?.notches.forEach { $0.show(device, seconds: 3.2) }
                return
            }
        }
    }

    private static func earphoneSymbol(_ name: String) -> String {
        let name = name.lowercased()
        if name.contains("airpods max") { return "airpodsmax" }
        if name.contains("airpods pro") { return "airpodspro" }
        if name.contains("airpods") { return "airpods" }
        return name.contains("buds") ? "earbuds" : "headphones"
    }

    private func showVolume(_ value: CGFloat, muted: Bool) {
        let shown = muted ? 0 : value
        let symbol = shown < 0.005 ? "speaker.slash.fill" : shown < 0.34 ? "speaker.wave.1.fill"
            : shown < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        show(NotchView.Level(symbol: symbol, value: shown))
    }

    private func showBrightness(_ value: CGFloat) {
        show(NotchView.Level(symbol: value < 0.4 ? "sun.min.fill" : "sun.max.fill", value: value))
    }

    private func show(_ level: NotchView.Level, seconds: Double? = nil) { notches.forEach { $0.show(level, seconds: seconds) } }

    // 맥 대신 직접 조절한다. 맥처럼 16칸으로 나누고, ⇧⌥를 함께 누르면 더 잘게 나눈다.
    #if DEMO
    func demoKey(_ key: MediaKeys.Key) -> Bool { handle(key, isFine: false) }
    #endif

    private func handle(_ key: MediaKeys.Key, isFine: Bool) -> Bool {
        let step: CGFloat = isFine ? 1.0 / 64 : 1.0 / 16
        func moved(_ value: CGFloat, _ direction: CGFloat) -> CGFloat {
            min(max(((value / step).rounded() + direction) * step, 0), 1)
        }
        switch key {
        case .soundUp, .soundDown:
            guard let now = SystemVolume.read() else { return false }
            let next = moved(now, key == .soundUp ? 1 : -1)
            SystemVolume.set(next)
            showVolume(next, muted: next < 0.001)
        case .mute:
            guard let now = SystemVolume.read() else { return false }
            SystemVolume.isMuted = now < 0.001 || !SystemVolume.isMuted        // 음량이 0이면 풀지 않는다
            showVolume(now, muted: SystemVolume.isMuted)
        case .brightnessUp, .brightnessDown:
            guard let now = ScreenBrightness.read(display: Displays.brightnessTarget) else { return false }
            let next = moved(now, key == .brightnessUp ? 1 : -1)
            ScreenBrightness.set(next, display: Displays.brightnessTarget)
            showBrightness(next)
        }
        return true
    }

    // 권한을 허용하거나 설정을 바꾸면 곧바로 시작되도록 계속 확인한다
    private func updateMediaKeys(prompt: Bool = false) {
        let wanted = Prefs[.hud] && Prefs[.replaceHUD]
        guard wanted else { return mediaKeys.stop() }
        let isAllowed = MediaKeys.askPermission(prompt: prompt && !mediaKeys.isRunning)
        if isAllowed {
            mediaKeys.keepAlive()
            mediaKeys.start()
        } else {
            mediaKeys.stop()        // 쓰는 도중에 권한이 꺼졌을 때도 여기로 온다
        }
        if !mediaKeys.isRunning { restartIfThatHelps(soon: isAllowed) }
    }

    private func restart(showsLevels: Bool) { Restart.now(shelf: shelfStore.files, showsLevels: showsLevels) }

    private var askedAt = Date.distantPast

    // 다시 켜야 권한이 통하는 상태면 저절로 다시 켠다. 타이머나 펼친 노치를 끊지는 않는다.
    private func restartIfThatHelps(soon: Bool) {
        let gap: Double = soon || settings.window?.isVisible == true ? 3 : 20
        guard !timer.isActive, !isGuiding, !isDraggingFile, !notches.contains(where: { $0.isOpen }),
              Date().timeIntervalSince(askedAt) > gap, Restart.isAllowed else { return }
        askedAt = Date()
        MediaKeys.askFreshCopy { [weak self] isAllowed in
            guard let self = self, isAllowed, !self.mediaKeys.isRunning, Prefs[.hud], Prefs[.replaceHUD] else { return }
            self.restart(showsLevels: self.settings.window?.isVisible == true)
        }
    }

    private var hasAsked = false

    #if DEMO
    var demoKeys: MediaKeys { mediaKeys }
    #endif

    private func askForMediaKeys() {
        // 스위치를 켠 순간에만 한 번 물어본다
        let isOn = Prefs[.replaceHUD]
        if isOn && !hasAsked { updateMediaKeys(prompt: true) }
        hasAsked = isOn
    }

    private func checkPower() {
        guard let battery = Battery.read() else { return }
        defer {
            wasPluggedIn = battery.isPluggedIn
            lastPercent = battery.percent
        }
        if Prefs[.power], let old = lastPercent, Self.isWorthTelling(from: old, to: battery.percent, isPluggedIn: battery.isPluggedIn) {
            show(NotchView.Level(symbol: battery.isPluggedIn ? "battery.100.bolt" : "battery.25", value: CGFloat(battery.percent) / 100,
                                 color: battery.isPluggedIn ? .systemGreen : .systemRed), seconds: 3)
        }
        guard Prefs[.power], wasPluggedIn == false, battery.isPluggedIn else { return }
        show(NotchView.Level(symbol: "bolt.fill", value: CGFloat(battery.percent) / 100, color: .systemGreen), seconds: 2.4)
    }

    // 20%와 10%로 떨어질 때, 충전이 다 됐을 때
    static func isWorthTelling(from old: Int, to new: Int, isPluggedIn: Bool) -> Bool {
        isPluggedIn ? old < 100 && new == 100 : [20, 10].contains { old > $0 && new <= $0 }
    }

    private func peekSong() {
        guard Prefs[.peek], music.isPlaying, let track = music.track, let title = track.title else { return }
        announce([title, track.artist].compactMap { $0 }.joined(separator: " · "))
    }

    // MARK: 설정 반영

    private func applyPrefs() {
        let minutes = Int(Prefs[.timerMinutes].rounded())
        if minutes != timerStart && !timer.isActive { timer.set(minutes: minutes) }
        timerStart = minutes
        if !Prefs[.timer] { timer.reset() }
        hotKey.use(Prefs.hotKey)
        screenshots.setRunning(Prefs[.shelf] && Prefs[.screenshots])
        if !Prefs[.clipboard] && !clips.clips.isEmpty { clips.clear() }
        if !Prefs[.music] || !Prefs.source.matches(music.track?.bundle) { music.clear() }
        if artworkWasOn != Prefs[.artwork] { music.reloadArtworkIfNeeded() }
        artworkWasOn = Prefs[.artwork]

        if Prefs[.keepAwake], awakeActivity == nil {
            awakeActivity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleDisplaySleepDisabled], reason: tr("잠들지 않기 켜짐", "Keep Awake is on"))
        } else if !Prefs[.keepAwake], let activity = awakeActivity {
            ProcessInfo.processInfo.endActivity(activity)
            awakeActivity = nil
        }

        levels.display = Displays.brightnessTarget
        levels.setRunning(Prefs[.hud] || Prefs[.earphones])
        updateMediaKeys()
        syncScreens()
        notches.forEach { $0.applyPrefs() }
    }

    @objc private func editWidgets() {
        welcome?.finish()
        closeAll()
        settings.show(section: .layout)
    }

    @objc func openSettings() {
        welcome?.finish()
        closeAll()
        settings.show()
    }

    // MARK: 1초에 네 번 새로 고침

    @objc private func tick() {
        timer.check()
        checkPower()
        keyboard.checkCapsLock()
        updateMediaKeys()
        if Prefs[.clipboard] { clips.check() }
        agenda.loadIfNeeded()
        updater.checkIfNeeded()
        if Prefs[.music] { music.pollIfNeeded(every: notches.contains { $0.isOpen } ? 1 : 2) }
        if Prefs.displayMode == .pointer, let notch = notches.first, !notch.isOpen, !notch.hasPointer { syncScreens() }
        refresh()
        settings.refreshPreviews()
    }

    func refresh() { notches.forEach { $0.refresh() } }

    // MARK: 메뉴

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let edit = NSMenuItem(title: tr("위젯 편집…", "Edit Widgets…"), action: #selector(editWidgets), keyEquivalent: "")
        edit.target = self
        menu.addItem(edit)
        let open = NSMenuItem(title: tr("설정…", "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        open.target = self
        menu.addItem(open)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: tr("Teum 종료", "Quit Teum"), action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
        return menu
    }

    // 메뉴 막대에는 보이지 않지만, 있어야 ⌘C, ⌘V, ⌘W 같은 단축키가 동작한다
    private func makeMainMenu() {
        let appMenu = makeMenu()
        appMenu.addItem(NSMenuItem(title: tr("윈도우 닫기", "Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        let edit = NSMenu(title: tr("편집", "Edit"))
        edit.addItem(NSMenuItem(title: tr("실행 취소", "Undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        edit.addItem(NSMenuItem(title: tr("오려두기", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: tr("복사하기", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: tr("붙여넣기", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: tr("전체 선택", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        let main = NSMenu()
        for menu in [appMenu, edit] {
            let holder = NSMenuItem()
            holder.submenu = menu
            main.addItem(holder)
        }
        NSApplication.shared.mainMenu = main
    }
}
