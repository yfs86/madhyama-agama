# 中道・《中阿含經》漢巴對讀

《中阿含經》（Madhyama-āgama，大正藏 `T01n0026`，東晉 瞿曇僧伽提婆譯）純靜態白話對照與南北傳交叉對讀網站。

## 專案特色
- **全帙 60 卷・五誦 18 品・222 經完整收錄**：解析自 CBETA 官方 TEI P5 XML，含完整缺字還原。
- **雙重目錄瀏覽**：支援依「六十卷」與「十八品」兩種架構查閱。
- **南北傳交叉對照**：整合 SuttaCentral 平行經資料庫（197 經巴利對應、111 經漢傳平行經），並直連「莊春江工作站」《中阿含》《中部》《長部》白話譯本與 CBETA Online。
- **精選 12 經白話對照**：涵蓋卷一全卷（第 1–5 經）與七大代表名經（〈漏盡經〉、〈教化病經〉、〈象跡喻經〉、〈念處經〉、〈念經〉、〈羅摩經〉、〈箭喻經〉）。
- **全站繁體中文全文與編號搜尋**：支援直接輸入經號（`98`、`MA098`）、巴利編號（`MN10`、`MN 63`）或經文關鍵字即時檢索。
- **經文詞彙原地釋義**：61 條《中阿含經》核心名相（特別標註古譯如「五盛陰＝五取蘊」「覺＝受」「更樂＝觸」），點擊經文虛線底線即可彈出解說。

## 本機預覽
直接雙擊 **`啟動中阿含經網站.bat`**，或於 PowerShell 執行：

```powershell
powershell -ExecutionPolicy Bypass -File .\server.ps1 -Port 8769 -OpenBrowser
```

## 擴充更多白話對照
可使用內建批次腳本串接 Gemini 或 OpenAI API 自動續翻其餘經文並重建靜態網站：

```powershell
$env:GEMINI_API_KEY = "你的_API_Key"
.\scripts\translate-batch.ps1 -Start 6 -End 20 -Provider gemini -Rebuild
```

## 重新建置與部署
- **重新解析原典**：`.\scripts\fetch-and-parse.ps1`
- **重建全部靜態網頁**：`.\scripts\build.ps1`
- **部署上線**：整份資料夾為純靜態 HTML/CSS/JS（含 `.nojekyll` 與全站相對路徑），可直接上傳至 **Cloudflare Pages**、**GitHub Pages** 或任何靜態主機。

## 授權聲明
- 經文原文取自 [CBETA 中華電子佛典協會](https://www.cbeta.org/)（`T01n0026`），依 `CC BY-NC-SA 3.0 TW` 授權。
- 平行對照資料取自 [SuttaCentral](https://suttacentral.net/)（`CC0`）。
