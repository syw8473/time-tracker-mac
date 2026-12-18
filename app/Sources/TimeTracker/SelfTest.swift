import AppKit
import SwiftUI

/// 開發用：不開視窗，直接跑一輪流程並把畫面存成 PNG
@MainActor
enum SelfTest {
    static func run(outputDir: String) {
        _ = NSApplication.shared
        Sounds.muted = true
        let m = TimerModel()
        let dir = URL(fileURLWithPath: outputDir)

        func wait(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
        func snap(_ name: String) {
            for (suffix, scheme, bg) in [("淺色", ColorScheme.light, Color(white: 0.95)),
                                         ("深色", ColorScheme.dark, Color(white: 0.16))] {
                let view = ContentView(previewMode: true).environmentObject(m)
                    .background(bg)
                    .environment(\.colorScheme, scheme)
                let r = ImageRenderer(content: view)
                r.scale = 2
                if let img = r.nsImage, let tiff = img.tiffRepresentation,
                   let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appendingPathComponent("\(name)_\(suffix).png"))
                }
            }
            print("[\(name)] 狀態=\(m.state) 專注=\(m.focusSeconds)s 暫停=\(m.pausedSeconds)s")
        }

        snap("1_閒置")
        m.taskName = "寫客戶提案"
        m.note = "A 公司年度提案\n先整理預算表"
        m.start(); wait(2.2); snap("2_計時中")
        m.pause(); wait(1.5); snap("3_暫停中")
        m.resume(); wait(1.2); snap("4_繼續")
        m.finish(); snap("5_結束後")
        if let r = m.records.last {
            print("紀錄：\(r.taskName) 專注\(r.focusSeconds)s 暫停\(r.pausedSeconds)s 次數\(r.pauseCount) 段數\(r.segments.count)")
        }
    }
}
