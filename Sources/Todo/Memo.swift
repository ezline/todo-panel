import AppKit
import SwiftUI

/// 메모: memo.md 에 지금 내용만 둔다.
/// 지운 내용은 파일에서도 사라지고, 다 비우면 파일 자체를 지운다. 이전 판은 남기지 않는다.
final class MemoModel: ObservableObject {
    @Published private(set) var text = ""
    @Published private(set) var saveError: String?
    @Published var focusTick = 0
    @Published var contentHeight: CGFloat = 0      // 글 높이 + 머리글 (패널 높이 맞춤용)
    var onEscape: () -> Void = {}

    private let url: URL?   // nil = 미리보기
    private var lastMtime: Date?
    private var pending: DispatchWorkItem?

    init(url: URL?, initial: String = "") {
        self.url = url
        text = initial
        load()
    }

    private func mtime() -> Date? { url.flatMap(modificationDate) }

    private func load() {
        guard let url else { return }
        text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        lastMtime = mtime()
    }

    func reloadIfChanged() {
        guard url != nil, pending == nil, mtime() != lastMtime else { return }
        load()
    }

    func setText(_ t: String) {
        guard t != text else { return }
        text = t
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.saveNow() }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
    }

    func saveNow() {
        pending?.cancel()
        pending = nil
        guard let url else { return }
        do {
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            } else {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: url, options: .atomic)
            }
            lastMtime = mtime()
            saveError = nil
        } catch {
            saveError = "저장 실패: \(error.localizedDescription)"
        }
    }
}

struct MemoView: View {
    @ObservedObject var model: MemoModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelHeader(title: "메모", error: model.saveError)

            MemoEditor(model: model)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct MemoEditor: NSViewRepresentable {
    @ObservedObject var model: MemoModel

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        // TextKit 1 로 직접 조립: 점을 그릴 때 줄 위치(layoutManager)를 쓴다
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)

        let tv = BulletTextView(frame: .zero, textContainer: container)
        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainerInset = NSSize(width: 0, height: 4)
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.typingAttributes = BulletTextView.attrs
        tv.defaultParagraphStyle = BulletTextView.paragraph
        tv.setText(model.text)
        tv.delegate = context.coordinator
        let model = self.model
        tv.onHeight = { h in
            let total = (h + 60).rounded()   // + 머리글·여백
            DispatchQueue.main.async { if model.contentHeight != total { model.contentHeight = total } }
        }

        let sv = NSScrollView()
        sv.drawsBackground = false
        sv.hasVerticalScroller = true
        sv.autohidesScrollers = true
        sv.verticalScrollElasticity = .none   // 다 보일 때 튕기지 않게
        sv.documentView = tv
        return sv
    }

    func updateNSView(_ sv: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = sv.documentView as? BulletTextView else { return }
        // 편집 중에는 덮어쓰지 않는다 (밖에서 고친 파일은 패널을 열 때만 반영)
        if tv.window?.firstResponder !== tv, tv.string != model.text { tv.setText(model.text) }
        if context.coordinator.lastTick != model.focusTick {
            context.coordinator.lastTick = model.focusTick
            DispatchQueue.main.async {
                guard let w = tv.window else { return }
                w.makeFirstResponder(tv)
                let end = (tv.string as NSString).length
                tv.setSelectedRange(NSRange(location: end, length: 0))
                tv.scrollRangeToVisible(NSRange(location: end, length: 0))
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MemoEditor
        var lastTick = 0
        init(_ p: MemoEditor) { parent = p }

        func textDidChange(_ n: Notification) {
            guard let tv = n.object as? NSTextView else { return }
            parent.model.setText(tv.string)
        }

        // NSTextView 에서 Esc 는 cancelOperation 이 아니라 자동완성(complete:)으로 온다
        func textView(_ tv: NSTextView, doCommandBy sel: Selector) -> Bool {
            if tv.hasMarkedText() { return false }
            if sel == #selector(NSResponder.cancelOperation(_:)) || sel == #selector(NSResponder.complete(_:)) {
                parent.model.onEscape()
                return true
            }
            return false
        }
    }
}

/// 줄(Enter 단위)마다 앞에 작은 점을 그린다. 점은 화면에만 있고 memo.md 에는 글만 저장된다.
/// 모든 줄을 점 너비만큼 들여써서, 길어서 넘어간 줄도 점 뒤 글자 위치에 맞춰진다.
final class BulletTextView: NSTextView {
    static let indent: CGFloat = 16
    static let paragraph: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.firstLineHeadIndent = indent
        p.headIndent = indent
        p.lineSpacing = 3        // 한 항목 안에서 넘어간 줄 사이
        p.paragraphSpacing = 7   // 항목(Enter) 사이
        p.lineBreakStrategy = .hangulWordPriority   // 한글도 단어 단위로 넘김
        return p
    }()
    static let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: Config.fontSize),
        .foregroundColor: NSColor.labelColor,
        .paragraphStyle: paragraph,
    ]

    var onHeight: (CGFloat) -> Void = { _ in }

    func setText(_ t: String) {
        textStorage?.setAttributedString(NSAttributedString(string: t, attributes: Self.attrs))
        needsDisplay = true
        reportHeight()
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
        reportHeight()
    }

    override func setFrameSize(_ s: NSSize) {
        let widthChanged = s.width != frame.width
        super.setFrameSize(s)
        if widthChanged { reportHeight() }   // 폭이 바뀌면 줄 넘김이 달라진다
    }

    /// 프레임 높이는 스크롤 영역 높이 이상으로 유지되므로, 실제 글이 차지한 높이를 따로 잰다
    private func reportHeight() {
        guard let lm = layoutManager, let tc = textContainer, frame.width > 0 else { return }
        lm.ensureLayout(for: tc)
        onHeight(lm.usedRect(for: tc).height + textContainerInset.height * 2)
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        needsDisplay = true   // 커서가 있는 빈 줄에도 점을 그리므로
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let lm = layoutManager, let tc = textContainer else { return }
        let s = string as NSString
        let cursor = selectedRange().location
        let font = NSFont.systemFont(ofSize: Config.fontSize)
        let d: CGFloat = 4.5
        let x = textContainerOrigin.x + tc.lineFragmentPadding + (Self.indent - d) / 2 - 1
        Palette.memoAccentNS.setFill()

        func dot(_ line: NSRect) {
            // 첫 줄 글자 높이의 가운데
            let midY = line.minY + textContainerOrigin.y + (font.ascender - font.descender) / 2 + 1
            NSBezierPath(ovalIn: NSRect(x: x, y: midY - d / 2, width: d, height: d)).fill()
        }

        var i = 0
        while i < s.length {
            let para = s.paragraphRange(for: NSRange(location: i, length: 0))
            let content = s.substring(with: para).trimmingCharacters(in: .newlines)
            if !content.trimmingCharacters(in: .whitespaces).isEmpty
                || (cursor >= para.location && cursor < NSMaxRange(para)) {
                let g = lm.glyphIndexForCharacter(at: para.location)
                dot(lm.lineFragmentRect(forGlyphAt: g, effectiveRange: nil))
            }
            i = NSMaxRange(para)
        }
        // 마지막 빈 줄(끝에서 Enter 직후)에 커서가 있으면 그 줄에도
        if (s.length == 0 || s.hasSuffix("\n")) && cursor == s.length {
            let r = lm.extraLineFragmentRect
            dot(r.height > 0 ? r : NSRect(x: 0, y: 0, width: 0, height: font.ascender - font.descender))
        }
    }
}
