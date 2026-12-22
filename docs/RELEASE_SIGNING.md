# S-CARD 固定正式簽章交接

## 本次修正

版本維持 `2.9.1+17`，不變更 App UI、資料格式或 application ID。

目前倉庫沒有 `android/` 原生專案。既有 Actions 會先用 Flutter 建立專案，再套用 Android 設定，因此簽章修正也在此流程中執行，沒有建立不完整的 Android 專案目錄。

- `scripts/android_signing.py prepare` 支援 Kotlin DSL 與 Groovy。
- 四項 GitHub Secrets 都必須存在，沒有 debug 簽章備援或密碼自動回退。
- 密碼僅由環境變數提供給 Gradle，不插入 Gradle 原始碼、不產生含密碼的 `key.properties`。
- 只在 Android app 目錄建立臨時金鑰；已有同名檔案時停止，不覆寫。
- 保留原本 Gradle `plugins` 區塊順序；遇到非預期範本時停止，避免默默產出錯誤簽章。
- 建置後執行 Android SDK `apksigner verify`，再比對 APK 的憑證 SHA-256 與所設定 keystore 的憑證。
- 驗證成功才上傳 APK 與 `signing-verification.txt` 到 Actions artifact。
- Actions 收尾步驟即使失敗也會嘗試移除臨時簽章檔。
- `.gitignore` 排除 keystore 與 `key.properties`，工作流程權限限制為 `contents: read`。

這只保證產出 APK 的簽署者與此次設定的金鑰相同，不代表它一定與手機目前安裝的 APK 相同。請長期妥善保存並沿用同一組正式金鑰；若 Secrets 被替換，新舊版本仍可能不相容。

## 已完成的本機檢查

1. `python -m unittest discover -s scripts -p 'test_*.py' -v`：7 項測試通過。
2. Workflow YAML 結構與步驟順序檢查通過。
3. 所有 Workflow Bash `run` 區塊以 `bash -n` 檢查通過。
4. `git diff --check` 通過。
5. `git check-ignore` 確認正式金鑰與密碼設定檔被排除；目前追蹤檔案中未發現 `.jks`、`.keystore` 或 `key.properties`。

簽署者測試使用測試替身，並未使用真實金鑰或實際 APK。本機沒有可用的 Flutter 指令，因此尚未進行真正的 Gradle 編譯、APK 簽章驗證或手機安裝。

## 下一步：雲端建置與發布

1. 確認本次變更後，僅提交 workflow、`.gitignore`、`scripts/` 與本文件；使用者交接文件不自動納入提交。
2. 推送後確認 GitHub Actions 成功，下載 `s-card-swico-apk` artifact。該壓縮檔應包含 `app-release.apk` 與 `signing-verification.txt`。
3. 真機確認版本、備份還原及基本功能。不要因 Actions 成功就直接假定資料可完整還原。
4. 經發布確認後，將驗證過的 APK 放入指定 Google Drive 資料夾。
5. 取得實際可下載的檔案 ID，再修改 `apk_config/version.json` 的 `apk_url`。目前該欄仍是佔位文字，尚不可作為更新來源。
6. 同步更新 App 實際設定的版本清單來源；倉庫內修改 JSON 不代表 Drive 上的 JSON 也已更新。

版本目前保持 build 17。若手機已安裝 build 17，且更新器僅以「新版 build 大於目前 build」判斷，重建同版 APK 不會出現自動更新提示。首次簽章遷移需依安裝測試決定處理方式；後續正式版本應遞增 build，不可只換下載連結。

## 首次安裝衝突處理

先確認已安裝版與新 APK 的 application ID、版本及簽署憑證，不把所有安裝失敗都歸因於簽章。

如果確定簽章不同且無法使用原簽章發布更新：

1. 在舊 App 匯出備份，另存至 App 移除後仍可存取的位置。
2. 先使用測試裝置確認新 APK 可安裝，並確認備份可還原名片、圖片、個人名片及必要設定。
3. 再於使用者手機移除舊 App、安裝新版、還原資料。

在備份與還原未驗證前，不要先解除安裝。新流程無法使不同簽章的舊 APK 自動變成可覆蓋更新。

## 官方依據

- [Flutter Android release signing](https://docs.flutter.dev/deployment/android)
- [Android apksigner verification](https://developer.android.com/tools/apksigner)
