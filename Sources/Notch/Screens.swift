import AppKit

// MARK: - 노치 위치 찾기

@MainActor
struct NotchInfo {
    let screen: NSScreen
    let size: NSSize
    let key: String

    init(_ screen: NSScreen) {
        self.screen = screen
        key = screen.displayKey
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            size = NSSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
        } else {
            // 노치가 없는 화면에는 메뉴 막대 가운데에 가짜 노치를 만든다
            size = NSSize(width: 190, height: max(screen.frame.maxY - screen.visibleFrame.maxY, 26))
        }
    }

    func matches(_ other: NotchInfo) -> Bool {
        key == other.key && screen.frame == other.screen.frame && size.width == other.size.width && size.height == other.size.height
    }
}

extension NSScreen {
    var displayID: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
    }
    // 뽑았다 다시 꽂아도 같은 모니터인지 알아보는 이름표
    var displayKey: String {
        // 일련번호가 없는 같은 모델이 두 대면 번호를 붙여 구분한다
        let twins = NSScreen.screens.filter { $0.modelKey == modelKey && $0.displayID < displayID }.count
        return twins == 0 ? modelKey : modelKey + "#\(twins + 1)"
    }
    private var modelKey: String {
        "\(CGDisplayVendorNumber(displayID))-\(CGDisplayModelNumber(displayID))-\(CGDisplaySerialNumber(displayID))"
    }
    var hasNotch: Bool { safeAreaInsets.top > 0 }
}

// MARK: - 어느 화면에 띄울지

@MainActor
enum Displays {
    static func wanted() -> [NSScreen] {
        let screens = NSScreen.screens
        guard let first = screens.first else { return [] }
        switch Prefs.displayMode {
        case .automatic: return [screens.first { $0.hasNotch } ?? first]
        case .all: return screens
        case .pointer: return [screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? first]
        case .chosen:
            // 고른 모니터가 모두 빠져 있으면 자동과 똑같이 한다
            let chosen = screens.filter { Prefs.chosenDisplays.contains($0.displayKey) }
            return chosen.isEmpty ? [screens.first { $0.hasNotch } ?? first] : chosen
        }
    }

    // 밝기는 맥북 화면만 조절할 수 있다
    static var brightnessTarget: UInt32 {
        NSScreen.screens.first { CGDisplayIsBuiltin($0.displayID) != 0 }?.displayID ?? CGMainDisplayID()
    }
}

// MARK: - 화면을 넘겨도 제자리에 있게 하기
// 보통 창은 전체 화면 앱으로 넘길 때 바탕화면과 함께 밀려 나간다.
// 그래서 모든 바탕화면보다 위에 있는 층을 하나 만들고, 노치 창을 그 층에 올려 둔다.
// 애플이 공개하지 않은 기능이라, 없는 macOS에서는 조용히 보통 창으로 남는다.

@MainActor
final class FixedSpace {
    static let shared = FixedSpace()

    private typealias Connect = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, UnsafeRawPointer?) -> Int32
    private typealias SetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    private var connection: Int32 = 0
    private var space: Int32 = 0
    private var addWindows: AddWindows?

    private init() {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW) else { return }
        func find<T>(_ name: String, _ type: T.Type) -> T? { dlsym(library, name).map { unsafeBitCast($0, to: type) } }
        guard let connect = find("SLSMainConnectionID", Connect.self), let create = find("SLSSpaceCreate", Create.self),
              let setLevel = find("SLSSpaceSetAbsoluteLevel", SetLevel.self), let show = find("SLSShowSpaces", Show.self),
              let add = find("SLSSpaceAddWindowsAndRemoveFromSpaces", AddWindows.self) else { return }
        connection = connect()
        space = create(connection, 1, nil)
        guard space != 0 else { return }
        // 100이면 모든 앱보다 위, 잠금 화면(300)보다는 아래다
        _ = setLevel(connection, space, 100)
        _ = show(connection, [space] as CFArray)
        addWindows = add
    }

    func add(_ window: NSWindow) {
        guard window.windowNumber > 0 else { return }
        _ = addWindows?(connection, space, [window.windowNumber] as CFArray, 7)
    }
}
