import AppKit

// MARK: - 앱 정보

enum AppInfo {
    static let version = "1.2.1"            // 새 버전을 낼 때마다 올린다. 릴리스 이름과 같아야 한다.
    static let bundleID = "io.github.jaden70749.teum"
    static let repository = "jaden70749/Teum"
}

// MARK: - 크기와 글꼴

enum Style {
    static var openWidth: CGFloat { Prefs[.openWidth] }    // 펼쳤을 때 너비
    static let pageHeight: CGFloat = 150         // 펼쳤을 때 내용 높이
    static let margin: CGFloat = 18
    static var accent: NSColor { Prefs.accents[Prefs.accentIndex] }

    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    }

    static func white(_ alpha: CGFloat) -> NSColor { NSColor.white.withAlphaComponent(alpha) }
}

// MARK: - 언어

// 화면에 나오는 글은 모두 이것을 거친다. 설정에서 고른 언어의 글을 돌려준다.
func tr(_ korean: String, _ english: String) -> String { Prefs.isKorean ? korean : english }
