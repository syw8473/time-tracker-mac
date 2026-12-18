import AppKit

/// 音效：用 macOS 內建的系統音效，不用另外附檔案
enum Sounds {
    enum Event: String {
        case start = "Pop"      // 開始、繼續：輕快的「啵」
        case pause = "Tink"     // 暫停：輕輕「叮」一聲
        case finish = "Glass"   // 結束：清脆的完成音
    }

    static var muted = false   // 自我測試時關掉
    private static let key = "soundsEnabled"

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func play(_ e: Event) {
        guard enabled, !muted else { return }
        NSSound(named: NSSound.Name(e.rawValue))?.play()
    }
}

/// 外觀：跟隨系統／淺色／深色
enum AppearanceMode: String, CaseIterable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: return "跟隨系統（白天淺色、晚上深色）"
        case .light: return "淺色"
        case .dark: return "深色"
        }
    }

    private static let key = "appearanceMode"

    static var current: AppearanceMode {
        get { AppearanceMode(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key); newValue.apply() }
    }

    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
