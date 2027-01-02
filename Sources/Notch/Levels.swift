import AppKit
import AudioToolbox
import CoreAudio
import ApplicationServices

// MARK: - 맥 음량

enum SystemVolume {
    // 블루투스 이어폰이나 스피커면 그 이름을 돌려준다
    static func bluetoothName(of device: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var kind = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &kind) == 0,
              kind == kAudioDeviceTransportTypeBluetooth || kind == kAudioDeviceTransportTypeBluetoothLE else { return nil }
        address.mSelector = kAudioObjectPropertyName
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == 0 else { return nil }
        return name?.takeRetainedValue() as String?
    }

    static func outputDevice() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == 0 && device != 0 ? device : nil
    }

    private static func volumeAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                   mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    static func read() -> CGFloat? {
        guard let device = outputDevice() else { return nil }
        var address = volumeAddress()
        var volume = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume)
        return status == 0 ? CGFloat(volume) : nil
    }

    private static func muteAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    static var isMuted: Bool {
        get {
            guard let device = outputDevice() else { return false }
            var address = muteAddress()
            var muted = UInt32(0)
            var size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == 0 && muted != 0
        }
        set {
            guard let device = outputDevice() else { return }
            var address = muteAddress()
            var muted: UInt32 = newValue ? 1 : 0
            AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &muted)
        }
    }

    static func set(_ value: CGFloat) {
        guard let device = outputDevice() else { return }
        var address = volumeAddress()
        var volume = Float32(min(max(value, 0), 1))
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &volume)
        // 0은 가장 작은 소리일 뿐 무음이 아니다. 맥처럼 끝까지 내리면 음소거도 함께 건다.
        let isSilent = volume < 0.001
        if isMuted != isSilent { isMuted = isSilent }
    }
}

// MARK: - 화면 밝기

enum ScreenBrightness {
    private typealias GetFunction = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFunction = @convention(c) (UInt32, Float) -> Int32

    private static func function<T>(_ name: String, as type: T.Type) -> T? {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let library = dlopen(path, RTLD_NOW), let symbol = dlsym(library, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
    private static let getter = function("DisplayServicesGetBrightness", as: GetFunction.self)
    private static let setter = function("DisplayServicesSetBrightness", as: SetFunction.self)

    static func read(display: UInt32) -> CGFloat? {
        var value: Float = 0
        guard let getter = getter, getter(display, &value) == 0 else { return nil }
        return CGFloat(value)
    }

    static func set(_ value: CGFloat, display: UInt32) {
        _ = setter?(display, Float(min(max(value, 0), 1)))
    }
}

// MARK: - 밝기와 음량이 바뀌는지 지켜보기

@MainActor
final class LevelMonitor {
    var onVolume: ((CGFloat, Bool) -> Void)?
    var onBrightness: ((CGFloat) -> Void)?
    var onEarphones: ((String) -> Void)?
    private var hasChecked = false
    private var changedAt = Date.distantPast         // 소리 나는 장치가 바뀐 때
    var display: UInt32 = 0
    private var timer: Timer?
    private var device: AudioObjectID?
    private var volume: CGFloat?
    private var isMuted = false
    private var brightness: [CGFloat] = []

    func setRunning(_ run: Bool) {
        guard run != (timer != nil) else { return }
        if run {
            let new = Timer(timeInterval: 0.1, target: self, selector: #selector(check), userInfo: nil, repeats: true)
            new.tolerance = 0.02
            RunLoop.main.add(new, forMode: .common)
            timer = new
        } else {
            timer?.invalidate()
            timer = nil
            volume = nil
            brightness = []
        }
    }

    @objc private func check() {
        checkVolume()
        checkBrightness()
    }

    private func checkVolume() {
        let nowDevice = SystemVolume.outputDevice()
        let now = SystemVolume.read()
        let muted = SystemVolume.isMuted
        defer {
            device = nowDevice
            volume = now
            isMuted = muted
        }
        if hasChecked, let new = nowDevice, new != device, Prefs[.earphones], let name = SystemVolume.bluetoothName(of: new) {
            onEarphones?(name)
        }
        if hasChecked, nowDevice != device { changedAt = Date() }
        hasChecked = true
        // 이어폰을 꽂는 등 장치가 바뀐 것은 음량을 조절한 것이 아니다
        // 새 장치는 처음 1초 남짓 음량이 저절로 오르내리므로 그동안은 알리지 않는다
        guard let now = now, let old = volume, nowDevice == device, Date().timeIntervalSince(changedAt) > 1.5 else { return }
        guard abs(now - old) > 0.004 || muted != isMuted else { return }
        onVolume?(now, muted)
    }

    private func checkBrightness() {
        guard let now = ScreenBrightness.read(display: display) else { return }
        brightness.append(now)
        guard brightness.count > 4 else { return }
        // 주변 빛에 맞춰 저절로 천천히 바뀌는 것은 무시하고, 짧은 시간에 크게 바뀐 것만 알린다
        let old = brightness.removeFirst()
        if abs(now - old) > 0.028 && abs(now - (brightness.dropLast().last ?? now)) > 0.001 { onBrightness?(now) }
    }
}

// MARK: - 밝기·음량 키 가로채기
// 맥의 기본 표시를 숨기려면 키를 먼저 받아서 직접 조절해야 한다. 손쉬운 사용 권한이 필요하다.

@MainActor
final class MediaKeys {
    enum Key: Int { case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7 }

    var onKey: ((Key, _ isFine: Bool) -> Bool)?     // 처리했으면 true
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    static func askPermission(prompt: Bool) -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": prompt] as CFDictionary)
    }

    var isRunning: Bool { tap != nil }

    // 켜져 있는 동안 권한을 받으면, 맥은 허용됐다고 하면서도 키는 주지 않는다. 앱을 다시 켜야만 통한다.
    // 정말 다시 켜면 되는지는 Teum을 하나 더 잠깐 띄워 물어본다.
    nonisolated static let question = "--can-listen"

    static var canListen: Bool {
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap, eventsOfInterest: CGEventMask(1 << 14),
                                           callback: { _, _, event, _ in Unmanaged.passUnretained(event) }, userInfo: nil) else { return false }
        CFMachPortInvalidate(port)
        return true
    }

    static func askFreshCopy(_ answer: @escaping @MainActor (Bool) -> Void) {
        let copy = Process()
        copy.executableURL = Bundle.main.executableURL
        copy.arguments = [question]
        copy.terminationHandler = { @Sendable copy in
            let isAllowed = copy.terminationStatus == 10
            Task { @MainActor in answer(isAllowed) }
        }
        try? copy.run()
    }

    func start() {
        guard tap == nil else { return }
        let callback: CGEventTapCallBack = { _, type, event, info in
            guard let info = info else { return Unmanaged.passUnretained(event) }
            let keys = Unmanaged<MediaKeys>.fromOpaque(info).takeUnretainedValue()
            var code = -1
            var isDown = false
            var isFine = false
            if type.rawValue == 14, let key = NSEvent(cgEvent: event), key.subtype.rawValue == 8 {
                code = (key.data1 & 0xFFFF0000) >> 16
                isDown = (key.data1 & 0xFF00) >> 8 == 0x0A
                isFine = key.modifierFlags.contains([.shift, .option])
            }
            let isTurnedOff = type == .tapDisabledByTimeout || type == .tapDisabledByUserInput
            let isHandled = MainActor.assumeIsolated { () -> Bool in
                if isTurnedOff {
                    keys.wake()
                    return false
                }
                guard let key = Key(rawValue: code) else { return false }
                return keys.receive(key, isDown: isDown, isFine: isFine)
            }
            return isHandled ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: CGEventMask(1 << 14), callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = port
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func stop() {
        if let port = tap {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if let source = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        handled = []
    }

    // 맥이 꺼 버렸으면 다시 켠다. 그래도 안 켜지면 권한이 사라진 것이므로 놓아주고 처음부터 다시 시작한다.
    func keepAlive() {
        guard let port = tap, !CGEvent.tapIsEnabled(tap: port) else { return }
        CGEvent.tapEnable(tap: port, enable: true)
        if !CGEvent.tapIsEnabled(tap: port) { stop() }
    }

    private func wake() { if let port = tap { CGEvent.tapEnable(tap: port, enable: true) } }

    private var handled: Set<Int> = []

    #if DEMO
    private(set) var received = 0
    func breakTap() { if let port = tap { CGEvent.tapEnable(tap: port, enable: false) } }
    var isListening: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    // 진짜 키보드의 음소거 키를 누른 것처럼 보낸다
    static func pressMute() {
        for state in [0x0A, 0x0B] {
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: 7 << 16 | state << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
    #endif

    // 누를 때 처리한 키는 뗄 때도 함께 삼킨다
    private func receive(_ key: Key, isDown: Bool, isFine: Bool) -> Bool {
        #if DEMO
        if isDown { received += 1 }
        #endif
        if !isDown { return handled.remove(key.rawValue) != nil }
        guard onKey?(key, isFine) == true else { return false }
        handled.insert(key.rawValue)
        return true
    }
}
