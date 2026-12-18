import SwiftUI

/// 配色：和 App 圖示同一套
enum Theme {
    static let blue = Color(red: 0.20, green: 0.53, blue: 0.96)
    static let orange = Color(red: 1.00, green: 0.62, blue: 0.04)
    static let red = Color(red: 1.00, green: 0.27, blue: 0.23)
    static let green = Color(red: 0.20, green: 0.78, blue: 0.35)
}

/// 圓角按鈕：filled＝實心（主要動作），否則是淡色底
struct PillButtonStyle: ButtonStyle {
    var color: Color
    var filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .foregroundStyle(filled ? Color.white : color)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(filled
                          ? AnyShapeStyle(LinearGradient(colors: [color.opacity(0.85), color],
                                                         startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(color.opacity(0.16)))
            )
            .shadow(color: filled ? color.opacity(0.35) : .clear, radius: 6, y: 3)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

struct ContentView: View {
    @EnvironmentObject var m: TimerModel
    /// 預覽圖用：把輸入框畫成文字（離線畫圖畫不出系統輸入框）
    var previewMode = false

    var body: some View {
        VStack(spacing: 14) {
            header
            fields
            timerDisplay
            buttons
            if !m.records.isEmpty { recent }
        }
        .padding(.horizontal, 18)
        .padding(.top, 30)
        .padding(.bottom, 18)
        .frame(width: 320)
        .animation(.easeInOut(duration: 0.2), value: m.state)
    }

    // MARK: - 上方狀態列

    private var header: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
                .opacity(m.state == .running && Int(m.now.timeIntervalSince1970) % 2 == 1 ? 0.35 : 1)
            Text(statusText)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(statusColor)
            Spacer()
            if let s = m.startedAt {
                Text("開始於 \(Fmt.hm.string(from: s))")
                    .font(.system(size: 11, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusText: String {
        switch m.state {
        case .idle: return "準備開始"
        case .running: return "計時中"
        case .paused: return "暫停中"
        }
    }

    private var statusColor: Color {
        switch m.state {
        case .idle: return .secondary
        case .running: return Theme.green
        case .paused: return Theme.orange
        }
    }

    // MARK: - 任務與說明

    private var fields: some View {
        VStack(spacing: 0) {
            field(icon: "pencil", placeholder: "現在在做什麼？", text: $m.taskName, bold: true, multiline: false)
            Divider().padding(.leading, 34)
            field(icon: "text.alignleft", placeholder: "說明（選填）", text: $m.note, bold: false, multiline: true)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08))
        )
    }

    @ViewBuilder
    private func field(icon: String, placeholder: String, text: Binding<String>, bold: Bool, multiline: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Group {
                if previewMode {
                    Text(text.wrappedValue.isEmpty ? placeholder : text.wrappedValue)
                        .foregroundStyle(text.wrappedValue.isEmpty ? Color.secondary.opacity(0.7) : Color.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if multiline {
                    // Option＋Enter 換行
                    TextField(placeholder, text: text, axis: .vertical)
                        .lineLimit(1...4)
                } else {
                    TextField(placeholder, text: text)
                        .onSubmit { if m.state == .idle { m.start() } }
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: bold ? 14 : 12, weight: bold ? .semibold : .regular))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
    }

    // MARK: - 大時間

    private var timerDisplay: some View {
        VStack(spacing: 4) {
            Text(Fmt.clock(m.focusSeconds))
                .font(.system(size: 48, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(timerColor)
                .contentTransition(.numericText())
            Text(subtitle)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var timerColor: Color {
        switch m.state {
        case .idle: return Color.primary.opacity(0.35)
        case .running: return .primary
        case .paused: return Theme.orange
        }
    }

    private var subtitle: String {
        switch m.state {
        case .idle:
            return m.lastMessage ?? "輸入任務後按「開始」或 Enter"
        case .running:
            return m.pausedSeconds > 0 ? "專注中 · 已暫停 \(Fmt.minutes(m.pausedSeconds))" : "專注中，加油！"
        case .paused:
            return "休息一下 · 已暫停 \(Fmt.minutes(m.pausedSeconds))，按「繼續」回來"
        }
    }

    // MARK: - 按鈕（依狀態顯示）

    private var buttons: some View {
        HStack(spacing: 10) {
            switch m.state {
            case .idle:
                Button { m.start() } label: { Label("開始", systemImage: "play.fill") }
                    .buttonStyle(PillButtonStyle(color: Theme.blue, filled: true))
            case .running:
                Button { m.pause() } label: { Label("暫停", systemImage: "pause.fill") }
                    .buttonStyle(PillButtonStyle(color: Theme.orange, filled: false))
                Button { m.finish() } label: { Label("結束", systemImage: "stop.fill") }
                    .buttonStyle(PillButtonStyle(color: Theme.red, filled: true))
            case .paused:
                Button { m.resume() } label: { Label("繼續", systemImage: "play.fill") }
                    .buttonStyle(PillButtonStyle(color: Theme.blue, filled: true))
                Button { m.finish() } label: { Label("結束", systemImage: "stop.fill") }
                    .buttonStyle(PillButtonStyle(color: Theme.red, filled: false))
            }
        }
    }

    // MARK: - 最近紀錄

    private var recent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("最近紀錄")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
            ForEach(m.records.suffix(3).reversed()) { r in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(r.syncedToCalendar ? Theme.blue : Color.secondary.opacity(0.4))
                        .frame(width: 3, height: 14)
                    Text(r.taskName).lineLimit(1)
                    Spacer()
                    Text("\(Fmt.hm.string(from: r.startedAt))–\(Fmt.hm.string(from: r.endedAt))")
                        .foregroundStyle(.secondary)
                    Text(Fmt.minutes(r.focusSeconds))
                        .fontWeight(.semibold)
                        .frame(width: 64, alignment: .trailing)
                }
                .font(.system(size: 12, design: .rounded).monospacedDigit())
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }
}
