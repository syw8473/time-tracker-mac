import AppKit

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--selftest"), i + 1 < args.count {
    // 自我測試：跑一次 開始→暫停→繼續→結束，每一步存一張畫面
    MainActor.assumeIsolated { SelfTest.run(outputDir: args[i + 1]) }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // 不佔 Dock，只出現在選單列與桌面
app.run()
