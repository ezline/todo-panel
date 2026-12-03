import AppKit
import SwiftUI

struct BoardView: View {
    @ObservedObject var model: BoardModel

    private var dateTitle: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일 EEEE"
        return f.string(from: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelHeader(title: dateTitle, error: model.saveError)

            ScrollView {   // 화면 높이를 넘을 때만 실제로 스크롤된다
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Section.allCases) { s in
                        if s != .today { Divider() }
                        SectionView(model: model, section: s)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(GeometryReader { g in
                    Color.clear.preference(key: ContentHeightKey.self, value: g.size.height)
                })
            }
            .scrollBounceBehavior(.basedOnSize)
            .onPreferenceChange(ContentHeightKey.self) { h in
                let total = (h + 34).rounded()   // + 날짜 줄
                if model.contentHeight != total { model.contentHeight = total }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// 패널 맨 위 한 줄: 제목(날짜·메모)과 저장 실패 표시
struct PanelHeader: View {
    let title: String
    let error: String?

    var body: some View {
        HStack {
            Text(title).font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            if let error { Text(error).font(.system(size: 11)).foregroundStyle(.red).lineLimit(2) }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
    }
}

struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct SectionView: View {
    @ObservedObject var model: BoardModel
    let section: Section

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(section.title).font(.system(size: Config.titleSize, weight: .bold))
                Spacer()
                if section == .today { DoneCounter(items: model.board[.today]) }
            }
            .padding(.bottom, 4)
            ForEach(model.board[section]) { item in
                Row(model: model, item: item)
            }
            // 칸 아래 빈 곳을 누르면 새 줄
            HStack { Text("+").foregroundStyle(.tertiary); Spacer() }
                .frame(height: 22)
                .contentShape(Rectangle())
                .onTapGesture { model.append(to: section) }
        }
    }
}

/// "3 of 4 done". 다 끝내는 순간 숫자가 톡 커진다 (폭죽은 마지막으로 누른 체크박스에서).
private struct DoneCounter: View {
    let items: [Item]
    @State private var pop = false

    private var real: [Item] { items.filter { !$0.isBlank } }
    private var done: Int { real.filter(\.done).count }
    private var allDone: Bool { !real.isEmpty && done == real.count }

    var body: some View {
        HStack(spacing: 0) {
            Text("\(done)")
                .font(.system(size: 13, weight: .bold))
                .scaleEffect(pop ? 1.35 : 1)
            Text(" of \(real.count) done")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .opacity(real.isEmpty ? 0 : 1)
        .onChange(of: allDone) { _, now in
            guard now else { return }
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { pop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(.easeOut(duration: 0.3)) { pop = false }
            }
        }
    }
}

private struct Confetti: View {
    let trigger: Int
    @State private var t: CGFloat = 0
    @State private var visible = false

    private static let colors: [Color] = [
        Color(red: 0.62, green: 0.45, blue: 0.85), Color(red: 0.86, green: 0.42, blue: 0.62),
        Color(red: 0.92, green: 0.38, blue: 0.40), Color(red: 0.92, green: 0.45, blue: 0.48),
        Color(red: 0.85, green: 0.62, blue: 0.25), Color(red: 0.80, green: 0.66, blue: 0.30),
        Color(red: 0.36, green: 0.66, blue: 0.45), Color(red: 0.36, green: 0.58, blue: 0.86),
    ]

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                let a = Double(i) / 8 * 2 * .pi - .pi / 2
                Circle()
                    .fill(Self.colors[i])
                    .frame(width: 5, height: 5)
                    .offset(x: cos(a) * (8 + 16 * t), y: sin(a) * (8 + 16 * t))
                    .scaleEffect(1 - 0.4 * t)
            }
        }
        .opacity(visible ? Double(1 - t * t) : 0)
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, v in
            guard v != 0 else { return }
            t = 0
            visible = true
            withAnimation(.easeOut(duration: 0.8)) { t = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { visible = false }
        }
    }
}

private struct Row: View {
    @ObservedObject var model: BoardModel
    let item: Item

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button { model.toggle(item.id) } label: { Checkbox(done: item.done) }
                .buttonStyle(.plain)
                .padding(.top, 2)   // 여러 줄이면 첫 줄에 맞춘다
                // 다른 줄은 0 을 유지하다가, 이 줄이 마지막 체크가 되면 값이 바뀌어 터진다
                .overlay { Confetti(trigger: model.celebrateID == item.id ? model.celebrateTick : 0) }
            ItemField(model: model, id: item.id, text: item.text, done: item.done)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
        .frame(minHeight: 24)
        .contextMenu {
            if let cur = model.section(of: item.id) {
                ForEach(Section.allCases.filter { $0 != cur }) { t in
                    Button(t.moveTitle) { model.move(item.id, to: t) }
                }
            }
            Divider()
            Button("삭제") { model.delete(item.id) }
        }
    }
}

/// 빈 네모 / 검정 네모 (다크 모드에서는 글자색을 따라 흰색)
private struct Checkbox: View {
    let done: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(done ? Color.primary : Color.clear)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.primary, lineWidth: 1.5))
            .frame(width: 14, height: 14)
            .contentShape(Rectangle())
    }
}

// MARK: - 줄 입력칸 (Enter·Backspace·화살표를 직접 받으려고 AppKit 텍스트필드를 쓴다)

final class ItemTextField: NSTextField {
    var extraMenu: () -> [NSMenuItem] = { [] }
    var isTarget: () -> Bool = { false }   // 모델이 이 줄로 포커스를 보냄 (Enter·화살표·새 줄)
    var onFocus: () -> Void = {}

    // 창이 열리거나 키 창이 될 때 SwiftUI 가 첫 입력칸에 자동 포커스를 준다.
    // 그러면 첫 줄이 전체 선택돼 체크박스만 눌러도 글자가 덮일 수 있어,
    // 모델 지정·이 칸 클릭·키보드(Tab) 이동일 때만 포커스를 받는다.
    override func becomeFirstResponder() -> Bool {
        let e = NSApp.currentEvent
        let clickedHere = (e?.type == .leftMouseDown || e?.type == .rightMouseDown)
            && e?.window === window
            && bounds.contains(convert(e?.locationInWindow ?? .zero, from: nil))
        guard isTarget() || clickedHere || e?.type == .keyDown else { return false }
        let ok = super.becomeFirstResponder()
        if ok { onFocus() }
        return ok
    }

    private func withExtras(_ base: NSMenu?) -> NSMenu {
        let m = base ?? NSMenu()
        let extras = extraMenu()
        if !extras.isEmpty {
            if !m.items.isEmpty { m.addItem(.separator()) }
            extras.forEach { m.addItem($0) }
        }
        return m
    }

    override func menu(for event: NSEvent) -> NSMenu? { withExtras(super.menu(for: event)) }

    // 편집 중 우클릭은 필드 에디터가 이 객체(델리게이트)에 메뉴를 물어본다
    @objc(textView:menu:forEvent:atIndex:)
    func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
        withExtras(menu)
    }
}

struct ItemField: NSViewRepresentable {
    @ObservedObject var model: BoardModel
    let id: UUID
    let text: String
    let done: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> ItemTextField {
        let f = ItemTextField(string: text)
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: Config.fontSize)
        f.lineBreakMode = .byWordWrapping
        f.lineBreakStrategy = .hangulWordPriority   // 한글도 단어(띄어쓰기) 단위로 넘김
        f.usesSingleLineMode = false
        f.maximumNumberOfLines = 0
        f.cell?.wraps = true
        f.cell?.isScrollable = false
        f.delegate = context.coordinator
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return f
    }

    /// 줄바꿈된 높이. 편집 중 상태를 건드리지 않도록 셀이 아니라 모델 글로 잰다.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView f: ItemTextField, context: Context) -> CGSize? {
        guard let w = proposal.width, w.isFinite, w > 0 else { return nil }
        let ps = NSMutableParagraphStyle()
        ps.lineBreakStrategy = .hangulWordPriority
        let s = NSAttributedString(string: text.isEmpty ? " " : text,
                                   attributes: [.font: NSFont.systemFont(ofSize: Config.fontSize), .paragraphStyle: ps])
        let r = s.boundingRect(with: NSSize(width: w - 4, height: .greatestFiniteMagnitude),   // 4 = 좌우 글줄 여백
                               options: [.usesLineFragmentOrigin, .usesFontLeading])
        return CGSize(width: w, height: ceil(r.height) + 1)
    }

    func updateNSView(_ f: ItemTextField, context: Context) {
        context.coordinator.parent = self
        let model = self.model, id = self.id
        f.extraMenu = { model.menu(for: id) }
        f.isTarget = { model.focus == id }
        f.onFocus = { if model.focus != id { model.focus = id } }
        if f.currentEditor() == nil, f.stringValue != text { f.stringValue = text }
        f.textColor = done ? .secondaryLabelColor : .labelColor
        if model.focus == id, f.currentEditor() == nil {
            // 새 줄은 아직 창에 붙기 전이라 다음 런루프에서 포커스
            DispatchQueue.main.async {
                guard model.focus == id, let w = f.window, f.currentEditor() == nil else { return }
                w.makeKey()
                w.makeFirstResponder(f)
                let end = (f.stringValue as NSString).length
                f.currentEditor()?.selectedRange = NSRange(location: end, length: 0)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ItemField
        init(_ p: ItemField) { parent = p }

        func controlTextDidChange(_ n: Notification) {
            guard let f = n.object as? NSTextField else { return }
            parent.model.setText(parent.id, f.stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
            let m = parent.model, id = parent.id
            // 한글 조합 중 키는 입력기에 맡긴다
            if textView.hasMarkedText(), sel != #selector(NSResponder.cancelOperation(_:)) { return false }
            switch sel {
            case #selector(NSResponder.insertNewline(_:)):
                m.setText(id, textView.string)
                m.insertAfter(id)
            case #selector(NSResponder.deleteBackward(_:)):
                guard textView.string.isEmpty else { return false }
                m.removeBlank(id)
            case #selector(NSResponder.moveUp(_:)):
                m.step(from: id, by: -1)
            case #selector(NSResponder.moveDown(_:)):
                m.step(from: id, by: 1)
            case #selector(NSResponder.cancelOperation(_:)):
                m.onEscape()
            default:
                return false
            }
            return true
        }
    }
}
