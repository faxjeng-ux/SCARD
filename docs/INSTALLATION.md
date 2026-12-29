# S-CARD v2.9.1（build 17）Android 安裝說明

此 APK 僅適用於 Android，無法安裝於 iPhone 或 iPad。

- [APK 下載頁](https://drive.google.com/file/d/1j7FKjho9sxzFdsFOZKpQC88tHBjnJ3hr/view?usp=drivesdk)
- [成功建置與簽章驗證](https://github.com/faxjeng-ux/SCARD/actions/runs/51217798088)
- APK SHA-256：`65214eed43e9135c8db51e353f607a628692d5b9d045c7ddbe38e54db1d86424`

1. 先在舊 App 匯出 `.scard` 備份，透過分享另存到「下載」、電腦或公司受控儲存空間。App 內的自動備份不等於解除安裝後仍可保留。
2. 從本次提供的 Google Drive APK 連結下載。若顯示大型檔案無法掃描的提示，先核對檔名與來源；不要將這種提示當成 App 功能驗證。
3. 開啟下載的 `S-CARD_v2.9.1_build17.apk`，依 Android 提示允許該下載來源安裝 App，完成後可關閉此來源的安裝權限。
4. 若可直接更新，保留資料完成安裝即可。
5. 若提示套件衝突，先確認備份已另存且可還原；最好先用測試裝置驗證新 App 與備份。確認後才移除舊 App、安裝新版並還原備份。沒有備份時不要先移除。
6. 在設定頁確認版本 `v2.9.1 (17)`，核對名片筆數、正反面圖片、個人名片與設定，並實測搜尋、掃描及分享。

## 更新注意

- 本次仍是 build 17。原本已安裝 build 17 的 App 不會因為下載網址改變就提示更新，需要使用本次連結手動安裝。
- 固定簽章只能讓之後沿用相同簽章的版本具備覆蓋更新條件，無法直接消除舊版不同簽章造成的衝突。
- Google Drive 可能回傳大檔確認頁，App 內直接下載因此可能失敗；可使用「瀏覽器下載」備用入口。真正的長期自動更新服務宜提供穩定的 APK 直接下載端點。
- 已完成的 CI 編譯及簽章驗證不代表已完成真機安裝或所有功能測試。

## iPhone／iPad

目前尚未發布 iOS 安裝版本。需完成 iOS 原生工程、Apple 簽章與 TestFlight／正式分發流程；不能使用 APK 或將 APK 改名為 IPA。

詳細評估見專案 `docs/IOS_READINESS.md`。
