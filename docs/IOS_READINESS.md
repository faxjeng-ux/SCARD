# S-CARD 2.9.1：iOS 現況與優化建議

本評估根據本倉庫程式與套件文件，並非 iPhone／iPad 真機測試結果。本次 Android 簽章發布不包含 iOS 安裝檔。

## 目前的主要問題

| 項目 | 程式證據 | 影響 |
|---|---|---|
| 尚無 iOS 發布工程 | 倉庫無 `ios/`、Podfile、Info.plist、Xcode 專案或 iOS CI；現有 workflow 僅產生 Android | Flutter 程式包含跨平台套件，不等於已有可用的 iOS App。APK 無法安裝於 iPhone。 |
| iOS 更新入口未設定 | `apk_config/version.json` 的 `ios_url` 為空；`update_service.dart` 會退回 Drive 資料夾 | iPhone 使用者可能被帶到 Android APK 下載位置，無法完成更新。應依平台分開提供 TestFlight／正式商店入口及版本資料。 |
| 中文 OCR 原生設定尚未建立 | `ocr_service.dart` 同時建立 Chinese 與 Latin recognizer；目前只有 Android workflow 加入中文模型 | iOS 必須依鎖定後的套件版本配置中文原生依賴，不能只移植 Dart 程式就宣稱四語可用。 |
| iPad 分享參數缺漏 | 名片、備份與 QR 分享使用 `Share.shareXFiles`／`Share.share`，未設定 `sharePositionOrigin` | 套件文件指出 iPad 需要彈出位置；缺少可能無法分享、無回應或崩潰，需修正並真機驗證。 |
| 系統權限尚無配置依據 | 無 Info.plist；程式使用相機、相簿、local_auth 與內網 Ollama | 需補適用的相機、相簿、Face ID、區域網路用途說明，處理拒絕與重新授權，不可將所有拒絕視為一般錯誤。 |
| 內網 HTTP 路徑需調整 | 設定頁以 `http://192.168...` 作為 Ollama 範例 | iOS 網路隱私與傳輸政策需要獨立驗證。優先提供受控 HTTPS 服務，不以全面放寬安全政策處理。 |
| 防窺行為不同 | Android workflow 使用 FLAG_SECURE；iOS 無對應原生實作 | 不能承諾 iOS 與 Android 相同的截圖限制。建議切換背景時遮罩、螢幕擷取狀態處理與浮水印，明示保護範圍。 |
| 本機自動備份不等於雲端備份 | `backup_service.dart` 在 App documents/backups 保存資料 | 解除安裝前仍應匯出至「檔案」／iCloud Drive 或受控儲存位置，並驗證還原；不能只依賴 App 內備份。 |

## 建議順序

### 第一階段：先讓 iPhone 穩定安裝與使用

1. 建立 iOS 原生工程與 macOS/Xcode 建置工作，配置公司的 Apple Developer Team、Bundle ID 與簽章。
2. 鎖定可重現的 Flutter／套件版本，依實際解析版本設定最低 iOS 版本。`google_mlkit_text_recognition 0.14.0` 文件要求 iOS 15.5 以上；最終門檻仍需取所有相依套件、Flutter 與發布渠道要求的最高值。
3. 配置中文 OCR 模型及必要權限；以繁中、簡中、英文、越文各一組含正反面的名片做實機辨識與欄位校對。
4. 補齊 iPad 分享錨點、取消分享處理與檔案匯入錯誤提示。
5. 以 TestFlight 提供小組測試，將有效的邀請入口填入 iOS 更新設定。不要為一般同仁開發者帳號權限，只為取得內部測試資格。

### 第二階段：改善每天使用的操作

- 首頁保留「掃描名片、搜尋、我的 QR」三個清楚入口；常用動作不依賴搖晃或翻面手勢。
- 掃描流程增加模糊／反光提示、裁切預覽、重拍與逐欄修正；辨識進行中可取消。
- 使用系統分享面板，提供「分享聯絡人、分享 QR 圖、複製文字」獨立動作；對圖片加文字的分享結果逐個目標 App 實測。
- 支援動態字級、VoiceOver、明暗模式、Safe Area、返回手勢與 iPad 分割畫面；不要只放大手機版。
- 「檔案」匯入／匯出提供格式辨識、備份日期、筆數與圖片數摘要，還原前先確認範圍。
- Face ID 啟用採明確選擇，驗證取消可理解，回到前景的遮罩與解鎖流程一致。
- 同步頁顯示待同步／成功／失敗／衝突，提供重試，不以「已按同步」表示資料已備份成功。

### 第三階段：50 人正式維運

TestFlight 適合試用；每份測試 build 最長可用 90 天，不能當作無須維護的永久發行方式。正式內部使用可評估 Apple 的 Custom Apps 組織分發及公司的裝置管理配置；視公司帳號、地區及裝置管理狀態決定方案。

Android 與 iOS 應使用各自的更新入口、測試紀錄與發布狀態；沒有可用 iOS 版本時，畫面應顯示「iOS 版本尚未提供」，不要開啟 APK 資料夾。

## 開始 iOS 實作需要的條件

- 公司 Apple Developer／App Store Connect 的適當權限與已確認的 Bundle ID。
- 可用的 Mac/Xcode 或 macOS CI。
- 至少一台 iPhone；若支援 iPad，需另有 iPad 測試。
- 先確認 iOS 的主要畫面與權限流程，再實作介面變更。

## 官方與套件依據

- [Flutter iOS 發布要求](https://docs.flutter.dev/deployment/ios)
- [ML Kit 套件 0.14.0 的 iOS 要求](https://pub.dev/packages/google_mlkit_text_recognition/versions/0.14.0)
- [share_plus 10.0.2：iPad 分享需求](https://pub.dev/packages/share_plus/versions/10.0.2)
- [Apple TestFlight](https://developer.apple.com/testflight/)
- [TestFlight 測試版期限與安裝說明](https://testflight.apple.com/)
- [Apple 組織 Custom Apps 分發](https://support.apple.com/en-bh/guide/business/axm58ba3112a/web)
