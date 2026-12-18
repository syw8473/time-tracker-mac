import EventKit
import Foundation

/// 把紀錄寫進 Mac「行事曆」（Mac 行事曆登入 Google 帳號後，會自動同步到 Google 日曆）
final class CalendarSync {
    let store = EKEventStore()
    private let kEnabled = "calendarSyncEnabled"
    private let kCalendarID = "calendarID"

    enum SyncError: LocalizedError {
        case noAccess, noCalendar
        var errorDescription: String? {
            switch self {
            case .noAccess: return "沒有行事曆權限"
            case .noCalendar: return "找不到可以寫入的行事曆"
            }
        }
    }

    /// 是否要同步（預設開啟）
    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: kEnabled) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: kEnabled) }
    }

    /// 使用者選的行事曆；沒選就用系統預設行事曆
    var selectedCalendarID: String? {
        get { UserDefaults.standard.string(forKey: kCalendarID) }
        set { UserDefaults.standard.set(newValue, forKey: kCalendarID) }
    }

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    var wasDenied: Bool {
        let s = EKEventStore.authorizationStatus(for: .event)
        return s == .denied || s == .restricted
    }

    /// 第一次會跳出系統視窗問「是否允許取用行事曆」
    func requestAccess(_ done: @escaping (Bool) -> Void) {
        if hasAccess { done(true); return }
        store.requestFullAccessToEvents { granted, _ in
            DispatchQueue.main.async { done(granted) }
        }
    }

    /// 可以寫入的行事曆（依帳號、名稱排序）
    func writableCalendars() -> [EKCalendar] {
        guard hasAccess else { return [] }
        return store.calendars(for: .event)
            .filter { $0.allowsContentModifications }
            .sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) }
    }

    static let defaultCalendarTitle = "時間紀錄"

    /// 要寫入的行事曆：使用者選的那本；沒選就用（或建立）iCloud 的「時間紀錄」
    var targetCalendar: EKCalendar? {
        guard hasAccess else { return nil }
        if let id = selectedCalendarID, let c = store.calendar(withIdentifier: id), c.allowsContentModifications {
            return c
        }
        if let c = ensureTimeLogCalendar() {
            selectedCalendarID = c.calendarIdentifier
            return c
        }
        return nil   // 不再自動寫進系統預設行事曆，避免寫到不相關的地方
    }

    /// 找 iCloud 裡的「時間紀錄」行事曆，沒有就建立一本
    private func ensureTimeLogCalendar() -> EKCalendar? {
        if let existing = store.calendars(for: .event).first(where: {
            $0.title == Self.defaultCalendarTitle && $0.allowsContentModifications
        }) {
            return existing
        }
        let sources = store.sources
        guard let source = sources.first(where: { $0.sourceType == .calDAV && $0.title == "iCloud" })
                ?? sources.first(where: { $0.sourceType == .calDAV })
                ?? sources.first(where: { $0.sourceType == .local }) else { return nil }
        let cal = EKCalendar(for: .event, eventStore: store)
        cal.title = Self.defaultCalendarTitle
        cal.source = source
        cal.cgColor = CGColor(red: 0.20, green: 0.60, blue: 0.86, alpha: 1)
        do {
            try store.saveCalendar(cal, commit: true)
            return cal
        } catch {
            return nil
        }
    }

    func eventTitle(for r: SessionRecord) -> String { "\(r.taskName)（\(Fmt.minutes(r.focusSeconds))）" }

    /// 找某筆紀錄對應的事件：先用編號找；找不到（iCloud 同步後編號會變）就用時間＋標題找
    func findEvent(for r: SessionRecord, in calendars: [EKCalendar]? = nil) -> EKEvent? {
        guard hasAccess else { return nil }
        if let id = r.calendarEventID, let e = store.event(withIdentifier: id),
           calendars == nil || calendars!.contains(where: { $0.calendarIdentifier == e.calendar.calendarIdentifier }) {
            return e
        }
        let pred = store.predicateForEvents(withStart: r.startedAt.addingTimeInterval(-60),
                                            end: r.endedAt.addingTimeInterval(60), calendars: calendars)
        return store.events(matching: pred).first {
            $0.title == eventTitle(for: r)
                && abs($0.startDate.timeIntervalSince(r.startedAt)) < 2
                && ($0.notes ?? "").contains("計時小工具")
        }
    }

    enum MoveResult { case moved(String), alreadyThere(String), notFound }

    /// 把事件搬到目前的目標行事曆（搬移，不刪除）
    func move(_ r: SessionRecord) -> MoveResult {
        guard let target = targetCalendar, let e = findEvent(for: r) else { return .notFound }
        if e.calendar.calendarIdentifier == target.calendarIdentifier { return .alreadyThere(e.eventIdentifier ?? "") }
        e.calendar = target
        if (try? store.save(e, span: .thisEvent, commit: true)) != nil { return .moved(e.eventIdentifier ?? "") }
        return .notFound
    }

    /// 診斷用：列出看得到的帳號與行事曆，存成 calendars.txt
    func writeDiagnostics(to folder: URL, records: [SessionRecord] = []) {
        guard hasAccess else { return }
        func kind(_ t: EKSourceType) -> String {
            switch t {
            case .local: return "本機（不會同步）"
            case .calDAV: return "CalDAV（iCloud／Google 等）"
            case .exchange: return "Exchange"
            case .subscribed: return "訂閱（唯讀）"
            case .birthdays: return "生日"
            default: return "其他"
            }
        }
        var lines = ["系統預設行事曆：\(store.defaultCalendarForNewEvents.map { "\($0.title)（\($0.source.title)）" } ?? "無")",
                     "目前寫入：\(targetCalendar.map { "\($0.title)（\($0.source.title)）" } ?? "無")", ""]
        for s in store.sources {
            lines.append("帳號：\(s.title) — \(kind(s.sourceType))")
            for c in s.calendars(for: .event) {
                lines.append("   \(c.allowsContentModifications ? "✏️" : "🔒") \(c.title)  [\(c.calendarIdentifier)]")
            }
        }
        lines.append("")
        lines.append("已寫入的事件在哪本行事曆：")
        for r in records where r.syncedToCalendar {
            if let e = findEvent(for: r) {
                lines.append("   \(e.title ?? "") → \(e.calendar.title)（\(e.calendar.source.title)）")
            } else {
                lines.append("   （找不到：\(r.taskName)）")
            }
        }
        try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent("calendars.txt"), atomically: true, encoding: .utf8)
    }

    /// 寫入一筆紀錄，回傳行事曆事件的編號
    func write(_ r: SessionRecord) throws -> String {
        guard hasAccess else { throw SyncError.noAccess }
        guard let cal = targetCalendar else { throw SyncError.noCalendar }

        let e = EKEvent(eventStore: store)
        e.calendar = cal
        e.title = eventTitle(for: r)
        e.startDate = r.startedAt
        e.endDate = r.endedAt
        e.availability = .free   // 不要讓別人看到你「忙碌」，只是紀錄

        var lines: [String] = []
        if let n = r.note { lines.append(n); lines.append("") }
        lines.append("⏱ 實際專注：\(Fmt.minutes(r.focusSeconds))")
        if r.pauseCount > 0 {
            lines.append("⏸ 暫停：\(r.pauseCount) 次，共 \(Fmt.minutes(r.pausedSeconds))")
            lines.append("📍 專注時段：")
            for s in r.segments {
                lines.append("   \(Fmt.hm.string(from: s.start))–\(Fmt.hm.string(from: s.end))")
            }
        }
        lines.append("— 由「計時小工具」記錄")
        e.notes = lines.joined(separator: "\n")

        try store.save(e, span: .thisEvent, commit: true)
        return e.eventIdentifier ?? ""
    }
}
