# Design System — Premium Dark Tech with Warmth

沿用 `app_colors.dart` 既有的定位（見檔案內註解），這份文件把上一版「終端機 / HUD」的視覺語言，完全用**現有的** `AppColors` 色票重新上色，不再引入額外的琥珀／鏽色。

核心精神：**一台乾淨、高級的深色終端機，科技藍是它的訊號，暖珊瑚色是它偶爾露出的溫度。**

---

## 1. 設計理念

- 結構語彙不變：細網格背景、HUD 觀景窗、終端機指令標籤、雙色分隔線、呼吸狀態燈。
- 色彩語彙改變：不再是「鏽鐵 + 琥珀」的廢土感，而是 `app_colors.dart` 原本定義的「科技藍（理性、介面）＋ 暖珊瑚（人情味、溫度）」雙主色。
- **只使用 `AppColors` 裡已經存在的色票**，不新增任何色碼；需要更淺/更暗的版本一律用 `.withOpacity()` 調整，不另外定義新常數。

---

## 2. 色彩對應表

| 用途                        | 使用的 `AppColors` 欄位        | 說明                                                       |
| --------------------------- | ------------------------------ | ---------------------------------------------------------- |
| 頁面底色                    | `backgroundDark`               | 帶暖色調的深色背景                                         |
| HUD 面板 / 卡片底           | `cardBackground`               | 觀景窗、按鈕底板                                           |
| 背景網格線                  | `bodyText`（opacity 0.12）     | 用「科技灰藍調」的內文色當網格線，剛好呼應其原本的色彩定位 |
| 主要訊號色（科技）          | `primaryBlue`                  | 選單圖示、標題、HUD 邊框、terminal 按鈕邊框與標籤、狀態燈  |
| 次要訊號色（溫馨）          | `accentPink` / `heartbeatPink` | CTA 漸層終點、雙色分隔線的第二色                           |
| 標題文字                    | `titleText`                    |                                                            |
| 內文文字                    | `bodyText`                     |                                                            |
| CTA 發光陰影                | `glowShadow`                   | 已經是調好的科技藍微光，直接套用即可                       |
| CTA 按鈕文字/圖示（高對比） | `backgroundDark`               | 疊在明亮漸層上時用底色反白                                 |

**規則：**

1. 科技藍是「介面在說話」的顏色（邊框、標籤、圖示、狀態燈）；暖珊瑚只在需要「溫度」的地方出現一次（CTA 漸層、分隔線），不要兩色平均使用，否則會失去主副之分。
2. 需要「淡一點」的版本，一律用 `AppColors.xxx.withOpacity(n)`，不要自己發明新色碼。

---

## 3. 文字排版

- **標題**：`titleText`，`FontWeight.bold` / `w900`，32px 上下。
- **內文**：`bodyText`，一般字重，14–16px，行高 1.5。
- **終端機字**（標籤、狀態文字）：`fontFamily: 'monospace'`，11px，`letterSpacing 1.2–1.5`，顏色 `primaryBlue`（可疊 opacity 做出強弱層次）。

---

## 4. 間距與圓角

- 圓角統一 `4.0`，維持終端機的機械感，不用大圓角。
- Screen padding：水平 24 / 垂直 20。
- 主要區塊間距 16–20，段落內 8–12。

---

## 5. 元件模式

### 5.1 HUD Frame

包住 `PromoCarouselWidget` 的四角描邊觀景窗。邊框與四角 L 形皆用 `primaryBlue`（40% opacity 描邊、實色四角），底板 `cardBackground` 40% opacity。

### 5.2 主要 CTA 按鈕

- 漸層：`primaryBlue → accentPink`（水平），代表「科技到溫馨」的過渡
- 陰影：直接使用 `glowShadow`
- 文字 / 圖示：`backgroundDark`（在亮色漸層上做高對比反白）
- 右側附一顆呼吸狀態燈，顏色同樣用 `backgroundDark`，維持同色系不搶戲

### 5.3 Terminal Action Button（次要按鈕）

- 外框：`primaryBlue` 55% opacity
- 左側指令標籤（如 `WKS` / `LNK`）：邊框 `primaryBlue` 50% opacity，文字 `primaryBlue`
- 標籤／圖示／右側箭頭皆用 `primaryBlue`（箭頭再疊低 opacity 做層次）

### 5.4 Pulsing Dot（呼吸狀態燈）

- 顏色：`primaryBlue`（代表訊號／在線狀態）
- 動畫：opacity 0.3 ↔ 1.0，2 秒週期，`Curves.easeInOut`，無限重複
- 全站唯一持續動畫，其餘保持安靜

### 5.5 Signal Stripe（雙色分隔線）

- 原本的「警示膠帶」重新命名為「訊號分隔線」：斜紋交替使用 `primaryBlue` 與 `accentPink`
- 是整套系統裡**唯一被允許的大膽裝飾元素**，用來標記「科技＋溫馨」雙主色的品牌識別，其他地方保持安靜

---

## 6. Icon 風格

Material Rounded 系列（`_rounded`），顏色跟隨所在元件（多半是 `primaryBlue`），不混用多色圖示。

- 搜尋 / 掃描 → `Icons.radar`
- 工作坊 / 建造 → `Icons.construction_rounded`
- 衛星 / 遠端連線 → `Icons.satellite_alt_rounded`
- 選單 → `Icons.menu_rounded`

---

## 7. 檢查清單

- [ ] 有沒有引入 `AppColors` 以外的新色碼？（不應該有）
- [ ] 科技藍是不是介面裡出現頻率最高的顏色？
- [ ] 暖珊瑚色是不是只出現在該出現的一兩處（CTA 漸層、分隔線），沒有被拿去做別的強調色？
- [ ] 圓角是否統一在 4.0？
- [ ] 動畫是否只保留呼吸燈這一處？
