import Foundation
import Combine

enum TimerState { case idle, running, paused }

/// 一段「真的在做事」的時間（兩次暫停之間）
struct Segment: Codable {
    var start: Date
    var end: Date
}

/// 正在進行中的計時（存檔用：App 關掉再開也能接著算）
struct ActiveSession: Codable {
    var taskName: String
    var note: String?
    var startedAt: Date
    var segments: [Segment]
    var currentStart: Date?   // 有值＝計時中；nil＝暫停中
    var pauseCount: Int
}

/// 一筆完成的紀錄
struct SessionRecord: Codable, Identifiable {
    var id = UUID()
    var taskName: String
    var note: String?
    var startedAt: Date
    var endedAt: Date
    var focusSeconds: Int
    var pausedSeconds: Int
    var pauseCount: Int
    var segments: [Segment]
    var syncedToCalendar = false
    var calendarEventID: String?
    var calendarSkipped: Bool?     // true＝太短，不寫入行事曆（用 Optional，舊紀錄才讀得進來）

    var needsSync: Bool { !syncedToCalendar && calendarSkipped != true }
}

final class TimerModel: ObservableObject {
    @Published var taskName: String = "" {
        didSet {
            guard active != nil, taskName != active?.taskName else { return }
            active?.taskName = taskName
            saveActive()
        }
    }
    @Published var note: String = "" {
        didSet {
            guard active != nil, note != (active?.note ?? "") else { return }
            active?.note = note
            saveActive()
        }
    }
    @Published private(set) var active: ActiveSession?
    @Published private(set) var records: [SessionRecord] = []
    @Published private(set) var now = Date()
    @Published private(set) var lastMessage: String?

    private var ticker: Timer?
    private let store = Storage()
    let calendar: CalendarSync?

    /// 專注少於這個秒數，不寫入行事曆（避免誤按把行事曆弄亂）
    static let minSyncSeconds = 60

    init(calendar: CalendarSync? = nil) {
        self.calendar = calendar
        records = store.loadRecords()
        if let saved = store.loadActive() {
            active = saved
            taskName = saved.taskName
            note = saved.note ?? ""
        }
        ticker = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.now = Date() }
        RunLoop.main.add(ticker!, forMode: .common)
    }

    // MARK: - 狀態與計算

    var state: TimerState {
        guard let a = active else { return .idle }
        return a.currentStart == nil ? .paused : .running
    }

    /// 實際專注秒數（扣掉暫停）
    var focusSeconds: Int {
        guard let a = active else { return 0 }
        var total = a.segments.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
        if let cs = a.currentStart { total += now.timeIntervalSince(cs) }
        return max(0, Int(total))
    }

    /// 暫停總秒數
    var pausedSeconds: Int {
        guard let a = active else { return 0 }
        return max(0, Int(now.timeIntervalSince(a.startedAt)) - focusSeconds)
    }

    var startedAt: Date? { active?.startedAt }

    // MARK: - 按鈕動作

    func start() {
        guard active == nil else { return }
        let t = Date()
        now = t
        active = ActiveSession(taskName: cleanName, note: cleanNote, startedAt: t, segments: [], currentStart: t, pauseCount: 0)
        lastMessage = nil
        saveActive()
        Sounds.play(.start)
    }

    func pause() {
        guard var a = active, let cs = a.currentStart else { return }
        let t = Date()
        a.segments.append(Segment(start: cs, end: t))
        a.currentStart = nil
        a.pauseCount += 1
        active = a
        now = t
        saveActive()
        Sounds.play(.pause)
    }

    func resume() {
        guard var a = active, a.currentStart == nil else { return }
        let t = Date()
        a.currentStart = t
        active = a
        now = t
        saveActive()
        Sounds.play(.start)
    }

    func togglePause() { state == .running ? pause() : resume() }

    func finish() {
        guard var a = active else { return }
        let t = Date()
        if let cs = a.currentStart {
            a.segments.append(Segment(start: cs, end: t))
            a.currentStart = nil
        }
        let focus = Int(a.segments.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) })
        let record = SessionRecord(
            taskName: cleanName,
            note: cleanNote,
            startedAt: a.startedAt,
            endedAt: t,
            focusSeconds: focus,
            pausedSeconds: max(0, Int(t.timeIntervalSince(a.startedAt)) - focus),
            pauseCount: a.pauseCount,
            segments: a.segments
        )
        Sounds.play(.finish)
        var rec = record
        let tooShort = rec.focusSeconds < Self.minSyncSeconds
        if tooShort { rec.calendarSkipped = true }
        records.append(rec)
        store.saveRecords(records)
        active = nil
        store.saveActive(nil)
        now = t
        lastMessage = "已記錄「\(rec.taskName)」專注 \(Fmt.minutes(rec.focusSeconds))"
            + (tooShort && calendar?.enabled == true ? "（未滿 1 分鐘，不寫入行事曆）" : "")
        taskName = ""
        note = ""
        if !tooShort { syncPending(announce: true) }
    }

    // MARK: - 行事曆同步

    var unsyncedCount: Int { records.filter(\.needsSync).count }

    /// 把還沒寫入行事曆的紀錄全部補送；announce＝在畫面下方顯示結果
    func syncPending(announce: Bool) {
        guard let cal = calendar, cal.enabled, unsyncedCount > 0 else { return }
        cal.requestAccess { [weak self] granted in
            guard let self else { return }
            guard granted else {
                if announce { self.appendMessage("沒有行事曆權限，紀錄先存在本機") }
                return
            }
            var ok = 0
            var failure: String?
            for i in self.records.indices where self.records[i].needsSync {
                do {
                    let id = try cal.write(self.records[i])
                    self.records[i].syncedToCalendar = true
                    self.records[i].calendarEventID = id
                    ok += 1
                } catch {
                    failure = error.localizedDescription
                }
            }
            if ok > 0 { self.store.saveRecords(self.records) }
            guard announce else { return }
            if let failure {
                self.appendMessage("行事曆寫入失敗（\(failure)），之後會自動補送")
            } else if ok > 0 {
                self.appendMessage("已寫入行事曆「\(cal.targetCalendar?.title ?? "")」")
            }
        }
    }

    /// 一次性搬移：第 2 版初期沒有選行事曆，事件寫進了系統預設行事曆，這裡把它們搬到「時間紀錄」
    func migrateOldEventsOnce() {
        let key = "migratedToTimeLog_v2"
        guard let cal = calendar, cal.hasAccess, !UserDefaults.standard.bool(forKey: key) else { return }
        var moved = 0, rewrite = 0
        for i in records.indices where records[i].syncedToCalendar {
            switch cal.move(records[i]) {
            case .moved(let id):
                records[i].calendarEventID = id; moved += 1
            case .alreadyThere(let id):
                records[i].calendarEventID = id
            case .notFound:
                // 原本的事件不見了（可能整本行事曆被刪掉）→ 標成未同步，等一下重新寫入
                records[i].syncedToCalendar = false
                records[i].calendarEventID = nil
                rewrite += 1
            }
        }
        store.saveRecords(records)
        UserDefaults.standard.set(true, forKey: key)
        if (moved > 0 || rewrite > 0), state == .idle {
            lastMessage = "已把 \(moved + rewrite) 筆舊紀錄放到「\(cal.targetCalendar?.title ?? "")」"
        }
    }

    /// 把已寫入行事曆的紀錄，複製一份到目前選的行事曆（已經在那本的會跳過，不會重複）
    @discardableResult
    func copyAllToCurrentCalendar(announce: Bool) -> Int {
        guard let cal = calendar, cal.hasAccess, let target = cal.targetCalendar else { return 0 }
        var copied = 0
        for i in records.indices where records[i].syncedToCalendar {
            if let e = cal.findEvent(for: records[i], in: [target]) {
                records[i].calendarEventID = e.eventIdentifier
                continue
            }
            if let id = try? cal.write(records[i]) {
                records[i].calendarEventID = id
                copied += 1
            }
        }
        store.saveRecords(records)
        if announce, state == .idle {
            lastMessage = copied > 0 ? "已複製 \(copied) 筆紀錄到「\(target.title)」" : "「\(target.title)」裡已經有所有紀錄了"
        }
        return copied
    }

    /// 一次性：換到 Google「時間紀錄」後，把舊紀錄複製過去
    func copyToNewCalendarOnce() {
        let key = "copiedToGoogleTimeLog_v3"
        guard calendar?.hasAccess == true, !UserDefaults.standard.bool(forKey: key) else { return }
        copyAllToCurrentCalendar(announce: true)
        UserDefaults.standard.set(true, forKey: key)
    }

    private func appendMessage(_ s: String) {
        guard state == .idle else { return }
        lastMessage = (lastMessage.map { $0 + "\n" } ?? "") + s
    }

    var recordsFolder: URL { store.folder }

    // MARK: - 小工具

    private var cleanName: String {
        let n = taskName.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? "未命名任務" : n
    }

    private var cleanNote: String? {
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? nil : n
    }

    private func saveActive() { store.saveActive(active) }
}

/// 時間格式
enum Fmt {
    static func clock(_ s: Int) -> String {
        String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
    static func minutes(_ s: Int) -> String {
        let m = s / 60
        if m >= 60 { return "\(m / 60) 小時 \(m % 60) 分" }
        if m == 0 { return "\(s) 秒" }
        return "\(m) 分"
    }
    static let hm: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()
    static let full: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f
    }()
}
