# 雙北公車 iOS 原生版（SwiftUI）

雙北公車網站的原生 iOS 版 v1.2（v3 Liquid Glass 玻璃 UI）。透過既有 Cloudflare Worker proxy
（`https://bus-api-tw.rmcpmstore.workers.dev/api/bus`）呼叫 TDX 即時資料，
不需要另外申請金鑰。最低支援 iOS 17。

## 功能

- 路線搜尋：臺北／新北精準比對優先、查無再 contains 模糊搜尋，結果清單顯示路線名、起訖站、縣市
- 路線頁：去／返程切換（往 XXX）、搜尋後自動切換到有車方向、站牌 ETA
  （進站中／約 X 分／尚未發車／交管不停靠／末班車已過／今日未營運）、
  每 15 秒自動更新、下拉手動更新
- MapKit 地圖：站牌標記、即時車輛標記（點選看車牌／速度／GPS 時間／低地板）、
  Shape 真實軌跡（失敗退回站牌連線）、使用者定位與最近站牌標示
- 通勤卡片：站牌列圖釘釘選（路線＋方向＋站牌），首頁顯示即時 ETA，點卡片直達該方向
- 最近查詢（5 條）、收藏路線，本機持久化（UserDefaults）
- 營運通告（Alert 依 Scope 比對，有符合才顯示）、末班車警告
  （Schedule 推導末班發車時間；無班表時只做保守提醒，不顯示推測時間）
- 外觀模式四選一：跟隨系統／淺色／深色／**OLED 純黑**（背景純黑 #000000、
  卡片極深藍灰 #0A0F1A＋藍灰邊框保留層次、地圖平面樣式加低濃度壓暗遮罩），
  選擇會記住；設定頁有四種模式預覽卡，入口在首頁右上角圓形齒輪鈕
- v2 介面：品牌藍漸層徽章／卡片設計（與網站版 #2563eb 同一語言）、搜尋輸入即查
  （400ms debounce）、通勤卡片藍色漸層＋ETA 色階膠囊、站牌時間軸；
  點站牌列地圖平滑放大置中（約 500m）並高亮標記、點地圖標記反向捲動站牌列、
  地圖放大後顯示每站站名標籤（span < 0.02）、「顯示全路線」按鈕
- v3 Liquid Glass：iOS 26 使用真正的玻璃材質（`.glassEffect`，部署目標仍 iOS 17、
  舊系統 fallback 毛玻璃），彩色漸層＋光暈環境背景讓玻璃折射；搜尋膠囊、卡片、
  方向切換、地圖浮動按鈕皆為玻璃。首頁豐富化：時段問候＋日期、附近站牌
  （定位查 Station nearby 500m／擴大 1000m，點站牌開看板看各路線 ETA 由近到遠）、
  營運通告摘要（無通告顯示「目前營運正常」）、熱門路線磚格

## 專案結構

```
project.yml                  XcodeGen 設定（產生 .xcodeproj 用，不要手改 pbxproj）
TaipeiEBus/
  TaipeiEBusApp.swift        App 入口、外觀模式套用
  Models.swift               TDX 資料模型、ETA 狀態文字、Shape WKT 解析
  APIClient.swift            Worker proxy 呼叫（搜尋邏輯與網站一致）
  Theme.swift                外觀模式與色票（含 OLED 純黑）
  Components.swift           共用元件：Liquid Glass 表面、環境背景、路線徽章、ETA 膠囊
  Stores.swift               收藏／最近查詢／通勤卡片持久化、定位
  HomeView.swift             首頁：問候、搜尋、通勤卡片、附近站牌、通告、熱門、收藏
  StationBoardView.swift     站牌看板（各路線 ETA 由近到遠）
  RouteView.swift            路線頁 + ViewModel、車輛資訊
  MapView.swift              MapKit 地圖
  SettingsView.swift         外觀模式設定
  Assets.xcassets/           App Icon（1024×1024）
.github/workflows/build-ipa.yml   GitHub Actions 編譯未簽名 IPA
```

`TaipeiEBus/Info.plist` 由 XcodeGen 依 `project.yml` 的 `info.properties` 產生
（含定位權限繁體中文說明），repo 裡不需要手寫這份檔案。

## 編譯未簽名 IPA（GitHub Actions）

本機不需要 Mac：

1. 把這個資料夾推上 GitHub（新建 repo，或放進現有 repo 的子資料夾；
   若放子資料夾，workflow 路徑要移到 repo 根目錄的 `.github/workflows/`，
   並在步驟加上對應的 `working-directory`）。
2. 到 repo 的 **Actions** 分頁，選 **Build unsigned IPA**，點 **Run workflow**
   （push 到 `main` 也會自動觸發）。
3. 跑完後在該次 run 的 **Artifacts** 下載 `TaipeiEBus-unsigned-ipa`，
   解壓得到 `TaipeiEBus-unsigned.ipa`。

workflow 內容：macos-15 runner（排隊快）→ 選 Xcode 26.3（Liquid Glass 需 iOS 26 SDK
編譯，`sudo xcode-select -s /Applications/Xcode_26.3.app`）→ 安裝 XcodeGen →
`xcodegen generate` → `xcodebuild archive CODE_SIGNING_ALLOWED=NO` →
打包 `Payload/` 成 `.ipa` → 上傳 artifact。

## 用自己的證書簽名安裝

未簽名 IPA 不能直接安裝，請用你自己的證書簽名（證書不要放進 repo）：

1. 用你慣用的簽名工具（例如 AltStore／SideStore／自簽工具）載入
   `TaipeiEBus-unsigned.ipa` 與你的證書／描述檔。
2. Bundle ID 預設 `com.cpmrm.TaipeiEBus`；若你的描述檔綁的是其他 ID，
   簽名時在工具裡改，或先改 `project.yml` 的 `PRODUCT_BUNDLE_IDENTIFIER` 再重新編譯。
3. 簽名完成後安裝到 iPhone，第一次開啟會詢問定位權限（用於最近站牌）。

## Worker Origin 待調整事項

檢查過 Worker 程式（`bus-api-tw/src/index.js`）：它**只回 CORS header、
不會擋下無 Origin 的請求**。原生 App 不受瀏覽器 CORS 限制，
所以目前 Worker **不需要任何修改**，App 可直接呼叫。
App 端已預留自訂 header `X-TaipeiEBus-Client: ios/1.2`；
日後若想在 Worker 端識別或限制 App 流量，可檢查這個 header
（注意它可被偽造，只適合做流量識別、不適合當驗證）。

## 已知限制

- 本專案在 Linux 環境撰寫，**未實際用 Xcode 編譯驗證**；第一次跑 GitHub Actions
  若有編譯錯誤，把 log 貼回來修正即可（SwiftUI／MapKit 在 Linux 無法完整編譯）。
- Alert 的 Scope 結構各縣市可能略有差異，程式用寬容解析比對路線名／RouteID；
  若通告沒顯示，先確認該路線當下是否真的有符合的通告。
- Vehicle 端點的低地板欄位（`IsLowFloor`）若 TDX 未提供，車輛資訊就不顯示該列。
- 同方向有多個支線變體時，站序取站數最多的一筆；搜尋結果起訖站取 Direction 0 首末站。
- 未納入：站牌名稱搜尋、桌面 Widget、鎖定畫面即時動態、到站／下車通知。
- 附近站牌看板以站位 StopID 逐一查 ETA 合併；若 TDX 站位資料缺 Stops 或 ETA
  查不到，看板退回經過路線清單（點了進路線頁），不顯示假資料。
