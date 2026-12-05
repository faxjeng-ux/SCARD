# S-CARD v2.2（崇瑋企業名片通 / SWICO Smart Card Vault）

專為 **崇瑋工業（SWICO）** 50 人跨廠區團隊打造之 **100% 離線優先（Android / iOS 雙平台相容）** 企業名片通。

## v2.2 新增與強化項目

- **三廠區標準化**：`1. TWSW 台灣廠區`、`2. VNSW 越南崇瑋`、`3. VPSW 永福崇瑋`。
- **四語雙引擎交叉辨識（繁中／簡中／英文／越文）**：同步執行 `TextRecognitionScript.chinese` 與 `TextRecognitionScript.latin`（精準辨識越文 `ă, â, đ, ê, ô, ơ, ư` 聲調），並擴充越文與簡繁中英公司／職稱／地址字典。
- **正反雙面名片合併**：詳情頁支援「正面 / 反面」切換與補拍背面自動合併 OCR 欄位。
- **全文搜尋（含越文去聲調模糊比對）**：搜尋所有欄位、地址、備註及整張名片原始 OCR 全文。
- **個人名片 QR 分享與掃碼匯入**：一鍵產生個人 SWICO `vCard` QR Code，並支援掃碼匯入他人名片。
- **版本顯示與 Google Drive 自動更新**：
  1. 在你的 Google Drive 共享資料夾（`https://drive.google.com/drive/folders/1fX8v72W0vZuk-YSOu0hHqOA4ukIv34tT?usp=sharing`）上傳新版 `app-release.apk`（權限設為「知道連結的任何人皆可檢視」）。
  2. 在同一資料夾放置一個 `version.json` 檔案，內容格式如下：
     ```json
     {
       "version": "2.2.1",
       "build": 5,
       "apk_url": "https://drive.google.com/uc?export=download&id=你的APK檔案ID",
       "ios_url": "https://testflight.apple.com/join/你的連結",
       "notes": "修正辨識與提升效能"
     }
     ```
  3. 取得 `version.json` 的下載連結 `https://drive.google.com/uc?export=download&id=你的JSON檔案ID`，填入 App 設定頁的「更新來源 URL」即可自動檢查並下載安裝更新。
