import Foundation

/// --selftest : 파일 형식·날짜 넘김 규칙 점검. 파일 시험은 임시 폴더에서 하고 끝나면 지운다.
enum SelfTest {
    static func sample(day: String, long: Bool = false) -> Board {
        var b = Board(day: day)
        b[.today] = [Item(text: "주간 보고 정리"), Item(text: "메일 답장", doneTime: "10:32"), Item(text: "회의 자료 검토 후 결과 수치를 공유 문서 표에 채우고 팀 채널에 공유")]
        b[.tomorrow] = [Item(text: "주간 일정 정리")]
        b[.later] = [Item(text: "KPI 초안 작성")]
        if long { for i in 1...14 { b[i % 2 == 0 ? .today : .later].append(Item(text: "추가 할 일 \(i)")) } }
        return b
    }

    static func run() -> Bool {
        var fail = 0
        func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
            print(ok ? "PASS" : "FAIL", name, ok ? "" : detail())
            if !ok { fail += 1 }
        }

        // 1. 마크다운 왕복
        let b = sample(day: "2026-12-01")
        let md = Markdown.render(b)
        let back = Markdown.parse(md)
        check("마크다운 왕복", back.day == b.day && back.content == b.content, "\n\(md)")

        // 2. 빈 줄은 파일에 쓰지 않음
        var withBlank = b
        withBlank[.today].append(Item(text: "   "))
        check("빈 줄 제외", Markdown.render(withBlank) == md)

        // 3. 손으로 쓴 형식도 읽음 ([X], 시각 없는 완료, 모르는 칸 무시)
        let hand = "<!-- day: 2026-12-01 -->\n## 오늘\n- [X] 손으로 체크\n- [ ] 남은 일\n## 메모\n- [ ] 무시될 줄\n## 내일\n- [ ] 내일 일\n"
        let h = Markdown.parse(hand)
        check("손으로 쓴 형식", h[.today].map(\.text) == ["손으로 체크", "남은 일"] && h[.today][0].doneTime == ""
              && h[.tomorrow].map(\.text) == ["내일 일"] && h[.later].isEmpty, "\(h.content)")

        // 4. 같은 날이면 그대로
        check("같은 날 유지", Rules.rollover(b, to: "2026-12-01") == b)

        // 5. 날짜 넘김: 완료 제거, 남은 오늘 + 어제의 내일, 나중에 유지
        var y = Board(day: "2026-12-01")
        y[.today] = [Item(text: "A"), Item(text: "B", doneTime: "11:00")]
        y[.tomorrow] = [Item(text: "C"), Item(text: "D", doneTime: "12:00")]
        y[.later] = [Item(text: "E"), Item(text: "F", doneTime: "13:00"), Item(text: "")]
        let r = Rules.rollover(y, to: "2026-12-02")
        check("날짜 넘김", r.day == "2026-12-02" && r[.today].map(\.text) == ["A", "C"]
              && r[.tomorrow].isEmpty && r[.later].map(\.text) == ["E"], "\(r.content)")

        // 6. 하루 기록: 완료를 시각순으로, 남은 일은 칸별로
        let snap = Rules.snapshot(y)
        check("하루 기록", snap.contains("- 11:00 B (오늘)\n- 12:00 D (내일)\n- 13:00 F (나중에)")
              && snap.contains("## 남은 일 · 오늘\n- A") && !snap.contains("- \n"), "\n\(snap)")

        // 7. 파일 쓰기·읽기 (임시 폴더)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("todo-selftest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = FileStore(dir: tmp)
        do {
            try store.write(b)
            let read = store.read()
            let day = try String(contentsOf: store.daysURL.appendingPathComponent("2026-12-01.md"), encoding: .utf8)
            check("파일 저장·읽기", read?.content == b.content && day.contains("10:32 메일 답장"))
        } catch {
            check("파일 저장·읽기", false, "\(error)")
        }

        // 8. 빈 보드는 하루 기록을 만들지 않음
        let tmp2 = tmp.appendingPathComponent("empty")
        do {
            try FileStore(dir: tmp2).write(Board(day: "2026-12-03"))
            let exists = FileManager.default.fileExists(atPath: tmp2.appendingPathComponent("days/2026-12-03.md").path)
            check("빈 보드 기록 없음", !exists)
        } catch {
            check("빈 보드 기록 없음", false, "\(error)")
        }

        // 9. 메모: 지운 내용은 파일에서도 사라지고, 다 비우면 파일 삭제
        let memoURL = tmp.appendingPathComponent("memo.md")
        let m = MemoModel(url: memoURL)
        m.setText("첫 줄\n둘째 줄")
        m.saveNow()
        let full = try? String(contentsOf: memoURL, encoding: .utf8)
        m.setText("첫 줄")
        m.saveNow()
        let cut = try? String(contentsOf: memoURL, encoding: .utf8)
        m.setText("  \n")
        m.saveNow()
        check("메모 덮어쓰기·비우면 삭제", full == "첫 줄\n둘째 줄" && cut == "첫 줄"
              && !FileManager.default.fileExists(atPath: memoURL.path), "full=\(full ?? "nil") cut=\(cut ?? "nil")")

        print(fail == 0 ? "ALL PASS" : "\(fail) FAIL")
        return fail == 0
    }
}
