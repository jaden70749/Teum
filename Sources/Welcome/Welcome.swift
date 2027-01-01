import AppKit

// MARK: - 환영 화면
// 처음 켜면 노치가 아래로 쭉 늘어나면서 그 안에 hello가 써진다. 위젯과 색을 고르는 것도 모두 노치 안에서 한다.
// 고르는 것은 바로 위의 진짜 화면에 나타난다. 글은 단계마다 한 줄만 쓴다.

@MainActor
final class WelcomeController: NSObject {
    enum Step: Int, CaseIterable { case hello, widgets, look, extras }

    private(set) var step = Step.hello
    // 고르는 동안 노치가 접히지 않게 잡아 둔다
    var holdsNotch: Bool { isRunning }
    private(set) var isRunning = false

    private unowned let app: AppDelegate
    private let window: WelcomeWindow
    private let glass = NSVisualEffectView()
    private var page = FlippedView()
    private var skip: PillButton!
    private var refreshers: [() -> Void] = []       // 바뀐 값을 화면에 다시 보여 주는 일들
    private var actions: [ActionBox] = []
    private var watcher: Timer?
    // 권한을 묻는 창이 노치에 가리지 않게, 켜겠다고 한 것만 적어 두고 안내가 끝난 다음에 묻는다
    private(set) var wantsLevels = Prefs[.replaceHUD]
    private var wantsAgenda = false

    private var notch: ScreenNotch? { app.guideNotch }

    init(app: AppDelegate) {
        self.app = app
        let place = (app.guideNotch?.info.screen ?? NSScreen.main)?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        window = WelcomeWindow(contentRect: place, styleMask: .borderless, backing: .buffered, defer: false)
        super.init()
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.appearance = NSAppearance(named: .darkAqua)
        window.title = "Teum"
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        window.contentView = glass
        window.onKey = { [weak self] key in
            guard let self = self, self.isRunning else { return false }
            switch key {
            case 36, 76: self.next()            // Return
            case 123: self.back()               // 왼쪽 화살표
            case 53: self.finish()              // Esc
            default: return false
            }
            return true
        }
        skip = PillButton(frame: NSRect(x: 0, y: 0, width: 30, height: 30), symbol: "xmark", size: 11, fillAlpha: 0.12,
                          help: tr("건너뛰기", "Skip")) { [weak self] in self?.finish() }
        glass.addSubview(skip)
        placeSkip()
        NotificationCenter.default.addObserver(self, selector: #selector(cameForward), name: NSApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stepAside), name: NSApplication.didResignActiveNotification, object: nil)
    }

    // 메뉴 막대와 독까지 덮는다. 다른 앱으로 넘어가면 물러난다.
    @objc private func cameForward() { window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1) }
    @objc private func stepAside() { window.level = .normal }

    private func placeSkip() { skip.setFrameOrigin(NSPoint(x: window.frame.width - 54, y: window.frame.height - 74)) }

    // MARK: 시작과 끝

    func start() {
        app.closeAll()
        isRunning = true
        cameForward()
        window.alphaValue = 0
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        fade(to: 1, seconds: 0.7)
        Animate.appear(skip, delay: 3, scale: 1)
        // 화면이 뿌예지는 동안 노치가 늘어나기 시작한다
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            self?.greet(writes: true)
        }
        let timer = Timer(timeInterval: 0.1, target: self, selector: #selector(watch), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        watcher = timer
    }

    private func fade(to alpha: CGFloat, seconds: Double) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            window.animator().alphaValue = alpha
        }
    }

    func finish() {
        guard isRunning else { return }
        isRunning = false
        Prefs.store.set(true, forKey: "welcomed")
        NotificationCenter.default.removeObserver(self)
        watcher?.invalidate()
        watcher = nil
        app.closeAll()
        Animate.leave(skip, scale: 1, duration: 0.2) { self.skip.isHidden = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            self.fade(to: 0, seconds: 0.6)
            self.app.greet()
            try? await Task.sleep(nanoseconds: 800_000_000)
            self.window.orderOut(nil)
            self.askForPermissions()
            self.app.welcomeEnded(self)
        }
    }

    private func askForPermissions() {
        if Prefs[.replaceHUD] != wantsLevels {
            Prefs[.replaceHUD] = wantsLevels
            if wantsLevels { Prefs[.hud] = true }
            app.settings.onChange?()
        }
        if wantsAgenda { app.agenda.connect() }
    }

    // 모니터를 꽂거나 뺐을 때
    func fitScreen() {
        guard let notch = notch else { return }
        window.setFrame(notch.info.screen.frame, display: true)
        placeSkip()
        if step == .hello { greet(writes: false) } else { go(to: step) }
    }

    func next() {
        guard let after = Step(rawValue: step.rawValue + 1) else { return finish() }
        go(to: after)
    }

    private func back() {
        if let before = Step(rawValue: step.rawValue - 1), before.rawValue >= Step.widgets.rawValue { go(to: before) }
    }

    // MARK: 1. 인사

    // 늘어난 노치를 통째로 덮고 그 위에 쓴다. 덮은 것이 사라지면 아래에 있던 홈이 나타난다.
    private func greet(writes: Bool) {
        guard isRunning, step == .hello, let notch = notch else { return }
        let top = notch.info.size.height
        page = BlackView(frame: NSRect(x: 0, y: 0, width: Style.openWidth, height: top + 282))
        page.wantsLayer = true
        let hand = HandwritingView()
        hand.setFrameOrigin(NSPoint(x: ((page.bounds.width - hand.frame.width) / 2).rounded(), y: top + 14))
        page.addSubview(hand)
        hand.write(after: writes ? 0.55 : nil)

        let main = WelcomeButton(title: tr("시작하기", "Get Started"), isMain: true) { [weak self] in self?.next() }
        main.setFrameOrigin(NSPoint(x: ((page.bounds.width - main.frame.width) / 2).rounded(), y: page.bounds.height - 60))
        // 지금 쓰는 언어가 아닌 쪽으로 바꾼다
        let other = WelcomeButton(title: Prefs.isKorean ? "English" : "한국어", isMain: false) { [weak self] in self?.switchLanguage() }
        other.setFrameOrigin(NSPoint(x: page.bounds.width - other.frame.width - 16, y: page.bounds.height - 57))
        page.addSubview(main)
        page.addSubview(other)
        notch.showGuide(page, covers: true, isForward: true)
        // 다 쓸 때쯤 버튼이 나타난다
        if writes {
            for view in [main, other] { Animate.appear(view, delay: 2.9, scale: 1) }
            notch.open()
        } else {
            notch.openAtOnce()
        }
    }

    private func switchLanguage() {
        Prefs.language = Prefs.isKorean ? .english : .korean
        app.changeLanguage()            // 노치까지 새로 만들어진다
        greet(writes: false)
    }

    // 위젯 미리보기의 시계와 음악을 계속 새로 고친다
    @objc private func watch() {
        if step == .widgets { refreshers.forEach { $0() } }
    }

    // MARK: 단계 넘기기

    private func go(to new: Step) {
        let isForward = new.rawValue >= step.rawValue
        step = new
        refreshers = []
        actions = []
        let heights: [Step: CGFloat] = [.widgets: 214, .look: 224, .extras: 244]
        page = FlippedView(frame: NSRect(x: 0, y: 0, width: Style.openWidth, height: heights[new] ?? 0))
        page.wantsLayer = true
        switch new {
        case .widgets: pickWidgets()
        case .look: pickLook()
        default: extras()
        }
        buildButtons()
        refreshers.forEach { $0() }
        notch?.showGuide(page, covers: false, isForward: isForward)
        notch?.show(.home)
    }

    private func heading(_ text: String) {
        let line = NSBox(frame: NSRect(x: Style.margin, y: 0, width: page.bounds.width - Style.margin * 2, height: 1))
        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = Style.white(0.12)
        page.addSubview(line)
        page.addSubview(makeLabel(text, 17, .semibold, frame: NSRect(x: 120, y: 13, width: page.bounds.width - 240, height: 23), align: .center))
    }

    private func buildButtons() {
        let y = page.bounds.height - 54
        let main = WelcomeButton(title: step == .extras ? tr("완료", "Done") : tr("다음", "Continue"), isMain: true) { [weak self] in self?.next() }
        main.setFrameOrigin(NSPoint(x: ((page.bounds.width - main.frame.width) / 2).rounded(), y: y))
        page.addSubview(main)
        guard step != .widgets else { return }
        page.addSubview(PillButton(frame: NSRect(x: Style.margin, y: y + 2, width: 32, height: 32), symbol: "chevron.left", size: 12,
                                   help: tr("이전", "Back")) { [weak self] in self?.back() })
    }

    private func save() {
        app.settings.onChange?()
        refreshers.forEach { $0() }
    }

    // MARK: 3. 위젯 고르기

    private func pickWidgets() {
        heading(tr("위젯 고르기", "Pick your widgets"))
        let meter = SlotMeter(frame: NSRect(x: page.bounds.width - Style.margin - 76, y: 23, width: 76, height: 5))
        page.addSubview(meter)
        // 노치 안에서 한 줄에 모두 놓는다. 음악만 두 칸 너비다.
        let gap: CGFloat = 10
        let units = WidgetKind.allCases.reduce(0) { $0 + CGFloat($1.slots) }
        let unit = ((page.bounds.width - Style.margin * 2 - gap * (units - 1)) / units).rounded(.down)
        let scale = unit / 137
        var x = ((page.bounds.width - unit * units - gap * (units - 1)) / 2).rounded()
        var cells: [(kind: WidgetKind, view: GalleryCell)] = []
        for kind in WidgetKind.allCases {
            let wide = unit * CGFloat(kind.slots) + gap * CGFloat(kind.slots - 1)
            let cell = GalleryCell(frame: NSRect(x: x, y: 48, width: wide, height: Style.pageHeight * scale + 20), kind: kind,
                                   context: app.settings.context, scale: scale) { [weak self] in
                guard Prefs.toggleWidget(kind) else { return NSSound.beep() }
                self?.save()
            }
            cells.append((kind, cell))
            page.addSubview(cell)
            x += wide + gap
        }
        refreshers.append {
            let chosen = Prefs.visibleWidgets
            let used = chosen.reduce(0) { $0 + $1.slots }
            meter.used = used
            for cell in cells {
                cell.view.refresh()
                cell.view.show(isUsed: chosen.contains(cell.kind), fits: used + cell.kind.slots <= WidgetKind.slotCount)
            }
        }
    }

    // MARK: 4. 꾸미기

    private func pickLook() {
        heading(tr("꾸미기", "Make it yours"))
        let spacing: CGFloat = 38
        let count = CGFloat(Prefs.accents.count)
        let palette = FlippedView(frame: NSRect(x: 24, y: 58, width: spacing * count, height: 32))
        for (index, name) in Prefs.accentNames.enumerated() {
            let dot = ColorDot(frame: NSRect(x: CGFloat(index) * spacing + 3, y: 0, width: 32, height: 32))
            dot.color = Prefs.accents[index]
            dot.toolTip = name
            dot.setAccessibilityElement(true)
            dot.setAccessibilityRole(.button)
            dot.setAccessibilityLabel(name)
            dot.onClick = { [weak self] in
                Prefs.accentIndex = index
                self?.save()
                // 강조 색이 가장 잘 보이는 화면을 보여 준다
                if Prefs[.timer] { self?.notch?.show(.timer) }
            }
            refreshers.append { dot.isOn = Prefs.accentIndex == index }
            palette.addSubview(dot)
        }
        page.addSubview(palette)

        for (index, name) in Prefs.Look.calendarStyle.names.enumerated() {
            let widget = CalendarWidget(kind: .calendar, context: app.settings.context)
            widget.fixedStyle = index
            let preview = WidgetPreview(widget: widget, scale: 0.47)
            preview.frame = NSRect(x: 9, y: 9, width: 142, height: 69)
            let cell = LookCell(frame: NSRect(x: page.bounds.width - Style.margin - 332 + CGFloat(index) * 172, y: 48, width: 160, height: 107), title: name,
                                pictureHeight: 87, picture: preview, refresh: { preview.refresh() }) { [weak self] in
                Prefs[.calendarStyle] = index
                self?.save()
                self?.notch?.show(.home)
            }
            refreshers.append { cell.refresh(isChosen: Prefs[.calendarStyle] == index) }
            page.addSubview(cell)
        }

        let motion = NSSegmentedControl(labels: Prefs.Motion.allCases.map { $0.name }, trackingMode: .selectOne, target: nil, action: nil)
        motion.sizeToFit()
        motion.setFrameOrigin(NSPoint(x: (24 + spacing * count / 2 - motion.frame.width / 2).rounded(), y: 113))
        motion.setAccessibilityLabel(tr("펼치는 느낌", "Motion"))
        connect(motion) { [weak self, weak motion] in
            guard let index = motion?.selectedSegment, let choice = Prefs.Motion(rawValue: index) else { return }
            Prefs.motion = choice
            self?.save()
            self?.notch?.replay()
        }
        refreshers.append {
            motion.selectedSegment = Prefs.motion.rawValue
            motion.selectedSegmentBezelColor = Style.accent        // 노치 창은 늘 비활성이라 색을 직접 준다
        }
        page.addSubview(motion)
    }

    private func connect(_ control: NSControl, _ action: @escaping @MainActor () -> Void) {
        let box = ActionBox(action)
        actions.append(box)
        control.target = box
        control.action = #selector(ActionBox.fire)
    }

    // MARK: 5. 마지막으로

    private func extras() {
        heading(tr("마지막으로", "One last thing"))
        let login = makeSwitch(tr("로그인할 때 켜기", "Open at login"), { Installer.opensAtLogin }) { Installer.opensAtLogin = $0 }
        let levels = makeSwitch(tr("맥의 밝기·음량 표시 대신하기", "Replace the brightness and volume display"),
                                { [weak self] in self?.wantsLevels == true }) { [weak self] in self?.wantsLevels = $0 }
        let agenda = app.agenda
        let events = makeSwitch(tr("캘린더의 다음 일정 보기", "Show your next calendar event"),
                                { [weak self] in agenda.isAllowed || self?.wantsAgenda == true }) { [weak self] in self?.wantsAgenda = $0 }
        page.addSubview(SettingsGroup(x: Style.margin, y: 48, width: page.bounds.width - Style.margin * 2, rows: [login, levels, events].map {
            SettingsGroup.Row(title: $0.accessibilityLabel() ?? "", note: nil, control: $0)
        }))
    }

    private func makeSwitch(_ name: String, _ value: @escaping () -> Bool, _ change: @escaping @MainActor (Bool) -> Void) -> NSSwitch {
        let control = NSSwitch(frame: NSRect(x: 0, y: 0, width: 38, height: 22))
        control.setAccessibilityLabel(name)
        connect(control) { [weak control] in
            change(control?.state == .on)
            control?.state = value() ? .on : .off
        }
        refreshers.append {
            let state: NSControl.StateValue = value() ? .on : .off
            if control.state != state { control.state = state }
        }
        return control
    }

    #if DEMO
    private func find(_ name: String) -> NSView? {
        func look(_ view: NSView) -> NSView? {
            if view.isHidden { return nil }
            if view.accessibilityLabel() == name, view is Clickable || view is NSControl { return view }
            for child in view.subviews.reversed() { if let found = look(child) { return found } }
            return nil
        }
        return (page.window == nil ? nil : look(page)) ?? look(glass)
    }

    // 이름이 같은 부품의 자리. 화면 왼쪽 위가 (0, 0)이다.
    func place(of name: String) -> NSRect? {
        guard let view = find(name), let home = view.window else { return nil }
        let box = home.convertToScreen(view.convert(view.bounds, to: nil))
        return NSRect(x: box.minX - window.frame.minX, y: window.frame.maxY - box.maxY, width: box.width, height: box.height)
    }

    // 진짜 마우스로 누른 것처럼 누른다
    func press(_ name: String, at part: CGFloat = 0.5) -> Bool {
        guard let view = find(name), let home = view.window else { return false }
        let box = view.convert(view.bounds, to: nil)
        Demo.press(home, at: NSPoint(x: box.minX + box.width * part, y: box.midY))
        return true
    }
    #endif
}
