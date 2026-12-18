import AppKit
import SwiftUI
import Combine
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let calendar = CalendarSync()
    lazy var model = TimerModel(calendar: calendar)
    private var panel: NSPanel!
    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppearanceMode.current.apply()
        setupPanel()
        setupStatusItem()
        model.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatusTitle() }
            .store(in: &cancellables)
        updateStatusTitle()
        panel.orderFrontRegardless()
        setupLoginItemOnce()
        let loginStatus: String = {
            switch SMAppService.mainApp.status {
            case .enabled: return "已開啟"
            case .requiresApproval: return "等待在系統設定核准"
            case .notRegistered: return "未設定"
            default: return "找不到"
            }
        }()
        try? "App 位置：\(Bundle.main.bundlePath)\n開機自動打開：\(loginStatus)\n"
            .write(to: model.recordsFolder.appendingPathComponent("app-status.txt"), atomically: true, encoding: .utf8)

        // 一打開就先要行事曆權限，並補送之前沒寫進去的紀錄
        if calendar.enabled {
            calendar.requestAccess { [weak self] _ in
                guard let self else { return }
                self.model.migrateOldEventsOnce()
                self.model.copyToNewCalendarOnce()
                self.model.syncPending(announce: false)
                self.calendar.writeDiagnostics(to: self.model.recordsFolder,
                                               records: self.model.records)
            }
        }
    }

    // MARK: - 浮動視窗（永遠在最上層、每個桌面都看得到、可拖曳）

    private func setupPanel() {
        let controller = NSHostingController(rootView: ContentView().environmentObject(model))
        controller.sizingOptions = [.preferredContentSize]   // 內容變多（例如出現最近紀錄）時，視窗自動長高

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "計時小工具"
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentViewController = controller
        let size = controller.sizeThatFits(in: NSSize(width: 320, height: 2000))
        panel.setContentSize(size)

        // 記住上次的位置（只記位置，大小由內容決定）；第一次開啟放在螢幕右上角
        if let saved = UserDefaults.standard.string(forKey: "TimerPanelOrigin") {
            panel.setFrameTopLeftPoint(NSPointFromString(saved))
        } else if let screen = NSScreen.main {
            let v = screen.visibleFrame
            panel.setFrameTopLeftPoint(NSPoint(x: v.maxX - panel.frame.width - 20, y: v.maxY - 20))
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            guard let f = self?.panel.frame else { return }
            UserDefaults.standard.set(NSStringFromPoint(NSPoint(x: f.minX, y: f.maxY)), forKey: "TimerPanelOrigin")
        }
    }

    // MARK: - 選單列圖示

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)

        let menu = NSMenu()
        menu.delegate = self   // 每次打開選單時重建，行事曆清單才會是最新的
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, _ key: String = "", to m: NSMenu = menu) -> NSMenuItem {
            let item = m.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            return item
        }

        _ = add("顯示／隱藏計時視窗", #selector(togglePanel), "t")
        menu.addItem(.separator())

        // 行事曆設定
        add("同步到行事曆", #selector(toggleSync)).state = calendar.enabled ? .on : .off

        let calItem = add("寫入哪個行事曆", nil)
        let sub = NSMenu()
        if calendar.hasAccess {
            let current = calendar.targetCalendar?.calendarIdentifier
            var lastSource = ""
            for c in calendar.writableCalendars() {
                if c.source.title != lastSource {
                    if !lastSource.isEmpty { sub.addItem(.separator()) }
                    sub.addItem(NSMenuItem.sectionHeader(title: c.source.title))
                    lastSource = c.source.title
                }
                let item = add(c.title, #selector(chooseCalendar(_:)), to: sub)
                item.representedObject = c.calendarIdentifier
                item.state = c.calendarIdentifier == current ? .on : .off
                let dot = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { r in
                    c.color.setFill(); NSBezierPath(ovalIn: r).fill(); return true
                }
                item.image = dot
            }
        } else {
            sub.addItem(withTitle: calendar.wasDenied ? "行事曆權限被拒絕了" : "尚未取得行事曆權限", action: nil, keyEquivalent: "")
            _ = add(calendar.wasDenied ? "到系統設定打開權限…" : "要求行事曆權限", #selector(fixAccess), to: sub)
        }
        calItem.submenu = sub

        _ = add("把所有紀錄複製到目前的行事曆", calendar.hasAccess ? #selector(copyAll) : nil)
        let n = model.unsyncedCount
        let retry = add(n > 0 ? "補送未同步紀錄（\(n) 筆）" : "沒有未同步的紀錄", n > 0 ? #selector(retrySync) : nil)
        retry.isEnabled = n > 0

        menu.addItem(.separator())
        // 外觀
        let appearanceItem = add("外觀", nil)
        let appearanceMenu = NSMenu()
        for mode in AppearanceMode.allCases {
            let item = add(mode.title, #selector(chooseAppearance(_:)), to: appearanceMenu)
            item.representedObject = mode.rawValue
            item.state = AppearanceMode.current == mode ? .on : .off
        }
        appearanceItem.submenu = appearanceMenu
        add("音效", #selector(toggleSounds)).state = Sounds.enabled ? .on : .off
        menu.addItem(.separator())

        add("開機時自動打開", #selector(toggleLoginItem)).state =
            SMAppService.mainApp.status == .enabled ? .on : .off
        _ = add("打開紀錄資料夾", #selector(openRecordsFolder))
        menu.addItem(.separator())
        _ = add("結束計時小工具", #selector(quit), "q")
    }

    @objc private func chooseAppearance(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = AppearanceMode(rawValue: raw) {
            AppearanceMode.current = mode
        }
    }

    @objc private func toggleSounds() {
        Sounds.enabled.toggle()
        if Sounds.enabled { Sounds.play(.start) }   // 打開時播一聲，讓你知道有聲音
    }

    @objc private func toggleLoginItem() {
        let s = SMAppService.mainApp
        if s.status == .enabled { try? s.unregister() } else { try? s.register() }
        UserDefaults.standard.set(true, forKey: "loginItemConfigured")
    }

    /// 從「應用程式」資料夾第一次打開時，自動設定開機打開（之後以使用者在選單的選擇為準）
    private func setupLoginItemOnce() {
        guard Bundle.main.bundlePath.hasPrefix("/Applications/"),
              !UserDefaults.standard.bool(forKey: "loginItemConfigured") else { return }
        do {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: "loginItemConfigured")
        } catch {
            NSLog("開機自動打開設定失敗：\(error)")
        }
    }

    @objc private func toggleSync() {
        calendar.enabled.toggle()
        if calendar.enabled { model.syncPending(announce: true) }
    }

    @objc private func chooseCalendar(_ sender: NSMenuItem) {
        calendar.selectedCalendarID = sender.representedObject as? String
    }

    @objc private func copyAll() { model.copyAllToCurrentCalendar(announce: true) }

    @objc private func retrySync() { model.syncPending(announce: true) }

    @objc private func fixAccess() {
        if calendar.wasDenied {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
        } else {
            calendar.requestAccess { _ in }
        }
    }

    private func updateStatusTitle() {
        let s = Fmt.clock(model.focusSeconds)
        switch model.state {
        case .idle:    statusItem.button?.title = "⏱"
        case .running: statusItem.button?.title = "⏱ \(s)"
        case .paused:  statusItem.button?.title = "⏸ \(s)"
        }
    }

    @objc private func togglePanel() {
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    @objc private func openRecordsFolder() {
        NSWorkspace.shared.open(model.recordsFolder)
    }

    @objc private func quit() {
        NSApp.terminate(nil)   // 進行中的計時已自動存檔，下次打開會接著算
    }
}
