# S-CARD 變更紀錄 (Changelog)

本文件記錄 S-CARD（SWICO 企業名片系統）各版本之功能新增、問題修復與架構調整。
> 規範：每次程式修改發布新版本時，皆須同步更新本文件、`pubspec.yaml` 與 `version.json`。

---

## [2.9.1+17] - 2026-12-17
### Added (新增)
- 新增 `lib/services/scard_cloud_sync.dart` 雲端雙向同步模組（對接 Netlify Functions 與 `faxjeng-ux/scard-cloud-sync`）
- 支援 `SCARD_BACKUP_V4`（PBKDF2-SHA256、AES-256-GCM、gzip 壓縮、FNV-1a 校驗碼）加密上傳與自動拉取還原
- 新增 `CHANGELOG.md` 版本變更紀錄規範與發布對齊範本

### Changed (調整)
- 升版 `pubspec.yaml` 至 `2.9.1+17` 並更新專案描述文字
- 修正 `apk_config/version.json` 之 `build` 編號（`11` → `17`）與 Google Drive 檔案 ID 下載連結格式

### Pending (待貼上對應原始碼後整合)
- App 設定頁（`lib/screens/settings_screen.dart`）整合「立即推送到雲端」與「從雲端拉取」按鈕
- `lib/services/backup_service.dart` 整合 App 設定檔（`settings`）與個人名片（「我的名片」）打包／還原（不使用 `shared_preferences`，改對齊 `sqflite` / `SecurityService`）
- 檢視與確認 4 項 SWICO 延伸實用功能：
  1. 橫向全螢幕「正／背面快速切換 ＋ 一鍵撥號列」（`card_fullscreen_viewer.dart`）
  2. 「我的名片」顯示時自動提高螢幕亮度（`my_qr_screen.dart`）
  3. 同公司聯絡人關聯顯示（`card_detail_screen.dart`、`database_service.dart`）
  4. 單張名片轉傳時預設「過濾私人備註」（`vcard_service.dart`）

---

## [2.9.0+16] - 2026-12-17
### Added (新增)
- 新增 3 套可切換 UI 模板
- 支援名片王 `.csv` / `.vcf` 匯入功能

### Fixed (修復)
- 修復繁簡查詢（銀寶↔银宝）與簡體姓名誤判問題

---

## [2.8.5+15] - 歷史基準版
- `pubspec.yaml` 版本為 `2.8.5+15`（套件依賴與 `2.9.x` 一致）

## [2.8.2] - 2026-12-11
- 對應安裝檔：`S-CARD_v2.8.2.apk`

## [2.8.1] - 2026-12-06
- 對應安裝檔：`S-CARD_v2.8.1.apk`

## [2.4.0] - 2026-12-05
- 對應安裝檔：`S-CARD_v2.4.0..apk`
