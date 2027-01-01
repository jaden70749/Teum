import AppKit
import AVFoundation
import QuartzCore

// MARK: - 거울 (카메라)

// 카메라를 켜고 끈다. 켜고 끄는 일은 느려서 따로 줄을 세워 처리한다.
// 한 번 끈 연결을 다시 쓰면 두 번째부터 화면이 안 나올 수 있어서, 켤 때마다 연결을 새로 만든다.
final class CameraSession: @unchecked Sendable {
    struct Running: @unchecked Sendable { let session: AVCaptureSession }

    private let queue = DispatchQueue(label: "Teum.camera")
    private var current: AVCaptureSession?

    func start(completion: @escaping @Sendable (Running?) -> Void) {
        queue.async {
            self.current?.stopRunning()
            self.current = nil
            let session = AVCaptureSession()
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                return completion(nil)
            }
            session.addInput(input)
            session.startRunning()
            self.current = session
            completion(Running(session: session))
        }
    }

    func stop() {
        queue.async {
            self.current?.stopRunning()
            self.current = nil
        }
    }
}

@MainActor
final class Mirror {
    enum State { case off, starting, on, denied, missing }

    private let camera = CameraSession()
    private(set) var session: AVCaptureSession?
    private(set) var state = State.off { didSet { if state != oldValue { onChange?() } } }
    var onChange: (() -> Void)?
    private var wantsOn = false
    private var turn = 0            // 껐다 켠 횟수. 늦게 도착한 예전 결과를 걸러 낸다.

    // 화면에 보일 때만 켠다. 안 보이면 바로 꺼서 초록불도 꺼진다.
    func setOn(_ on: Bool) {
        guard on != wantsOn else { return }
        wantsOn = on
        turn += 1
        guard on else {
            session = nil
            state = .off
            camera.stop()
            return
        }
        state = .starting
        #if DEMO
        if ProcessInfo.processInfo.environment["TEUM_MIRROR"] == "denied" { state = .denied }
        return                  // 찍을 때는 카메라를 켜지 않는다
        #else
        let now = turn
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: start(now)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { @Sendable allowed in
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, self.turn == now else { return }
                    if allowed { self.start(now) } else { self.state = .denied }
                }
            }
        default: state = .denied
        }
        #endif
    }

    private func start(_ now: Int) {
        camera.start { @Sendable running in
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.turn == now else { return }
                self.session = running?.session
                self.state = running == nil ? .missing : .on
            }
        }
    }

    var message: String {
        switch state {
        case .off: return tr("눌러서 켜기", "Click to start")
        case .starting: return tr("카메라를 켜는 중…", "Starting camera…")
        case .on: return ""
        case .denied: return tr("카메라 권한 필요", "Camera access is needed")
        case .missing: return tr("카메라 없음", "No camera found")
        }
    }
}

// 카메라 화면을 보여 주는 뷰
final class MirrorView: NSView {
    private let mirror: Mirror
    private var shown: AVCaptureSession?
    private var preview: AVCaptureVideoPreviewLayer?

    init(frame: NSRect, mirror: Mirror, radius: CGFloat) {
        self.mirror = mirror
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = radius
        layer?.masksToBounds = true
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }      // 누르는 것은 뒤에 있는 뷰가 받는다

    func refresh(isShown: Bool) {
        let session = isShown ? mirror.session : nil
        if session !== shown {
            shown = session
            if let session = session {
                // 떼어 낸 화면은 다음에 켤 때까지 들고 있는다. 카메라가 꺼지는 중에 없애면 멈출 수 있다.
                preview?.removeFromSuperlayer()
                Animate.stay(self)
                isHidden = false
                let new = AVCaptureVideoPreviewLayer(session: session)
                new.videoGravity = .resizeAspectFill
                new.frame = bounds
                layer?.addSublayer(new)
                preview = new
                Animate.appear(self, delay: 0.1, scale: 0.96)
            } else {
                // 마지막 모습을 남긴 채 흐려진 다음 떼어 낸다
                Animate.leave(self, scale: 0.96, duration: 0.25) { [weak self] in
                    guard let self = self, self.shown == nil else { return }
                    self.isHidden = true
                    self.preview?.removeFromSuperlayer()
                }
            }
        }
        if let connection = preview?.connection, connection.isVideoMirroringSupported,
           session != nil, connection.isVideoMirrored != Prefs[.mirrorFlip] || connection.automaticallyAdjustsVideoMirroring {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = Prefs[.mirrorFlip]
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview?.frame = bounds
        CATransaction.commit()
    }
}

// 거울 탭. 다른 화면보다 더 크게 펼쳐진다.
final class MirrorPage: FlippedView {
    static let extraHeight: CGFloat = 130
    private let mirror: Mirror
    private let picture: MirrorView
    private let icon = makeIcon("camera.fill", 26, Style.white(0.4), frame: .zero)
    private let label = makeLabel("", 13, .medium, Style.white(0.6), frame: .zero, align: .center)
    private var settingsButton: PillButton!

    init(frame: NSRect, mirror: Mirror) {
        self.mirror = mirror
        let full = NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height + MirrorPage.extraHeight)
        picture = MirrorView(frame: NSRect(origin: .zero, size: full.size), mirror: mirror, radius: 22)
        super.init(frame: full)
        settingsButton = PillButton(frame: NSRect(x: 0, y: 0, width: 150, height: 34), title: tr("권한 설정 열기", "Open Settings"),
                                    help: tr("카메라 권한 설정 열기", "Open camera privacy settings")) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                NSWorkspace.shared.open(url)
            }
        }
        let views: [NSView] = [icon, label, settingsButton, picture]
        views.forEach { addSubview($0) }
        arrange()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func update(isShown: Bool) {
        picture.refresh(isShown: isShown)
        label.stringValue = mirror.message
        settingsButton.isHidden = mirror.state != .denied
        arrange()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        guard settingsButton != nil else { return }
        picture.frame = bounds
        arrange()
    }

    // 아이콘, 글, 버튼을 한 덩어리로 묶어 화면 한가운데에 놓는다
    private func arrange() {
        let total: CGFloat = settingsButton.isHidden ? 66 : 114
        let top = ((bounds.height - total) / 2).rounded()
        icon.frame = NSRect(x: bounds.midX - 50, y: top, width: 100, height: 36)
        label.frame = NSRect(x: bounds.midX - 200, y: top + 46, width: 400, height: 20)
        settingsButton.setFrameOrigin(NSPoint(x: bounds.midX - 75, y: top + 80))
    }

    override func draw(_ dirtyRect: NSRect) {
        Style.white(0.075).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 22, yRadius: 22).fill()
    }
}
