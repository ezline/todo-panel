import AppKit
import SwiftUI

enum Config {
    // [커스터마이징] 데이터 폴더 (할일·메모·하루 기록). 앱을 지워도 남는다.
    static let dataDir = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Library/Application Support/Todo", isDirectory: true)

    // [커스터마이징] 패널 폭, 오른쪽 모서리 둥글기
    static let panelWidth: CGFloat = 280
    static let panelRadius: CGFloat = 12
    // [커스터마이징] 기본 높이. 내용이 이보다 길면 화면 높이까지 늘어나 스크롤 없이 다 보인다.
    static let panelBaseHeight: CGFloat = 440
    static let screenMargin: CGFloat = 8   // 최대로 늘었을 때 화면 위아래 여백

    // [커스터마이징] 색인 크기와 간격 (음수면 겹침)
    static let tabSize = CGSize(width: 22, height: 64)
    static let tabGap: CGFloat = -10
    // [커스터마이징] 색인을 패널 윗변보다 얼마나 아래에 둘지. 패널 윗변은 화면 세로 가운데 근처.
    static let tabDrop: CGFloat = 24

    // [커스터마이징] 열고 닫는 시간 (초)
    static let slideDuration: TimeInterval = 0.28

    // [커스터마이징] 글자 크기
    static let fontSize: CGFloat = 14
    static let titleSize: CGFloat = 15
}

enum Page: CaseIterable {
    case todo, memo
    var tabText: String { self == .todo ? "할일" : "메모" }
}

enum Palette {
    private static func dynamic(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light })
    }
    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    // [커스터마이징] 메모 색인: 할일보다 한 톤 밝은 회색
    static let memoTab = dynamic(dark: rgb(0.19, 0.19, 0.20), light: rgb(0.95, 0.95, 0.96))
    // [커스터마이징] 메모를 열었을 때 바탕: 시스템 파랑을 옅게 깐 색 (다크 #232F42 / 밝은 #EFF4FD)
    static let memo = dynamic(dark: rgb(0.137, 0.184, 0.259), light: rgb(0.937, 0.957, 0.992))
    // [커스터마이징] 메모 점 색. systemBlue 는 모드에 맞춰 #0A84FF / #007AFF.
    static let memoAccentNS = NSColor.systemBlue
    static let todo = Color(nsColor: .windowBackgroundColor)

    // [커스터마이징] 색인 테두리. 어두운 배경에서 경계가 보이도록 아주 옅은 선.
    static let hairline = dynamic(dark: NSColor(white: 1, alpha: 0.16), light: NSColor(white: 0, alpha: 0.12))

    static func of(_ p: Page) -> Color { p == .todo ? todo : memo }        // 열린 패널
    static func tab(_ p: Page) -> Color { p == .todo ? todo : memoTab }    // 색인
}
