import AppKit

// MARK: - 설정 창 (노치와 따로 뜨는 보통 창)

final class SettingsWindowController: NSWindowController {
    var onChange: (() -> Void)?             // 설정이 바뀔 때마다 불린다
    var onLevelPreview: (() -> Void)?       // HUD를 꾸미면 노치에 한 번 띄워 본다
    var onMotionPreview: (() -> Void)?      // 움직임을 바꾸면 노치가 한 번 시범을 보인다
    var onWelcome: (() -> Void)?            // 처음 안내를 다시 보여 준다
    var onLanguage: (() -> Void)?           // 언어를 바꾸면 이 창까지 새로 만들어야 한다

    // 왼쪽 목록. 여기 적은 순서대로 나오고, 비슷한 것끼리 네 묶음으로 나눈다.
    enum Section: Int, CaseIterable {
        case general, displays
        case layout, look
        case music, levels, tools, alerts
        case tips, about

        var startsGroup: Bool { [.layout, .music, .tips].contains(self) }
        var title: String {
            [tr("일반", "General"), tr("디스플레이", "Displays"), tr("화면 구성", "Layout"), tr("모양", "Appearance"), tr("음악", "Music"), tr("밝기와 음량", "Brightness & Volume"), tr("도구", "Tools"), tr("알림", "Alerts"), tr("숨은 기능", "Hidden Gems"), tr("정보", "About")][rawValue]
        }
        var symbol: String {
            ["gearshape.fill", "display.2", "rectangle.3.group.fill", "paintpalette.fill", "music.note", "sun.max.fill",
             "wrench.and.screwdriver.fill", "bell.fill", "sparkles", "info.circle.fill"][rawValue]
        }
        var color: NSColor {
            [.systemGray, .systemBlue, .systemIndigo, .systemPurple, .systemPink, .systemYellow, .systemOrange, .systemRed,
             .systemTeal, .systemGray][rawValue]
        }
    }
    private(set) var section = Section.general

    private static let size = NSSize(width: 680, height: 590)
    private static let sidebarWidth: CGFloat = 200
    private static let pickerWidth: CGFloat = 190
    private var actions: [ActionBox] = []
    private var items: [SidebarItem] = []
    private var pages: [NSScrollView] = []
    private var dots: [ColorDot] = []
    private let editor: WidgetEditor
    private let tabEditor = TabEditor(origin: .zero)
    let context: WidgetContext
    private let updater: Updater
    private let updateLabel = makeLabel("", 12, .regular, .secondaryLabelColor, frame: NSRect(x: 0, y: 5, width: 170, height: 17), align: .right)
    private var updateButton: NSButton!
    private let displayList = FlippedView()         // 연결된 화면 목록
    private weak var displayPage: FlippedView?
    var onRestart: (() -> Void)?
    private var refreshAccess: () -> Void = {}
    private var waves: [WaveView] = []              // 음악 화면에서 움직이는 막대 견본
    private var refreshers: [() -> Void] = []       // 저장된 값을 화면에 다시 보여 주는 일들

    init(title: String, context: WidgetContext, updater: Updater) {
        self.updater = updater
        self.context = context
        editor = WidgetEditor(origin: .zero, context: context)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        super.init(window: window)
        build(in: window)
        select(.general)
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func show(section: Section? = nil) {
        reload()
        showDisplays()
        if let section = section { select(section) }
        NSApplication.shared.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    // 보고 있는 화면의 미리보기만 움직이게 한다
    func refreshPreviews() {
        guard window?.isVisible == true else { return }
        if section == .layout { editor.refresh() }
        if section == .levels { refreshAccess() }
        if section == .music { waves.forEach { $0.isMoving = true } }
    }

    func showUpdate() {
        updateLabel.stringValue = updater.message
        updateButton.isEnabled = updater.state != .installing && updater.state != .checking
        if case .found = updater.state { updateButton.title = tr("업데이트", "Update") } else { updateButton.title = tr("지금 확인", "Check Now") }
    }

    // 다른 곳에서 바뀐 값을 다시 읽는다
    private func reload() {
        refreshers.forEach { $0() }
        for (index, dot) in dots.enumerated() { dot.isOn = index == Prefs.accentIndex }
        editor.reload()
        tabEditor.reload()
        showUpdate()
    }

    // MARK: 화면 구성

    private func build(in window: NSWindow) {
        let root = FlippedView(frame: NSRect(origin: .zero, size: Self.size))
        root.wantsLayer = true
        let base = NSVisualEffectView(frame: root.bounds)
        base.material = .windowBackground
        base.blendingMode = .behindWindow
        let sidebar = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: Self.sidebarWidth, height: Self.size.height))
        sidebar.material = .sidebar
        sidebar.blendingMode = .behindWindow
        root.addSubview(base)
        root.addSubview(sidebar)
        window.contentView = root

        var y: CGFloat = 52
        for section in Section.allCases {
            if section.startsGroup { y += 14 }
            let item = SidebarItem(frame: NSRect(x: 10, y: y, width: Self.sidebarWidth - 20, height: 30),
                                   symbol: section.symbol, color: section.color, title: section.title) { [weak self] in
                self?.select(section)
            }
            y += 32
            items.append(item)
            // 내용이 길면 위아래로 넘겨 볼 수 있게 한다
            let scroll = NSScrollView(frame: NSRect(x: Self.sidebarWidth, y: 0, width: Self.size.width - Self.sidebarWidth,
                                                    height: Self.size.height))
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            scroll.automaticallyAdjustsContentInsets = false
            scroll.documentView = page(section, blocks(for: section))
            pages.append(scroll)
            root.addSubview(item)
            root.addSubview(scroll)
        }
        displayPage = pages[Section.displays.rawValue].documentView as? FlippedView
        showDisplays()
        let quit = SidebarItem(frame: NSRect(x: 10, y: Self.size.height - 42, width: Self.sidebarWidth - 20, height: 30),
                               symbol: "power", color: .systemRed, title: tr("Teum 끄기", "Quit Teum")) { NSApplication.shared.terminate(nil) }
        root.addSubview(quit)
    }

    private func select(_ chosen: Section) {
        section = chosen
        reload()
        for (index, item) in items.enumerated() { item.setSelected(index == chosen.rawValue) }
        for (index, page) in pages.enumerated() where page.isHidden != (index != chosen.rawValue) {
            page.isHidden = index != chosen.rawValue
        }
    }

    // 한 쪽을 이루는 덩어리. 제목은 덩어리 위에 작게 적고, 도움말은 그 옆에 흐리게 붙인다.
    private struct Block {
        var title: String?
        var hint: String?
        let view: NSView
        var gap: CGFloat = 20           // 다음 덩어리까지의 거리
    }

    private func rows(_ title: String? = nil, _ rows: [SettingsGroup.Row]) -> Block {
        Block(title: title, view: SettingsGroup(x: 0, y: 0, width: 440, rows: rows))
    }

    // 모양 견본을 한 줄에 나란히 놓고 하나를 고르게 한다
    private func samples(_ title: String? = nil, _ look: Prefs.Look, height: CGFloat,
                         picture: (Int, CGFloat) -> (NSView, () -> Void)) -> Block {
        let names = look.names
        let width = (440 - CGFloat(names.count - 1) * 10) / CGFloat(names.count)
        let holder = FlippedView(frame: NSRect(x: 0, y: 0, width: 440, height: height + 20))
        for (index, name) in names.enumerated() {
            let (view, refresh) = picture(index, width)
            let cell = LookCell(frame: NSRect(x: CGFloat(index) * (width + 10), y: 0, width: width, height: height + 20),
                                title: name, pictureHeight: height, picture: view, refresh: refresh) { [weak self] in
                self?.choose(look, index)
            }
            refreshers.append { cell.refresh(isChosen: Prefs[look] == index) }
            holder.addSubview(cell)
        }
        return Block(title: title, view: holder)
    }

    // 덩어리들을 위에서부터 차례로 쌓아 한 쪽을 만든다
    private func page(_ section: Section, _ blocks: [Block]) -> FlippedView {
        let page = FlippedView(frame: NSRect(x: 0, y: 0, width: Self.size.width - Self.sidebarWidth, height: Self.size.height))
        page.addSubview(makeLabel(section.title, 20, .bold, .labelColor, frame: NSRect(x: 22, y: 18, width: 300, height: 28)))
        var y: CGFloat = 62
        for block in blocks {
            if let title = block.title {
                let label = makeLabel(title, 12, .semibold, .secondaryLabelColor, frame: NSRect(x: 22, y: y, width: 436, height: 17))
                page.addSubview(label)
                if let hint = block.hint {
                    let x = 22 + textWidth(label) + 8
                    page.addSubview(makeLabel(hint, 11, .regular, .secondaryLabelColor,
                                              frame: NSRect(x: x, y: y + 1, width: 458 - x, height: 16)))
                }
                y += 23
            }
            block.view.setFrameOrigin(NSPoint(x: 20, y: y))
            page.addSubview(block.view)
            y += block.view.frame.height + block.gap
        }
        page.setFrameSize(NSSize(width: page.frame.width, height: max(y, Self.size.height)))
        return page
    }

    private func toggle(_ flag: Prefs.Flag, _ title: String, _ note: String? = nil) -> SettingsGroup.Row {
        let control = NSSwitch(frame: NSRect(x: 0, y: 0, width: 38, height: 22))
        control.state = Prefs[flag] ? .on : .off
        control.setAccessibilityLabel(title)
        connect(control) { [weak self, weak control] in
            Prefs[flag] = control?.state == .on
            self?.onChange?()
        }
        refreshers.append { control.state = Prefs[flag] ? .on : .off }
        return SettingsGroup.Row(title: title, note: note, control: control)
    }

    // 막대와 현재 값을 나란히 놓은 조절 칸
    private func slider(_ number: Prefs.Number, _ title: String, _ note: String? = nil, previews: Bool = false) -> SettingsGroup.Row {
        let holder = FlippedView(frame: NSRect(x: 0, y: 0, width: 230, height: 24))
        let bar = NSSlider(value: Double(Prefs[number]), minValue: number.range.lowerBound, maxValue: number.range.upperBound,
                           target: nil, action: nil)
        bar.frame = NSRect(x: 0, y: 0, width: 172, height: 24)
        bar.isContinuous = !previews            // 시범을 보여 주는 설정은 손을 뗐을 때 한 번만 반응한다
        bar.setAccessibilityLabel(title)
        let label = makeLabel(number.text(Double(Prefs[number])), 12, .regular, .secondaryLabelColor,
                              frame: NSRect(x: 176, y: 4, width: 54, height: 16), align: .right)
        connect(bar) { [weak self, weak bar] in
            guard let bar = bar else { return }
            Prefs[number] = CGFloat(bar.doubleValue)
            label.stringValue = number.text(bar.doubleValue)
            self?.onChange?()
            if previews { self?.onMotionPreview?() }
        }
        refreshers.append {
            bar.doubleValue = Double(Prefs[number])
            label.stringValue = number.text(Double(Prefs[number]))
        }
        holder.addSubview(bar)
        holder.addSubview(label)
        return SettingsGroup.Row(title: title, note: note, control: holder)
    }

    private func button(_ title: String, action: @escaping @MainActor () -> Void) -> NSButton {
        let button = NSButton(title: title, target: nil, action: nil)
        button.bezelStyle = .rounded
        button.sizeToFit()
        connect(button, action)
        return button
    }

    private func connect(_ control: NSControl, _ action: @escaping @MainActor () -> Void) {
        let box = ActionBox(action)
        actions.append(box)
        control.target = box
        control.action = #selector(ActionBox.fire)
    }

    // MARK: 각 화면

    private func blocks(for section: Section) -> [Block] {
        switch section {
        case .general: return generalPage()
        case .displays: return displaysPage()
        case .layout: return layoutPage()
        case .look: return lookPage()
        case .music: return musicPage()
        case .levels: return levelsPage()
        case .tools: return toolsPage()
        case .alerts: return alertsPage()
        case .tips: return tipsPage()
        case .about: return aboutPage()
        }
    }

    private func generalPage() -> [Block] {
        let language = SettingsGroup.Row(title: tr("언어 (Language)", "Language"), note: nil,
                                         control: picker(Prefs.Language.allCases.map { $0.name },
                                                         selected: { Prefs.language.rawValue }) { [weak self] in
            Prefs.language = Prefs.Language(rawValue: $0) ?? .system
            // 누른 메뉴가 닫힌 다음에 창을 새로 만든다
            Task { @MainActor [weak self] in self?.onLanguage?() }
        })
        var basics = [language, toggle(.clock24, tr("24시간제로 보기", "24-hour clock"))]
        if Installer.isInstalled {
            let login = NSSwitch(frame: NSRect(x: 0, y: 0, width: 38, height: 22))
            connect(login) { [weak login] in
                Installer.opensAtLogin = login?.state == .on
                login?.state = Installer.opensAtLogin ? .on : .off
            }
            refreshers.append { login.state = Installer.opensAtLogin ? .on : .off }
            basics.append(SettingsGroup.Row(title: tr("로그인할 때 자동으로 켜기", "Open at login"), note: nil, control: login))
        }
        return [
            rows(nil, basics),
            rows(tr("노치 펼치기", "Opening the notch"), [
                toggle(.hoverToOpen, tr("마우스를 갖다 대면 펼치기", "Open on hover")),
                SettingsGroup.Row(title: tr("단축키로 열고 닫기", "Keyboard shortcut"), note: nil,
                                  control: picker(HotKey.Choice.allCases.map { $0.name }, selected: { Prefs.hotKey.rawValue }) {
                                      Prefs.hotKey = HotKey.Choice(rawValue: $0) ?? .none
                                  }),
                toggle(.gestures, tr("두 손가락으로 쓸어서 조작하기", "Two-finger swipes"), tr("아래로 펼치기, 옆으로 탭 변경", "Swipe down to open, sideways to change tabs.")),
                toggle(.haptics, tr("트랙패드 진동", "Trackpad haptics")),
            ]),
            rows(nil, [toggle(.keepAwake, tr("맥이 잠들지 않게 하기", "Keep this Mac awake"))]),
        ]
    }

    // 연결된 화면 목록은 모니터를 꽂고 뺄 때마다 달라지므로 따로 다시 그린다
    private func displaysPage() -> [Block] {
        [
            rows(nil, [
                SettingsGroup.Row(title: tr("노치를 띄울 화면", "Show the notch on"), note: nil,
                                  control: picker(Prefs.DisplayMode.allCases.map { $0.name },
                                                  selected: { Prefs.displayMode.rawValue }) { [weak self] in
                    let mode = Prefs.DisplayMode(rawValue: $0) ?? .automatic
                    // 직접 고르기를 처음 누르면 지금 떠 있는 화면부터 켜 둔다
                    if mode == .chosen { Prefs.chosenDisplays = Displays.wanted().map { $0.displayKey } }
                    Prefs.displayMode = mode
                    self?.showDisplays()
                }),
                toggle(.stayFixed, tr("화면을 넘겨도 제자리에 두기", "Stay in place between spaces"), tr("전체 화면 앱에서도 노치 고정", "The notch won't slide away with full-screen apps.")),
            ]),
            Block(title: tr("연결된 화면", "Connected screens"), view: displayList),
        ]
    }

    func showDisplays() {
        displayList.subviews.forEach { $0.removeFromSuperview() }
        let shown = Displays.wanted().map { $0.displayKey }
        let group = SettingsGroup(x: 0, y: 0, width: 440, rows: NSScreen.screens.map { screen in
            let size = "\(Int(screen.frame.width)) × \(Int(screen.frame.height))"
            return SettingsGroup.Row(title: screen.localizedName, note: screen.hasNotch ? size + tr(" · 노치 있음", " · has a notch") : size,
                                     control: displaySwitch(for: screen, isOn: shown.contains(screen.displayKey)))
        })
        displayList.addSubview(group)
        displayList.setFrameSize(group.frame.size)
        guard let page = displayPage else { return }
        page.setFrameSize(NSSize(width: page.frame.width, height: max(displayList.frame.maxY + 20, Self.size.height)))
    }

    // 하나라도 직접 바꾸면 '직접 고르기'로 넘어간다
    private func displaySwitch(for screen: NSScreen, isOn: Bool) -> NSSwitch {
        let key = screen.displayKey
        let control = NSSwitch(frame: NSRect(x: 0, y: 0, width: 38, height: 22))
        control.state = isOn ? .on : .off
        control.setAccessibilityLabel(screen.localizedName)
        connect(control) { [weak self, weak control] in
            var on = Displays.wanted().map { $0.displayKey }.filter { $0 != key }
            if control?.state == .on { on.append(key) }
            guard !on.isEmpty else {
                NSSound.beep()          // 적어도 한 화면에는 떠 있어야 한다
                control?.state = .on
                return
            }
            // 지금 빠져 있는 모니터의 선택은 그대로 둔다
            let connected = NSScreen.screens.map { $0.displayKey }
            let away = Prefs.displayMode == .chosen ? Prefs.chosenDisplays.filter { !connected.contains($0) } : []
            Prefs.chosenDisplays = on + away
            Prefs.displayMode = .chosen
            self?.onChange?()
            self?.reload()
        }
        return control
    }

    private func layoutPage() -> [Block] {
        let names = Prefs.IdleItem.allCases.map { $0.name }
        editor.onChange = { [weak self] in self?.onChange?() }
        tabEditor.onChange = { [weak self] in
            self?.reload()
            self?.onChange?()
        }
        return [
            Block(title: tr("위쪽 탭", "Tabs"), hint: tr("클릭으로 켜고 끄기, 드래그로 순서 변경", "Click to turn on or off, drag to reorder."), view: tabEditor),
            Block(title: tr("홈 화면 위젯", "Home widgets"), hint: tr("아래에서 추가, 드래그로 순서 변경", "Add from below, drag to reorder."), view: editor, gap: 26),
            rows(tr("노치 양옆", "Beside the notch"), [
                SettingsGroup.Row(title: tr("접었을 때 왼쪽", "Left when closed"), note: nil,
                                  control: picker(names, selected: { Prefs.idleLeft.rawValue }) {
                                      Prefs.idleLeft = Prefs.IdleItem(rawValue: $0) ?? .none
                                  }),
                SettingsGroup.Row(title: tr("접었을 때 오른쪽", "Right when closed"), note: nil,
                                  control: picker(names, selected: { Prefs.idleRight.rawValue }) {
                                      Prefs.idleRight = Prefs.IdleItem(rawValue: $0) ?? .none
                                  }),
                SettingsGroup.Row(title: tr("펼쳤을 때 배터리", "Battery when open"), note: nil,
                                  control: picker(Prefs.BatteryStyle.allCases.map { $0.name },
                                                  selected: { Prefs.batteryStyle.rawValue }) { [weak self] in
                    Prefs.batteryStyle = Prefs.BatteryStyle(rawValue: $0) ?? .both
                    self?.tabEditor.reload()
                }),
            ]),
        ]
    }

    private func lookPage() -> [Block] {
        let motion = NSSegmentedControl(labels: Prefs.Motion.allCases.map { $0.name }, trackingMode: .selectOne,
                                        target: nil, action: nil)
        motion.sizeToFit()
        motion.selectedSegment = Prefs.motion.rawValue
        connect(motion) { [weak self, weak motion] in
            guard let index = motion?.selectedSegment, let choice = Prefs.Motion(rawValue: index) else { return }
            Prefs.motion = choice
            self?.onMotionPreview?()
        }
        refreshers.append { motion.selectedSegment = Prefs.motion.rawValue }

        let context = self.context
        return [
            rows(tr("색과 움직임", "Color and motion"), [
                SettingsGroup.Row(title: tr("강조 색", "Accent"), note: nil, control: accentPalette()),
                SettingsGroup.Row(title: tr("펼치는 느낌", "Motion"), note: nil, control: motion),
                slider(.speed, tr("펼치는 속도", "Speed"), previews: true),
                toggle(.shadow, tr("그림자", "Shadow")),
            ]),
            samples(tr("달력", "Calendar"), .calendarStyle, height: 108) { index, width in
                let widget = CalendarWidget(kind: .calendar, context: context)
                widget.fixedStyle = index
                let preview = WidgetPreview(widget: widget, scale: 0.6)
                preview.frame = NSRect(x: 12, y: 11, width: width - 24, height: 86)
                return (preview, { preview.refresh() })
            },
            samples(tr("위젯 배경", "Widget background"), .cardStyle, height: 52) { index, width in
                let sample = SampleView(frame: NSRect(x: 14, y: 10, width: width - 28, height: 32), kind: .card(index))
                return (sample, { sample.needsDisplay = true })
            },
            samples(tr("노치 테두리", "Notch edge"), .edgeStyle, height: 46) { index, width in
                let sample = SampleView(frame: NSRect(x: 18, y: 1, width: width - 36, height: 28), kind: .edge(index))
                return (sample, { sample.needsDisplay = true })
            },
        ]
    }

    private func accentPalette() -> NSView {
        let palette = FlippedView(frame: NSRect(x: 0, y: 0, width: CGFloat(Prefs.accents.count) * 28, height: 26))
        for (index, name) in Prefs.accentNames.enumerated() {
            let dot = ColorDot(frame: NSRect(x: CGFloat(index) * 28 + 2, y: 0, width: 26, height: 26))
            dot.color = Prefs.accents[index]
            dot.bounces = false
            dot.isOn = index == Prefs.accentIndex
            dot.toolTip = name
            dot.setAccessibilityElement(true)
            dot.setAccessibilityRole(.button)
            dot.setAccessibilityLabel(name)
            dot.onClick = { [weak self] in
                Prefs.accentIndex = index
                self?.dots.enumerated().forEach { $0.element.isOn = $0.offset == index }
                self?.onChange?()
            }
            dots.append(dot)
            palette.addSubview(dot)
        }
        return palette
    }

    private func musicPage() -> [Block] {
        let source = picker(Prefs.Source.allCases.map { $0.name }, selected: { Prefs.source.rawValue }) {
            Prefs.source = Prefs.Source(rawValue: $0) ?? .automatic
        }
        let bars = samples(tr("막대 모양", "Bar style"), .waveStyle, height: 44) { index, width in
            let wave = WaveView(frame: NSRect(x: width / 2 - 15, y: 11, width: 30, height: 22))
            wave.style = index
            waves.append(wave)
            return (wave, { wave.color = Theme.albumTint })
        }
        return [
            rows(nil, [
                toggle(.music, tr("음악 기능 쓰기", "Use music")),
                SettingsGroup.Row(title: tr("음악 앱", "Music app"), note: nil, control: source),
                toggle(.liveMusic, tr("접힌 노치에 앨범과 막대 표시", "Show in the closed notch")),
            ]),
            rows(tr("앨범", "Album"), [
                toggle(.artwork, tr("앨범 사진 찾기", "Find album art"), tr("곡 제목과 가수를 Apple 음악 검색으로 전송", "Sends the title and artist to Apple's music search.")),
                toggle(.glow, tr("앨범 색으로 배경 물들이기", "Tint the background with album colors")),
            ]),
            bars,
        ]
    }

    private func levelsPage() -> [Block] {
        var hide = [toggle(.replaceHUD, tr("맥 기본 표시 숨기기", "Hide the Mac's own display"), tr("손쉬운 사용 권한 필요", "Needs Accessibility access."))]
        let access = button(tr("설정 열기", "Open Settings")) { [weak self] in
            MediaKeys.askFreshCopy { isAllowed in
                // 이미 허용했는데 켜져 있는 Teum만 모르고 있을 때
                if isAllowed { self?.onRestart?(); return }
                // 목록에는 켜져 있어도 예전 버전에 준 것이라 통하지 않을 수 있다. Teum의 기록만 지우고 새로 올린다.
                Installer.forgetAccess()
                _ = MediaKeys.askPermission(prompt: true)
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        refreshAccess = { [weak access] in
            let isAllowed = MediaKeys.askPermission(prompt: false)
            access?.title = isAllowed ? tr("허용됨", "Allowed") : tr("설정 열기", "Open Settings")
            access?.isEnabled = !isAllowed
        }
        refreshAccess()
        hide.append(SettingsGroup.Row(title: tr("손쉬운 사용 권한", "Accessibility access"), note: tr("목록에서 Teum 켜기", "Turn on Teum in the list."), control: access))
        let preview = LevelPreview(frame: NSRect(x: 0, y: 0, width: 440, height: 56))
        refreshers.append { preview.refresh() }
        var bars = samples(nil, .barStyle, height: 38) { index, width in
            let bar = LevelBar(frame: NSRect(x: 16, y: 9, width: width - 32, height: 20))
            bar.style = index
            bar.set(0.7, animated: false)
            return (bar, { bar.needsDisplay = true })
        }
        bars.gap = 14
        return [
            rows(nil, [toggle(.hud, tr("밝기와 음량을 노치에 표시", "Show brightness and volume in the notch")), toggle(.hudPercent, tr("퍼센트 숫자도 보여 주기", "Show the percentage"))] + hide),
            Block(title: tr("막대 모양", "Bar style"), view: preview, gap: 12),
            bars,
            Block(view: themeDots()),
        ]
    }

    // 막대의 색 조합
    private func themeDots() -> NSView {
        let holder = FlippedView(frame: NSRect(x: 0, y: 0, width: 440, height: 54))
        for (index, theme) in Theme.all.enumerated() {
            let dot = ThemeDot(frame: NSRect(x: CGFloat(index) * 55, y: 0, width: 55, height: 36))
            dot.theme = index
            dot.bounces = false
            dot.toolTip = theme.name
            dot.setAccessibilityElement(true)
            dot.setAccessibilityRole(.button)
            dot.setAccessibilityLabel(theme.name)
            dot.onClick = { [weak self] in self?.choose(.barTheme, index) }
            refreshers.append {
                dot.isOn = Prefs[.barTheme] == index
                dot.needsDisplay = true
            }
            holder.addSubview(dot)
            holder.addSubview(makeLabel(theme.name, 10.5, .regular, .labelColor,
                                        frame: NSRect(x: CGFloat(index) * 55 - 2, y: 39, width: 59, height: 14), align: .center))
        }
        return holder
    }

    private func toolsPage() -> [Block] {
        let sound = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: Self.pickerWidth, height: 26), pullsDown: false)
        sound.addItems(withTitles: Prefs.soundNames)
        let show = { sound.selectItem(at: Prefs.sounds.firstIndex(of: Prefs.sound) ?? 0) }
        show()
        connect(sound) { [weak sound] in
            guard let index = sound?.indexOfSelectedItem, Prefs.sounds.indices.contains(index) else { return }
            Prefs.sound = Prefs.sounds[index]
            NSSound(named: Prefs.sound)?.play()
        }
        refreshers.append(show)
        return [
            rows(tr("타이머", "Timer"), [
                slider(.timerMinutes, tr("기본 시간", "Default time")),
                SettingsGroup.Row(title: tr("끝날 때 소리", "Sound when done"), note: nil, control: sound),
                toggle(.openWhenDone, tr("끝나면 노치 펼치기", "Open the notch when done")),
            ]),
            rows(tr("보관함", "Shelf"), [
                toggle(.screenshots, tr("스크린샷을 찍으면 담기", "Add new screenshots")),
                toggle(.removeAfterDrag, tr("꺼낸 파일은 목록에서 빼기", "Remove files after dragging them out"), tr("원본 파일은 그대로 유지", "Original files always stay where they are.")),
            ]),
            rows(tr("메모와 클립보드", "Notes and clipboard"), [
                slider(.memoSize, tr("메모 글자 크기", "Notes text size")),
                toggle(.clipboard, tr("클립보드 기록하기", "Keep clipboard history"), tr("앱 종료 시 삭제, 암호 앱에서 복사한 내용 제외", "Cleared when you quit. Password apps are skipped.")),
            ]),
            rows(tr("거울", "Mirror"), [toggle(.mirrorFlip, tr("거울처럼 좌우 뒤집기", "Flip like a real mirror"))]),
        ]
    }

    private func alertsPage() -> [Block] {
        [
            rows(tr("노치에 잠깐 보여 주기", "Show briefly in the notch"), [
                toggle(.peek, tr("곡이 바뀌면 제목", "Song title when it changes")),
                toggle(.earphones, tr("이어폰을 연결하면 이름과 배터리", "Headphones and battery when they connect")),
                toggle(.power, tr("충전 시작, 충전 완료, 배터리 부족", "Charging, fully charged and low battery")),
                toggle(.keyboard, tr("입력 언어와 Caps Lock", "Input language and Caps Lock")),
                toggle(.agendaAlert, tr("일정 10분 전에 알림", "Events 10 minutes ahead")),
            ]),
            rows(tr("일정", "Events"), [
                SettingsGroup.Row(title: tr("맥 캘린더", "Mac calendar"), note: tr("읽기 전용, 외부 전송 없음", "Only reads your events. Nothing is changed or sent."),
                                  control: button(tr("연결…", "Connect…")) { [weak self] in self?.context.agenda.connect() }),
            ]),
        ]
    }

    // 써 보지 않으면 모를 기능들
    private func tipsPage() -> [Block] {
        func tip(_ symbol: String, _ title: String, _ note: String) -> SettingsGroup.Row {
            SettingsGroup.Row(title: title, note: note, control: makeIcon(symbol, 16, .secondaryLabelColor, frame: NSRect(x: 0, y: 0, width: 30, height: 24)))
        }
        return [
            rows(tr("접힌 노치에서", "On the closed notch"), [
                tip("hand.draw.fill", tr("옆으로 쓸어 곡 넘기기", "Swipe sideways to change songs"), tr("왼쪽은 다음 곡, 오른쪽은 이전 곡", "Left for next, right for previous.")),
                tip("playpause.fill", tr("⌥ 클릭으로 재생, 일시 정지", "⌥-click to play or pause"), tr("노치를 펼치지 않고 바로", "No need to open it.")),
                tip("arrow.down.doc.fill", tr("파일을 끌어오면 자동으로 열림", "Drag a file near and it opens"), tr("보관함에 담기, AirDrop으로 보내기", "Keep it on the shelf or AirDrop it.")),
            ]),
            rows(tr("펼친 노치에서", "In the open notch"), [
                tip("text.viewfinder", tr("사진 속 글자 복사", "Copy text out of pictures"), tr("보관함 사진의 왼쪽 아래 버튼", "The button on any picture in the shelf.")),
                tip("paintpalette.fill", tr("복사한 색 미리 보기와 변환", "See and convert copied colors"), "#FF6B7D ↔ rgb(255, 107, 125)"),
                tip("equal.square.fill", tr("복사한 계산식 자동 계산", "Copy a sum, get the answer"), "12,500 * 3 + 800"),
                tip("timer", tr("타이머를 쓸어 시간 맞추기", "Scroll on the timer to set it"), tr("분이나 초를 고른 다음 위아래로", "Pick minutes or seconds first.")),
                tip("video.fill", tr("회의 바로 참여", "Join meetings in one click"), tr("Zoom, Meet, Teams 시작 10분 전부터 다음 일정 위젯 클릭", "Click Next Event when a Zoom, Meet or Teams call is near.")),
            ]),
        ]
    }

    private func aboutPage() -> [Block] {
        // 아이콘과 버전, 그 오른쪽에 업데이트 버튼
        let top = FlippedView(frame: NSRect(x: 0, y: 0, width: 440, height: 64))
        let icon = NSImageView(frame: NSRect(x: 0, y: 0, width: 64, height: 64))
        icon.image = AppIcon.png(pixels: 128).flatMap { NSImage(data: $0) }
        updateButton = button(tr("지금 확인", "Check Now")) { [weak self] in
            guard let updater = self?.updater else { return }
            if case .found = updater.state { updater.install() } else { updater.check() }
        }
        updateButton.frame = NSRect(x: 334, y: 18, width: 104, height: 28)
        updateLabel.frame = NSRect(x: 170, y: 24, width: 158, height: 17)
        let parts: [NSView] = [
            icon, updateLabel, updateButton,
            makeLabel("Teum", 17, .bold, .labelColor, frame: NSRect(x: 74, y: 11, width: 100, height: 22)),
            makeLabel(tr("버전 \(AppInfo.version)", "Version \(AppInfo.version)"), 12, .regular, .secondaryLabelColor, frame: NSRect(x: 74, y: 34, width: 90, height: 17)),
        ]
        parts.forEach { top.addSubview($0) }

        let restart = SettingsGroup.Row(title: tr("앱 다시 켜기", "Restart the app"), note: nil,
                                        control: button(tr("다시 켜기", "Restart")) { Installer.restart() })
        let page = SettingsGroup.Row(title: "GitHub", note: AppInfo.repository, control: button(tr("열기", "Open")) {
            if let url = URL(string: "https://github.com/" + AppInfo.repository) { NSWorkspace.shared.open(url) }
        })
        let guide = SettingsGroup.Row(title: tr("처음 안내", "Welcome tour"), note: nil, control: button(tr("다시 보기", "Show Again")) { [weak self] in self?.onWelcome?() })
        let reset = SettingsGroup.Row(title: tr("설정 초기화", "Reset settings"), note: tr("메모와 언어는 유지", "Keeps your notes and language."),
                                      control: button(tr("초기화…", "Reset…")) { [weak self] in
            let alert = NSAlert()
            alert.messageText = tr("모든 설정 초기화", "Reset all settings?")
            alert.informativeText = tr("위젯 배치와 탭 순서 포함. 메모와 언어는 유지.", "Widgets and tab order go back to the start too. Your notes and language stay.")
            alert.addButton(withTitle: tr("초기화", "Reset"))
            alert.addButton(withTitle: tr("취소", "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            Prefs.reset()
            self?.reload()
            self?.showDisplays()
            self?.onChange?()
        })
        return [
            Block(view: top),
            rows(nil, [toggle(.autoUpdate, tr("새 버전 자동으로 찾기", "Look for new versions"),
                              tr("GitHub에서 확인만, 설치는 직접 클릭할 때만", "Checks GitHub. Nothing installs until you click.")), guide, page, restart, reset]),
        ]
    }

    private func choose(_ look: Prefs.Look, _ index: Int) {
        Prefs[look] = index
        reload()
        onChange?()
        if look == .barStyle || look == .barTheme { onLevelPreview?() }
    }

    private func picker(_ titles: [String], selected: @escaping () -> Int,
                        action: @escaping @MainActor (Int) -> Void) -> NSPopUpButton {
        let control = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: Self.pickerWidth, height: 26), pullsDown: false)
        control.addItems(withTitles: titles)
        control.selectItem(at: selected())
        refreshers.append { control.selectItem(at: selected()) }
        connect(control) { [weak self, weak control] in
            guard let index = control?.indexOfSelectedItem, index >= 0 else { return }
            action(index)
            self?.onChange?()
        }
        return control
    }
}
