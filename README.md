# 計時小工具

Mac 桌面浮動計時器：輸入任務 → 開始／暫停／結束 → 自動記錄時間。

## 目前進度
- ✅ 第 1 版（2026-11-23）：浮動視窗＋選單列圖示＋本機紀錄
- ✅ 第 2 版（2026-11-23）：結束時自動寫進 iCloud「時間紀錄」行事曆（EventKit，App 會自動建立這本）

## 怎麼用
- 打開：Launchpad 或 Spotlight（⌘＋空白鍵）打「計時小工具」；App 裝在 `/Applications/計時小工具.app`
- 開機會自動打開（選單列 ⏱ →「開機時自動打開」可關掉）
- 選單列 ⏱ →「外觀」：跟隨系統／淺色／深色；「音效」：開始・繼續（Pop）、暫停（Tink）、結束（Glass），可關掉
- 「說明」欄選填，可多行（Option＋Enter 換行），計時中也能隨時補充；會寫進行事曆事件的說明最上方和 CSV
- 視窗可以拖曳，會記住位置；按左上角的 ✕ 只是把視窗藏起來
- 選單列的 ⏱ 圖示：顯示／隱藏視窗、打開紀錄資料夾、結束程式
- 計時中關掉 App 也不會遺失，下次打開會接著算

## 行事曆
- 第一次打開會問「是否允許取用行事曆」→ 按允許
- 目前寫進 **Google「時間紀錄」**日曆（Mac 已登入 Google）；要換可到選單列 ⏱ →「寫入哪個行事曆」
- 換行事曆後，可用「把所有紀錄複製到目前的行事曆」把舊紀錄補過去（不會重複）
- 診斷檔：紀錄資料夾裡的 `calendars.txt` 會列出看得到的行事曆，以及每筆事件在哪一本
- 事件時間＝第一次按開始～按結束；說明欄寫實際專注、暫停次數與每段時段
- 專注不到 1 分鐘的不寫入（避免誤按）
- 沒網路或沒權限時先存本機，下次打開或按「補送未同步紀錄」會補上

## 紀錄存在哪
`~/Library/Application Support/TimeTracker/`
- `records.csv`：可用 Numbers／Excel 開
- `records.json`：給程式用（第 2 版同步日曆時讀取）

## 改程式後重新打包（會自動更新「應用程式」裡的版本）
```bash
cd app && ./build.sh
```

## 自我測試（不碰真正的紀錄）
```bash
cd app && mkdir -p /tmp/tt && TIMETRACKER_DATA_DIR=/tmp/tt ../計時小工具.app/Contents/MacOS/TimeTracker --selftest /tmp/tt
```
- 圖示：`app/icon/draw_icon.swift` 用程式畫（`swift draw_icon.swift A 輸出.png`），轉成 `AppIcon.icns` 後由 build.sh 打包
