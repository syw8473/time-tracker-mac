import Foundation

/// 把紀錄存在 ~/Library/Application Support/TimeTracker/
/// （上架 App Store 開沙盒後，系統會自動改存到 App 專屬的資料夾，程式不用改）
struct Storage {
    let folder: URL

    init() {
        if let custom = ProcessInfo.processInfo.environment["TIMETRACKER_DATA_DIR"] {
            folder = URL(fileURLWithPath: custom, isDirectory: true)   // 測試用，不碰到真正的紀錄
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            folder = base.appendingPathComponent("TimeTracker", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private var recordsURL: URL { folder.appendingPathComponent("records.json") }
    private var csvURL: URL { folder.appendingPathComponent("records.csv") }
    private var activeURL: URL { folder.appendingPathComponent("active.json") }

    private func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
    private func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    func loadRecords() -> [SessionRecord] {
        guard let data = try? Data(contentsOf: recordsURL) else { return [] }
        return (try? decoder().decode([SessionRecord].self, from: data)) ?? []
    }

    func saveRecords(_ records: [SessionRecord]) {
        if let data = try? encoder().encode(records) {
            try? data.write(to: recordsURL, options: .atomic)
        }
        // 同時存一份 CSV，可以直接用 Numbers / Excel 打開
        var lines = ["任務,說明,開始,結束,專注分鐘,暫停分鐘,暫停次數,行事曆"]
        for r in records {
            func q(_ t: String) -> String { "\"" + t.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
            lines.append([q(r.taskName), q(r.note ?? ""),
                          Fmt.full.string(from: r.startedAt),
                          Fmt.full.string(from: r.endedAt),
                          String(format: "%.1f", Double(r.focusSeconds) / 60),
                          String(format: "%.1f", Double(r.pausedSeconds) / 60),
                          String(r.pauseCount),
                          r.syncedToCalendar ? "已寫入" : (r.calendarSkipped == true ? "太短略過" : "未同步")
                         ].joined(separator: ","))
        }
        // 加 BOM，Excel 打開中文才不會亂碼
        try? ("\u{FEFF}" + lines.joined(separator: "\n")).write(to: csvURL, atomically: true, encoding: .utf8)
    }

    func loadActive() -> ActiveSession? {
        guard let data = try? Data(contentsOf: activeURL) else { return nil }
        return try? decoder().decode(ActiveSession.self, from: data)
    }

    func saveActive(_ a: ActiveSession?) {
        if let a, let data = try? encoder().encode(a) {
            try? data.write(to: activeURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: activeURL)   // 計時結束，清掉「進行中」暫存
        }
    }
}
