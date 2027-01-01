import AppKit
import Carbon.HIToolbox
import Vision

// MARK: - 복사한 글 알아보기

enum ClipKind {
    case color(NSColor, other: String)      // 색과, 다른 표기법으로 쓴 것
    case link(URL, name: String)
    case sum(String)                        // 계산한 답
    case plain

    init(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count <= 40, let color = Self.color(text) {
            self = .color(color.0, other: color.1)
        } else if !text.contains(where: { $0.isWhitespace }), let url = URL(string: text),
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""), let host = url.host, !host.isEmpty {
            self = .link(url, name: host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)
        } else if let answer = Sum.answer(text) {
            self = .sum(answer)
        } else {
            self = .plain
        }
    }

    // #RGB, #RRGGBB, rgb(1, 2, 3)
    private static func color(_ text: String) -> (NSColor, String)? {
        func make(_ parts: [Int]) -> NSColor {
            NSColor(srgbRed: CGFloat(parts[0]) / 255, green: CGFloat(parts[1]) / 255, blue: CGFloat(parts[2]) / 255, alpha: 1)
        }
        if text.hasPrefix("#") {
            var digits = String(text.dropFirst())
            if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
            guard digits.count == 6, digits.allSatisfy({ $0.isHexDigit }), let number = Int(digits, radix: 16) else { return nil }
            let parts = [number >> 16 & 255, number >> 8 & 255, number & 255]
            return (make(parts), "rgb(\(parts[0]), \(parts[1]), \(parts[2]))")
        }
        let lower = text.lowercased()
        guard lower.hasPrefix("rgb("), lower.hasSuffix(")") else { return nil }
        let pieces = lower.dropFirst(4).dropLast().split(separator: ",", omittingEmptySubsequences: false)
        let parts = pieces.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard pieces.count == 3, parts.count == 3, parts.allSatisfy({ (0...255).contains($0) }) else { return nil }
        return (make(parts), String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2]))
    }
}

// 간단한 계산. 사칙연산과 괄호만 안다.
struct Sum {
    private let signs: [Character]
    private var place = 0

    static func answer(_ text: String) -> String? {
        guard text.count <= 80 else { return nil }
        let clean = text.filter { !$0.isWhitespace && $0 != "," && $0 != "=" }
            .map { ["×": "*", "÷": "/", "−": "-"][$0] ?? $0 }
        guard !clean.isEmpty, clean.allSatisfy({ ("0"..."9").contains($0) || "+-*/().".contains($0) }) else { return nil }
        // 날짜나 전화번호는 계산식이 아니다
        let marks = clean.filter { "+-*/".contains($0) }
        guard !marks.isEmpty else { return nil }
        if Set(marks) == ["-"], !text.contains(" - "), !text.contains("−") { return nil }
        if Set(marks) == ["/"], marks.count > 1, !text.contains(" / ") { return nil }
        if clean.first == "+", marks.count == 1 { return nil }
        var sum = Sum(signs: clean)
        guard let value = sum.terms(), sum.place == clean.count, value.isFinite, abs(value) < 1e15 else { return nil }
        let format = NumberFormatter()
        format.numberStyle = .decimal
        format.maximumFractionDigits = 6
        format.locale = Locale(identifier: "en_US")
        return format.string(from: NSNumber(value: value))
    }

    private init(signs: [Character]) { self.signs = signs }

    private var next: Character? { place < signs.count ? signs[place] : nil }

    private mutating func terms() -> Double? {
        guard var total = factors() else { return nil }
        while let sign = next, sign == "+" || sign == "-" {
            place += 1
            guard let value = factors() else { return nil }
            total += sign == "+" ? value : -value
        }
        return total
    }

    private mutating func factors() -> Double? {
        guard var total = number() else { return nil }
        while let sign = next, sign == "*" || sign == "/" {
            place += 1
            guard let value = number(), sign == "*" || value != 0 else { return nil }
            total = sign == "*" ? total * value : total / value
        }
        return total
    }

    private mutating func number() -> Double? {
        if next == "-" {
            place += 1
            return number().map { -$0 }
        }
        if next == "(" {
            place += 1
            guard let value = terms(), next == ")" else { return nil }
            place += 1
            return value
        }
        let start = place
        while let sign = next, sign.isNumber || sign == "." { place += 1 }
        return Double(String(signs[start..<place]))
    }
}

// MARK: - 사진 속 글자 읽기
// 모두 맥 안에서 처리하고 어디에도 보내지 않는다.

enum PictureText {
    static func canRead(_ url: URL) -> Bool { ["png", "jpg", "jpeg", "heic", "tiff", "gif", "webp"].contains(url.pathExtension.lowercased()) }

    static func read(_ url: URL) async -> String? {
        await Task.detached(priority: .userInitiated) { () -> String? in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let known = (try? request.supportedRecognitionLanguages()) ?? []
            let wanted = ["ko-KR", "en-US", "ja-JP"].filter { known.contains($0) }
            if !wanted.isEmpty { request.recognitionLanguages = wanted }
            guard (try? VNImageRequestHandler(url: url).perform([request])) != nil else { return nil }
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.isEmpty ? nil : lines.joined(separator: "\n")
        }.value
    }
}

// MARK: - 회의 링크 찾기

enum Meeting {
    private static let pattern = #"https://[\w.-]*(zoom\.us/(j|my|w)/|meet\.google\.com/|teams\.microsoft\.com/|teams\.live\.com/|webex\.com/|whereby\.com/)[^\s<>"')]*"#

    static func link(in texts: [String?]) -> URL? {
        for text in texts.compactMap({ $0 }) {
            if let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]), let url = URL(string: String(text[range])) { return url }
        }
        return nil
    }
}

// MARK: - 입력 언어와 Caps Lock

@MainActor
final class KeyboardWatcher: NSObject {
    var onChange: ((_ symbol: String, _ text: String) -> Void)?
    private var language = ""
    private var isLocked = NSEvent.modifierFlags.contains(.capsLock)

    override init() {
        super.init()
        language = Self.current()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(changed),
            name: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, suspensionBehavior: .deliverImmediately)
    }

    @objc private func changed() {
        let now = Self.current()
        guard now != language else { return }       // 같은 알림이 여러 번 올 때가 있다
        language = now
        if Prefs[.keyboard] { onChange?("globe", now) }
    }

    func checkCapsLock() {
        let now = NSEvent.modifierFlags.contains(.capsLock)
        guard now != isLocked else { return }
        isLocked = now
        if Prefs[.keyboard] { onChange?(now ? "capslock.fill" : "capslock", now ? tr("켬", "On") : tr("끔", "Off")) }
    }

    private static func current() -> String {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return "" }
        let languages = Unmanaged<CFArray>.fromOpaque(pointer).takeUnretainedValue() as? [String]
        return name(for: languages?.first ?? "")
    }

    static func name(for code: String) -> String {
        let short = code.split(separator: "-").first.map(String.init) ?? code
        return ["ko": "한", "en": "A", "ja": "あ", "zh": "中"][short] ?? short.uppercased()
    }
}
