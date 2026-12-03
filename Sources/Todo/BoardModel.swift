import AppKit

/// 화면과 파일 사이의 상태. 편집 동작은 전부 여기를 거친다.
final class BoardModel: ObservableObject {
    @Published private(set) var board: Board
    @Published var focus: UUID?
    @Published private(set) var saveError: String?
    @Published private(set) var celebrateID: UUID?   // 오늘 할 일을 다 끝내게 만든 줄
    @Published private(set) var celebrateTick = 0
    @Published var contentHeight: CGFloat = 0       // 화면이 잰 내용 높이 (패널 높이 맞춤용)
    var onEscape: () -> Void = {}

    private let store: FileStore?          // nil = 미리보기 (파일에 쓰지 않음)
    private var lastMtime: Date?
    private var pending: DispatchWorkItem?

    init(store: FileStore?, initial: Board? = nil) {
        self.store = store
        board = initial ?? Board(day: Day.key(Date()))
        reload()
    }

    // MARK: 파일

    func reload() {
        guard let store else { return }
        if let b = store.read() {
            board = b
            if board.day.isEmpty { board.day = Day.key(Date()) }  // 손으로 날짜 줄을 지운 경우
        }
        lastMtime = store.mtime()
        rollIfNeeded()
    }

    /// 패널을 열 때 호출. 밖에서(사람·Claude) 고친 todo.md 를 다시 읽는다.
    func reloadIfChanged() {
        guard let store, pending == nil, store.mtime() != lastMtime else { rollIfNeeded(); return }
        focus = nil
        reload()
    }

    func rollIfNeeded() {
        let today = Day.key(Date())
        guard board.day != today else { return }
        saveNow()   // 지난 날 days/ 기록을 마지막 상태로 남긴 뒤 넘긴다
        board = Rules.rollover(board, to: today)
        focus = nil
        saveNow()
    }

    func saveNow() {
        pending?.cancel()
        pending = nil
        guard let store else { return }
        do {
            try store.write(board)
            lastMtime = store.mtime()
            saveError = nil
        } catch {
            saveError = "저장 실패: \(error.localizedDescription)"
        }
    }

    private func scheduleSave() {
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.saveNow() }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
    }

    private func mutate(_ f: (inout Board) -> Void) {
        f(&board)
        scheduleSave()
    }

    // MARK: 편집

    private func locate(_ id: UUID) -> (Section, Int)? {
        for s in Section.allCases {
            if let i = board[s].firstIndex(where: { $0.id == id }) { return (s, i) }
        }
        return nil
    }

    private var order: [UUID] { board.lists.joined().map(\.id) }

    func section(of id: UUID) -> Section? { locate(id)?.0 }

    func setText(_ id: UUID, _ text: String) {
        guard let (s, i) = locate(id), board[s][i].text != text else { return }
        mutate { $0[s][i].text = text }
    }

    func toggle(_ id: UUID) {
        guard let (s, i) = locate(id) else { return }
        let now = Day.time(Date())
        mutate { $0[s][i].doneTime = $0[s][i].done ? nil : now }
        let today = board[.today].filter { !$0.isBlank }
        if s == .today, board[s][i].done, today.allSatisfy(\.done) {
            celebrateID = id
            celebrateTick += 1
        }
    }

    func insertAfter(_ id: UUID) {
        guard let (s, i) = locate(id) else { return }
        let n = Item()
        mutate { $0[s].insert(n, at: i + 1) }
        focus = n.id
    }

    func append(to s: Section) {
        if let last = board[s].last, last.isBlank { focus = last.id; return }
        let n = Item()
        mutate { $0[s].append(n) }
        focus = n.id
    }

    /// 빈 줄에서 Backspace: 줄을 지우고 바로 윗줄로
    func removeBlank(_ id: UUID) {
        guard let (s, i) = locate(id) else { return }
        let o = order
        let prev = o.firstIndex(of: id).flatMap { $0 > 0 ? o[$0 - 1] : nil }
        mutate { $0[s].remove(at: i) }
        focus = prev
    }

    func delete(_ id: UUID) {
        guard let (s, i) = locate(id) else { return }
        mutate { $0[s].remove(at: i) }
        if focus == id { focus = nil }
    }

    func move(_ id: UUID, to t: Section) {
        guard let (s, i) = locate(id), s != t else { return }
        let it = board[s][i]
        mutate {
            $0[s].remove(at: i)
            if let last = $0[t].last, last.isBlank { $0[t].insert(it, at: $0[t].count - 1) } else { $0[t].append(it) }
        }
    }

    func step(from id: UUID, by d: Int) {
        let o = order
        guard let i = o.firstIndex(of: id), o.indices.contains(i + d) else { return }
        focus = o[i + d]
    }

    /// 패널을 닫을 때 빈 줄 정리 (빈 줄은 파일에 쓰지 않으므로 저장은 필요 없음)
    func closeEditing() {
        focus = nil
        if board.lists.joined().contains(where: \.isBlank) {
            board.lists = board.lists.map { $0.filter { !$0.isBlank } }
        }
        saveNow()
    }

    // MARK: 우클릭 메뉴

    func menu(for id: UUID) -> [NSMenuItem] {
        guard let cur = section(of: id) else { return [] }
        var items: [NSMenuItem] = Section.allCases.filter { $0 != cur }.map { t in
            ActionItem(t.moveTitle) { [weak self] in self?.move(id, to: t) }
        }
        items.append(.separator())
        items.append(ActionItem("삭제") { [weak self] in self?.delete(id) })
        return items
    }
}

final class ActionItem: NSMenuItem {
    private var handler: () -> Void = {}

    convenience init(_ title: String, _ handler: @escaping () -> Void) {
        self.init(title: title, action: #selector(run), keyEquivalent: "")
        self.handler = handler
        target = self
    }

    @objc private func run() { handler() }
}
