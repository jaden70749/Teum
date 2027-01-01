import AppKit
import IOKit.ps

// MARK: - 타이머

final class TimerModel {
    private(set) var duration: TimeInterval = 25 * 60
    private(set) var isRunning = false
    private var remainingWhenPaused: TimeInterval = 25 * 60
    private var endDate = Date()
    var onFinish: (() -> Void)?

    var remaining: TimeInterval {
        isRunning ? max(0, endDate.timeIntervalSinceNow) : remainingWhenPaused
    }
    var progress: CGFloat { duration > 0 ? CGFloat(remaining / duration) : 0 }
    var isActive: Bool { isRunning || remainingWhenPaused < duration }
    private var seconds: Int { Int(remaining.rounded(.up)) }
    var minuteText: String { "\(seconds / 60)" }
    var secondText: String { seconds % 60 < 10 ? "0\(seconds % 60)" : "\(seconds % 60)" }
    var text: String { minuteText + ":" + secondText }

    func set(minutes: Int) {
        isRunning = false
        isPomodoro = false
        phase = .focus
        duration = TimeInterval(minutes * 60)
        remainingWhenPaused = duration
    }

    // −, + 버튼이 분을 바꿀지 초를 바꿀지. 위젯과 타이머 화면이 함께 쓴다.
    enum Unit { case minute, second }
    var unit = Unit.minute

    // 돌아가는 중에도 1분이나 1초씩 더하거나 뺄 수 있다
    func adjust(_ steps: Int) {
        let new = remaining.rounded(.up) + TimeInterval(steps * (unit == .minute ? 60 : 1))
        guard new >= 1, new <= 180 * 60 else { return }
        duration = isActive ? max(duration, new) : new
        remainingWhenPaused = new
        if isRunning { endDate = Date().addingTimeInterval(new) }
    }

    func toggle() {
        if isRunning {
            remainingWhenPaused = remaining
            isRunning = false
        } else {
            endDate = Date().addingTimeInterval(remainingWhenPaused)
            isRunning = true
        }
    }

    func reset() {
        isRunning = false
        remainingWhenPaused = duration
    }

    func check() {
        guard isRunning && remaining <= 0 else { return }
        if isPomodoro { startNextRound() } else { reset() }
        onFinish?()
    }

    // MARK: 뽀모도로: 집중과 휴식을 번갈아 자동으로 이어 간다

    enum Phase { case focus, rest }
    private(set) var isPomodoro = false
    private(set) var phase = Phase.focus
    private var focusMinutes = 25

    // 오늘 끝낸 집중 횟수. 날짜가 바뀌면 0부터 다시 센다.
    private static let dayFormat: DateFormatter = {
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()
    var roundsToday: Int {
        get { Prefs.store.string(forKey: "roundsDay") == Self.dayFormat.string(from: Date()) ? Prefs.store.integer(forKey: "rounds") : 0 }
        set {
            Prefs.store.set(Self.dayFormat.string(from: Date()), forKey: "roundsDay")
            Prefs.store.set(newValue, forKey: "rounds")
        }
    }

    func setPomodoro(_ on: Bool, focusMinutes minutes: Int) {
        set(minutes: minutes)
        focusMinutes = minutes
        isPomodoro = on
        phase = .focus
    }

    private func startNextRound() {
        if phase == .focus {
            roundsToday += 1
            phase = .rest
            duration = roundsToday % 4 == 0 ? 15 * 60 : 5 * 60      // 네 번째마다 길게 쉰다
        } else {
            phase = .focus
            duration = TimeInterval(focusMinutes * 60)
        }
        remainingWhenPaused = duration
        endDate = Date().addingTimeInterval(duration)
        isRunning = true
    }

    // 방금 시작한 단계를 알려 주는 글
    var roundMessage: String {
        phase == .rest ? tr("집중 끝! \(Int(duration / 60))분 쉬어요", "Focus done! Take a \(Int(duration / 60)) min break") : tr("다시 집중할 시간이에요", "Time to focus again")
    }
}

// MARK: - 배터리

struct Battery {
    let percent: Int
    let isPluggedIn: Bool

    static func read() -> Battery? {
        #if DEMO
        return Battery(percent: 82, isPluggedIn: false)
        #else
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for source in list {
            guard let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let percent = data[kIOPSCurrentCapacityKey] as? Int else { continue }
            let state = data[kIOPSPowerSourceStateKey] as? String
            return Battery(percent: percent, isPluggedIn: state == kIOPSACPowerValue)
        }
        return nil
        #endif
    }
}
