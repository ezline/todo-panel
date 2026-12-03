import AppKit
import Combine
import SwiftUI

/// 첫 클릭부터 버튼이 먹히도록
final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 앱을 활성화하지 않고도 키 입력을 받는 패널 (뒤 앱이 활성 상태로 남는다)
final class KeyPanel: NSPanel {
    var onEscape: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape() }
    override func keyDown(with e: NSEvent) {
        if e.keyCode == 53 { onEscape() } else { super.keyDown(with: e) }   // 53 = Esc
    }

    // 메뉴 막대가 없는 보조 앱이라 ⌘C·⌘V 등을 처리할 '편집' 메뉴가 없다. 여기서 직접 입력칸에 넘긴다.
    // 한글 자판이면 글자가 ㅍ·ㅊ 로 오므로 글자 대신 키 위치(keyCode)로 판단한다.
    private static let editKeys: [UInt16: Selector] = [
        7: #selector(NSText.cut(_:)), 8: #selector(NSText.copy(_:)), 9: #selector(NSText.paste(_:)),
        0: #selector(NSText.selectAll(_:)), 6: Selector(("undo:")),
    ]

    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .shift, .option, .control])
        let sel: Selector? = switch mods {
        case .command: Self.editKeys[e.keyCode]
        case [.command, .shift] where e.keyCode == 6: Selector(("redo:"))
        default: nil
        }
        if let sel, NSApp.sendAction(sel, to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: e)
    }
}

final class UIState: ObservableObject {
    @Published var open: Page?           // nil = 닫힘
    @Published var shown: Page = .todo   // 닫히는 애니메이션 동안에도 내용을 유지
}

private let panelShape = UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
                                                bottomTrailingRadius: Config.panelRadius,
                                                topTrailingRadius: Config.panelRadius)

struct RootView: View {
    @ObservedObject var ui: UIState
    let board: BoardModel
    let memo: MemoModel

    var body: some View {
        Group {
            switch ui.shown {
            case .todo: BoardView(model: board)
            case .memo: MemoView(model: memo)
            }
        }
        .background(Palette.of(ui.shown))
        .clipShape(panelShape)
        .overlay(panelShape.stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
    }
}

private let tabShape = UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0,
                                              bottomTrailingRadius: 6, topTrailingRadius: 6)

/// 겹쳐 놓은 색인들을 합친 바깥 윤곽 (TabsView 의 배치와 같은 좌표)
private struct TabsOutline: Shape {
    func path(in _: CGRect) -> Path {
        let w = Config.tabSize.width, h = Config.tabSize.height
        var union: CGPath?
        for i in Page.allCases.indices {
            let r = CGRect(x: 0, y: 4 + CGFloat(i) * (h + Config.tabGap), width: w, height: h)
                .insetBy(dx: 0.5, dy: 0.5)   // 선이 색인 안쪽에 오도록
            let p = tabShape.path(in: r).cgPath
            union = union.map { $0.union(p) } ?? p
        }
        return Path(union ?? CGMutablePath())
    }
}

struct TabsView: View {
    @ObservedObject var ui: UIState
    var onTap: (Page) -> Void
    var onOpenFolder: () -> Void
    var onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Config.tabGap) {
            ForEach(Page.allCases, id: \.self) { tab($0) }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // 색인마다 테두리를 그리면 겹친 곳에서 선이 겹쳐 두꺼워진다. 합친 바깥 윤곽만 그린다.
        .overlay(TabsOutline().stroke(Palette.hairline, lineWidth: 1).allowsHitTesting(false))
    }

    private func tab(_ p: Page) -> some View {
        VStack(spacing: 2) {
            ForEach(Array(p.tabText.enumerated()), id: \.offset) { Text(String($0.element)) }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(ui.open == p ? .primary : .secondary)
        .frame(width: Config.tabSize.width, height: Config.tabSize.height)
        .background(
            tabShape.fill(Palette.tab(p))   // 그림자는 테두리와 겹쳐 이음매가 두꺼워져서 뺐다
        )
        .contentShape(Rectangle())
        .zIndex(ui.open == p || (ui.open == nil && p == .todo) ? 1 : 0)   // 겹친 부분은 열린 쪽이 앞
        .onTapGesture { onTap(p) }
        .contextMenu {
            Button("데이터 폴더 열기") { onOpenFolder() }
            Divider()
            Button("종료") { onQuit() }
        }
    }
}

/// 왼쪽 가장자리 색인(할일·메모)과 패널. 색인을 클릭해야 열린다.
/// 열리면 색인이 패널 오른쪽 끝에 붙어 같이 움직인다. 같은 색인 다시 클릭·Esc·바깥 클릭으로 닫힘.
final class EdgeController {
    private let board: BoardModel
    private let memo: MemoModel
    private let ui = UIState()
    private let panel: KeyPanel
    private let tabs: NSPanel
    private var clickMonitor: Any?
    private var subs = Set<AnyCancellable>()

    init(board: BoardModel, memo: MemoModel, startOpen: Page?) {
        self.board = board
        self.memo = memo
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: Config.panelWidth, height: 400),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        tabs = NSPanel(contentRect: NSRect(origin: .zero, size: EdgeController.tabsSize),
                       styleMask: [.borderless, .nonactivatingPanel],
                       backing: .buffered, defer: false)

        for p in [panel, tabs] as [NSPanel] {
            p.isOpaque = false
            p.backgroundColor = .clear
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.isMovable = false
            p.hidesOnDeactivate = false
        }
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = false
        tabs.hasShadow = false
        tabs.becomesKeyOnlyIfNeeded = true

        panel.contentView = ClickThroughHostingView(rootView: RootView(ui: ui, board: board, memo: memo))
        tabs.contentView = ClickThroughHostingView(rootView: TabsView(
            ui: ui,
            onTap: { [weak self] in self?.tap($0) },
            onOpenFolder: { NSWorkspace.shared.open(Config.dataDir) },
            onQuit: { [weak self] in self?.saveAll(); NSApp.terminate(nil) }
        ))

        board.onEscape = { [weak self] in self?.hide() }
        memo.onEscape = { [weak self] in self?.hide() }
        panel.onEscape = { [weak self] in self?.hide() }

        // 다른 앱 화면을 클릭하면 닫는다. 마우스 이벤트 감시는 손쉬운 사용 권한이 필요 없다.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hide()
        }

        let nc = NotificationCenter.default
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reposition()
        }
        nc.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            self?.board.rollIfNeeded()
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.board.rollIfNeeded()
            self?.reposition()
        }

        // 내용 높이가 바뀌면 열린 패널 높이를 맞춘다
        board.$contentHeight.removeDuplicates().sink { [weak self] _ in self?.resizeIfOpen(.todo) }.store(in: &subs)
        memo.$contentHeight.removeDuplicates().sink { [weak self] _ in self?.resizeIfOpen(.memo) }.store(in: &subs)

        reposition()
        tabs.orderFrontRegardless()
        if let startOpen { show(startOpen) }
    }

    private static var tabsSize: CGSize {
        CGSize(width: Config.tabSize.width + 4,
               height: Config.tabSize.height * CGFloat(Page.allCases.count) + Config.tabGap + 8)
    }

    private var screen: NSScreen? { NSScreen.screens.first ?? NSScreen.main }

    private func frames() -> (open: NSRect, closed: NSRect, tabsOpen: NSRect, tabsClosed: NSRect)? {
        guard let vf = screen?.visibleFrame else { return nil }
        let w = Config.panelWidth
        let content = ui.shown == .todo ? board.contentHeight : memo.contentHeight
        let h = min(max(content, Config.panelBaseHeight), vf.height - Config.screenMargin * 2)
        let ts = EdgeController.tabsSize
        // 패널은 윗변을 고정하고 아래로 열린다. 화면 아래를 넘으면 그만큼만 올린다.
        let top = vf.midY + ts.height / 2
        let y = max(top - h, vf.minY + Config.screenMargin)
        let open = NSRect(x: vf.minX, y: y.rounded(), width: w, height: h.rounded())
        let closed = open.offsetBy(dx: -w - 12, dy: 0)
        let tabsClosed = NSRect(x: vf.minX, y: (top - Config.tabDrop - ts.height).rounded(),
                                width: ts.width, height: ts.height)
        let tabsOpen = tabsClosed.offsetBy(dx: open.maxX - vf.minX, dy: 0)
        return (open, closed, tabsOpen, tabsClosed)
    }

    private func tap(_ p: Page) {
        switch ui.open {
        case nil: show(p)
        case p?: hide()
        default: switchTo(p)
        }
    }

    private func saveAll() {
        panel.makeFirstResponder(nil)   // 조합 중인 한글까지 확정
        board.closeEditing()
        memo.saveNow()
    }

    private func prepare(_ p: Page) {
        ui.shown = p
        ui.open = p
        switch p {
        case .todo: board.reloadIfChanged()
        case .memo: memo.reloadIfChanged(); memo.focusTick += 1
        }
    }

    private func show(_ p: Page) {
        guard ui.open == nil, let fr = frames() else { return }
        prepare(p)
        panel.setFrame(fr.closed, display: false)
        panel.orderFrontRegardless()
        panel.makeKey()
        tabs.orderFrontRegardless()   // 패널 위에 오도록
        slide(panel: fr.open, tabs: fr.tabsOpen)
    }

    private func switchTo(_ p: Page) {
        saveAll()
        prepare(p)
        panel.makeKey()
        resizeIfOpen(p)
    }

    private func resizeIfOpen(_ p: Page) {
        // 높이 측정값이 화면 갱신 중에 들어오므로 다음 런루프에서 맞춘다
        DispatchQueue.main.async { [self] in
            guard ui.open == p, let fr = frames(), panel.frame != fr.open else { return }
            slide(panel: fr.open, tabs: fr.tabsOpen, duration: 0.15)
        }
    }

    func hide() {
        guard ui.open != nil, let fr = frames() else { return }
        saveAll()
        ui.open = nil
        slide(panel: fr.closed, tabs: fr.tabsClosed) { [weak self] in
            guard let self, self.ui.open == nil else { return }
            self.panel.orderOut(nil)
        }
    }

    private func slide(panel to: NSRect, tabs tabsTo: NSRect,
                       duration: TimeInterval = Config.slideDuration, done: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(to, display: true)
            tabs.animator().setFrame(tabsTo, display: true)
        }, completionHandler: done)
    }

    private func reposition() {
        guard let fr = frames() else { return }
        let isOpen = ui.open != nil
        panel.setFrame(isOpen ? fr.open : fr.closed, display: true)
        tabs.setFrame(isOpen ? fr.tabsOpen : fr.tabsClosed, display: true)
    }
}
