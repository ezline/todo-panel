import Foundation

enum Section: Int, CaseIterable, Identifiable {
    case today, tomorrow, later
    var id: Int { rawValue }
    var title: String { ["오늘", "내일", "나중에"][rawValue] }
    var moveTitle: String { ["오늘로 옮기기", "내일로 옮기기", "나중으로 옮기기"][rawValue] }
}

struct Item: Identifiable, Equatable {
    var id = UUID()
    var text = ""
    var doneTime: String? = nil   // "HH:mm". 시각 없이 손으로 [x] 한 줄은 ""
    var done: Bool { doneTime != nil }
    var isBlank: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
}

struct Board: Equatable {
    var day: String
    var lists: [[Item]] = [[], [], []]

    subscript(s: Section) -> [Item] {
        get { lists[s.rawValue] }
        set { lists[s.rawValue] = newValue }
    }

    /// id 를 빼고 내용만 비교 (파일 왕복 검증용)
    var content: [[String]] {
        lists.map { $0.filter { !$0.isBlank }.map { "\($0.done ? "x" : " ") \($0.text) \($0.doneTime ?? "")" } }
    }
}

enum Day {
    static func key(_ date: Date, _ cal: Calendar = .current) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func time(_ date: Date, _ cal: Calendar = .current) -> String {
        let c = cal.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }
}

/// todo.md 형식. 사람·Claude 가 그대로 읽고 고칠 수 있게 마크다운 체크리스트로 둔다.
enum Markdown {
    private static let dayPrefix = "<!-- day: "
    private static let donePrefix = "<!-- done "

    static func render(_ b: Board) -> String {
        var out = ["\(dayPrefix)\(b.day) -->", ""]
        for s in Section.allCases {
            out.append("## \(s.title)")
            for it in b[s] where !it.isBlank {
                let t = it.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                switch it.doneTime {
                case nil: out.append("- [ ] \(t)")
                case ""?: out.append("- [x] \(t)")
                case let d?: out.append("- [x] \(t) \(donePrefix)\(d) -->")
                }
            }
            out.append("")
        }
        return out.joined(separator: "\n")
    }

    static func parse(_ text: String) -> Board {
        var b = Board(day: "")
        var cur: Section?
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix(dayPrefix), line.hasSuffix("-->") {
                b.day = String(line.dropFirst(dayPrefix.count).dropLast(3)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("## ") {
                let name = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                cur = Section.allCases.first { $0.title == name }
            } else if let s = cur, line.count >= 5, line.hasPrefix("- [") {
                let mark = line[line.index(line.startIndex, offsetBy: 3)]
                guard line[line.index(line.startIndex, offsetBy: 4)] == "]" else { continue }
                var t = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                switch mark {
                case " ":
                    b[s].append(Item(text: t))
                case "x", "X":
                    var d = ""
                    if t.hasSuffix("-->"), let r = t.range(of: donePrefix, options: .backwards) {
                        d = String(t[r.upperBound..<t.index(t.endIndex, offsetBy: -3)]).trimmingCharacters(in: .whitespaces)
                        t = String(t[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                    }
                    b[s].append(Item(text: t, doneTime: d))
                default:
                    continue
                }
            }
        }
        return b
    }
}

enum Rules {
    /// 날짜 넘김: 완료는 비우고, 남은 '오늘' 아래로 어제의 '내일'을 합친다. '나중에'는 남은 것만 유지.
    static func rollover(_ b: Board, to today: String) -> Board {
        guard b.day != today else { return b }
        let keep: ([Item]) -> [Item] = { $0.filter { !$0.done && !$0.isBlank } }
        var n = Board(day: today)
        n[.today] = keep(b[.today]) + keep(b[.tomorrow])
        n[.later] = keep(b[.later])
        return n
    }

    /// days/<날짜>.md 내용. 그날 완료한 일과 남은 일을 한 장으로.
    static func snapshot(_ b: Board) -> String {
        var done: [(String, String, Section)] = []
        for s in Section.allCases {
            for it in b[s] where it.done && !it.isBlank { done.append((it.doneTime ?? "", it.text, s)) }
        }
        done.sort { ($0.0.isEmpty ? "99" : $0.0) < ($1.0.isEmpty ? "99" : $1.0) }

        var out = ["# \(b.day)", "", "## 완료"]
        out += done.isEmpty ? ["- (없음)"] : done.map { "- \($0.0.isEmpty ? "--:--" : $0.0) \($0.1) (\($0.2.title))" }
        for s in Section.allCases {
            out += ["", "## 남은 일 · \(s.title)"]
            let rest = b[s].filter { !$0.done && !$0.isBlank }
            out += rest.isEmpty ? ["- (없음)"] : rest.map { "- \($0.text)" }
        }
        out.append("")
        return out.joined(separator: "\n")
    }
}

func modificationDate(_ url: URL) -> Date? {
    (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
}

struct FileStore {
    let dir: URL
    var todoURL: URL { dir.appendingPathComponent("todo.md") }
    var daysURL: URL { dir.appendingPathComponent("days", isDirectory: true) }

    func mtime() -> Date? { modificationDate(todoURL) }

    func read() -> Board? {
        guard let s = try? String(contentsOf: todoURL, encoding: .utf8) else { return nil }
        return Markdown.parse(s)
    }

    /// .atomic: 임시 파일에 쓰고 바꿔치기. 쓰는 중에 꺼져도 기존 파일이 깨지지 않는다.
    func write(_ b: Board) throws {
        try FileManager.default.createDirectory(at: daysURL, withIntermediateDirectories: true)
        try Data(Markdown.render(b).utf8).write(to: todoURL, options: .atomic)
        guard !b.day.isEmpty, b.lists.joined().contains(where: { !$0.isBlank }) else { return }
        try Data(Rules.snapshot(b).utf8).write(to: daysURL.appendingPathComponent("\(b.day).md"), options: .atomic)
    }
}
