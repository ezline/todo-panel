import AppKit

let args = CommandLine.arguments

if args.contains("--selftest") {
    exit(SelfTest.run() ? 0 : 1)
}

// --preview [todo|memo|celebrate|long] : 예시 내용으로 패널을 연 채 띄운다. 파일은 읽지도 쓰지도 않는다.
// celebrate 는 1초 뒤 오늘 할 일을 모두 체크해 폭죽을, long 은 기본 높이를 넘는 목록을 보여 준다.
var preview: Page? = nil
if let i = args.firstIndex(of: "--preview") {
    preview = (i + 1 < args.count && args[i + 1] == "memo") ? .memo : .todo
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let board = preview != nil
    ? BoardModel(store: nil, initial: SelfTest.sample(day: Day.key(Date()), long: args.contains("long")))
    : BoardModel(store: FileStore(dir: Config.dataDir))
let memo = preview != nil
    ? MemoModel(url: nil, initial: "회의 때 나온 이야기\n다음 주 데모 일정 확인\n긴 메모는 줄이 넘어가도 점 뒤 글자 위치에 맞춰 들여쓰기되어서 어디서부터 한 항목인지 바로 보인다")
    : MemoModel(url: Config.dataDir.appendingPathComponent("memo.md"))
let controller = EdgeController(board: board, memo: memo, startOpen: preview)
if args.contains("celebrate") {
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        for it in board.board[.today] where !it.done { board.toggle(it.id) }
    }
}
app.run()
