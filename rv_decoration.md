# Near 房車家具製作與接入規範

本文件適用於房車內的所有家具，包括「功能槽」、「裝飾」以及未來新增的其他房車元件。目標是讓 Codex 只要取得本文件與家具需求，就能完成圖片製作、素材處理、格線設定、程式接入與驗證，不必再次猜測既有規則。

## 1. 不可違反的核心原則

1. **先讀現有程式與相近家具，再製作新家具。** 不得另建一套房車家具系統。
2. **圖片外觀、實際佔格與畫面顯示比例是三件不同的事。** 不得用拉伸圖片來修正佔格，也不得靠修改佔格來掩蓋圖片留白。
3. **裝飾的資料來源只有 inventory dictionary。** 名稱、英文名稱與圖片路徑不得散落或寫死在其他 UI、交易或房車程式碼中。
4. **家具尺寸與放置規則由 Flutter 前端管理。** Functions 不得建立 `componentSpecs` 或逐件家具的寬、高、表面、分類清單。前端確認可放置後，後端只驗證基本格式、處理交易並儲存。
5. **只修改新家具需要的範圍。** 不得順便改房車 layout、按鈕位置、Firebase 路徑、既有家具比例或其他 UI。
6. **素材必須先人工檢查，再接入程式。** 圖片看起來不自然、結構錯誤、比例失真、飽和度突兀、底部漂浮或透明邊界過大時，先重做素材，不以程式補救錯誤圖片。

## 2. 名稱與 ID 規則

每件家具使用穩定的 `snake_case` ID，例如：

```text
lighthouse_model
jack_o_lantern
ntu_fu_bell
```

裝飾的 inventory ID 必須是：

```text
[decoration]<家具 ID>
```

例如：

```text
[decoration]lighthouse_model
```

`RVComponentInfo.id`、後端收到的 `kind`，以及 `[decoration]` 後方的字串必須完全相同。不要用顯示名稱當 ID，也不要在發布後重新命名既有 ID。

格線尺寸一律明確寫成：

```text
橫向 gridWidth 格 × 直向 gridDepth 格
```

不要只寫「2×4」而不說方向。例如「橫向 4 格、直向 2 格」在程式中就是 `gridWidth: 4, gridDepth: 2`。

## 3. 家具分類與庫存行為

### 功能槽

- `RVComponentCategory.functionalSlot`
- 所有玩家都能從房車倉庫放置，不需要背包物品。
- 若有互動，使用既有 `RVComponentInteraction` 與房車底部卡片流程。
- 有單件數量限制時設定 `maxPlacementCount`。

### 裝飾

- `RVComponentCategory.decoration`
- 必須先存在於 `InventoryDictionary`，ID 格式為 `[decoration]<家具 ID>`。
- 倉庫只顯示玩家背包中數量大於 0 的裝飾。
- 放進房車時從背包扣除，放回倉庫時歸還背包。
- 倉庫卡片右上角顯示剩餘數量。

### 其他分類

若未來使用 `RVComponentCategory.circuit` 或其他內部分類，必須先確認它是否應出現在 `RVComponentCatalog.editorItems`。不要把內部元件自動暴露到房車倉庫。

## 4. 圖片生成規範

### 4.1 先準備參考素材

1. 使用者有提供實景照片、舊素材或專案內參考圖時，**必須把參考圖一同輸入圖片生成工具**。
2. 先查看專案中用途相近的家具：
   - 地面裝飾參考既有燈塔、南瓜燈、傅鐘。
   - 牆面家具參考留言板、榕園畫作。
   - 功能槽參考唱片機、日記展示櫃、花盆。
3. 若使用者要求真實地標，先列出不可改變的結構特徵，再生成。例如支架數量、拱形、環的位置、鐘體、底座比例都屬於硬性條件。
4. 生成後逐項比對參考圖。結構不符就重做，不可只因畫風接近就接受。

### 4.2 Near 視覺風格

家具需融入 Near 的「末日廢土、溫柔孤獨、微光科技」世界觀：

- 圖片生成風格：吉卜力工作室繪畫風格(日系、療癒)
- 柔和手繪動畫感與自然筆觸。
- 低至中等飽和度，避免高飽和橘、紅、綠突然跳出畫面。
- 柔和光線、舊木、斑駁金屬、石材可依物件使用。
- 有可愛感，但不可變成廉價 Q 版商城素材。
- 視角、明暗、材質細節應與既有房車家具一致。
- 不直接複製特定作品；以 Near 現有家具的柔和手繪風格作為實際基準。

除非需求明確指定，圖片不得包含：

- 真實文字或任何語言文字。
- 校徽、Logo、品牌標誌。
- 植物、台階、人物或其他未要求的場景物件。
- 大範圍外射光芒、純白背景或高飽和霓虹。

需要表現未知文字時，使用波浪線、點、星星、月亮或無語意符號。例如留言板應是黑板上直接寫有未知符號與波浪句子，不要貼滿紙張。

### 4.3 地面家具構圖

- 輸出透明背景 PNG，只保留家具本體。
- 家具正面或近正面視角應與房車場景一致。
- 底座、腳或接地面必須完整，物件重心穩定。
- 圖片最下方應接近物件真正接地處，底部不得留下大段透明 padding，否則家具會漂浮。
- 左右留白應盡量對稱且極小，避免實際顯示寬度比格線窄。
- 高瘦家具也必須保留正確長寬比；不可為了填滿畫布把物件壓扁或拉長。
- 有環、欄杆或支架的家具，要檢查前後遮擋與閉合關係，不能出現環穿出支架等繪圖瑕疵。

### 4.4 牆面家具構圖

- 家具外圍使用透明背景；畫框、黑板框等本體必須完整。
- 畫框內的天空、草地、室內畫面等是畫作內容，**不可去背**。
- 圖片本身的寬高比應與格線範圍一致或非常接近。
- 畫框邊緣裁切乾淨，四周透明 padding 一致且盡量小。
- 若需求指定深色木框、無金屬護角等細節，必須保留，不得套用其他牆面家具的裝飾。

例如一幅 5:4 橫向畫作，應優先使用 `gridWidth: 5, gridDepth: 4`，而不是把方形圖片硬拉成 5:4。

### 4.5 解析度與裁切

工作原圖放在：

```text
assets/img/collections/decorations/raw/<家具 ID>.png
```

遊戲用裝飾放在：

```text
assets/img/collections/decorations/<家具 ID>.png
```

一般裝飾的遊戲圖以最長邊 256 px 為基準。高瘦、細節密集且在場景中會放大的家具可使用最長邊 512 px，例如傅鐘。無論輸出 256 或 512：

- 必須等比例縮放整張圖。
- 不得只改寬或只改高。
- 最長邊限制不是固定輸出正方形；應保留適合家具的原始長寬比。
- 使用 alpha 非透明範圍裁掉多餘透明邊界。
- 保留 1～2 px 安全邊緣即可，不能裁掉物件、柔和陰影或畫框。
- 特別檢查底部 padding 是否已裁乾淨。

功能槽素材通常放在：

```text
assets/img/rv/rv_<家具 ID>.png
```

若同時保留高解析工作檔，可放在對應 `raw` 目錄，但不要讓 App 載入未壓縮的大圖。

目前 `pubspec.yaml` 已包含 `assets/img/rv/` 與 `assets/img/collections/decorations/` 目錄。只在這些既有目錄新增檔案時，通常不需要修改 `pubspec.yaml`。

## 5. 圖片接入前的素材檢查

接入程式前，至少確認：

1. 檔案是可正常解碼的 PNG；需要去背的素材有 alpha channel。
2. 實際像素長寬符合預期，長寬比沒有被改變。
3. 非透明像素邊界已量測；上下左右沒有不必要的大段 padding。
4. 地面物件底部接近圖檔底部，放置後不會漂浮。
5. 牆面物件的外框比例與預定格線一致。
6. 與既有家具並排檢查飽和度、明暗、線條粗細與視角。
7. 倉庫縮圖仍能辨認，場景放大後沒有明顯模糊或鋸齒。

不要在這一步只看縮圖。必須同時查看原尺寸圖片與透明邊界。

## 6. 房車格線與實際顯示

目前房車格線常數位於 `lib/classes/rv/rv_component.dart`：

```text
橫向：24 格
牆面：9 格高
地板：6 格深
```

家具佔格由 `RVComponentInfo` 決定：

- `surface`: `RVSurface.wall` 或 `RVSurface.floor`
- `gridWidth`: 橫向佔格
- `gridDepth`: 直向佔格／地板深度
- `visualHeight`: 既有視覺或特殊元件所需高度參數，不應拿來取代圖片比例

前端 `RVComponent.canPlace` 負責範圍與碰撞判斷。最下排格線仍是合法範圍；合法條件是：

```text
x >= 0
y >= 0
x + gridWidth <= 24
y + gridDepth <= 該表面的列數
```

### 6.1 圖片畫布與有效內容

`RVComponentInfo` 的圖片欄位用途如下：

- `imageCanvasSize`: 圖片的邏輯畫布尺寸，應對應實際素材所採用的畫布比例。
- `imageContentBounds`: 畫布內真正可見內容的正規化範圍，數值為 0～1。
- `imageDisplayWidthScale`: 場景圖片寬度倍率。
- `imageDisplayHeightScale`: 依圖片比例算出高度後，再套用的高度倍率。

已裁切乾淨的非正方形 PNG 通常使用：

```dart
imageCanvasSize: const Size(<實際寬>, <實際高>),
imageContentBounds: const Rect.fromLTWH(0, 0, 1, 1),
imageDisplayWidthScale: 1,
imageDisplayHeightScale: 1,
```

仍使用固定透明畫布的舊素材，才以實際非透明像素計算 `imageContentBounds`，例如：

```dart
imageContentBounds: const Rect.fromLTRB(
  leftPx / canvasWidth,
  topPx / canvasHeight,
  rightPx / canvasWidth,
  bottomPx / canvasHeight,
),
```

不得憑目測隨意填 `imageContentBounds`。

### 6.2 場景顯示規則

房車場景位於 `lib/widgets/rv/rv_room_scene.dart`。一般家具的顯示邏輯是：

```text
佔格寬度 = gridWidth × 單格寬度
圖片顯示寬度 = 佔格寬度 × imageDisplayWidthScale
圖片顯示高度 = 依 imageCanvasSize 與 imageContentBounds 的原比例計算
               × imageDisplayHeightScale
圖片水平置中於佔格，底部對齊佔格底部
```

因此預設必須使用 `imageDisplayWidthScale: 1`，讓家具圖片寬度剛好 fit 網格寬度。

- 地面裝飾：寬度預設等於格線寬度，圖片底部落在地面基準線。
- 牆面家具：圖片應填滿其格線範圍，且圖片比例與 `gridWidth:gridDepth` 相符。
- 只有使用者明確要求「視覺上再高一點」且素材比例本身正確時，才能小幅調整 `imageDisplayHeightScale`。
- 若家具看起來太窄，先檢查透明 padding、`imageCanvasSize` 與 `imageContentBounds`，不要直接把寬度倍率放大到超過佔格。
- 若家具看起來太矮，先確認原圖沒有被壓扁，再決定是否小幅調整高度倍率。
- 不得藉由修改 `gridWidth` 或 `gridDepth` 修正錯誤圖片比例；佔格代表碰撞範圍。

`RVFurnitureArt` 內部會依 metadata 裁切並映射圖片。不要為單一家具改寫整個 renderer，也不要用不正確的 `imageCanvasSize` 讓圖片被二次拉伸。

### 6.3 倉庫縮圖規則

倉庫卡片位於 `lib/screens/rv_page.dart`，圖片使用原始 asset 與 `BoxFit.contain`：

- 倉庫示意圖必須保持圖檔真實比例。
- 不得為了填滿卡片使用 `BoxFit.fill`。
- 不得用場景中的 `imageDisplayHeightScale` 拉伸倉庫縮圖。
- 數量標籤疊在右上角，不得改變原有倉庫卡片 layout。
- 從倉庫拖曳時，只讓實際落在格線上的家具跟隨手指，不額外顯示第二個相同 drag feedback。

## 7. 新增家具需要修改的程式碼

### 7.1 所有家具都要處理

#### A. 新增圖片

- 裝飾：
  - `assets/img/collections/decorations/raw/<id>.png`
  - `assets/img/collections/decorations/<id>.png`
- 功能槽：
  - `assets/img/rv/rv_<id>.png`

#### B. 註冊 kind

在 `lib/classes/rv/rv_component_types.dart` 的 `RVComponentKind` 新增 enum 值。Dart enum 可使用 camelCase，但 `RVComponentInfo.id` 必須維持後端與 inventory 使用的 snake_case。

```dart
enum RVComponentKind {
  // existing values...
  newFurniture,
}
```

#### C. 加入房車 catalog

在 `lib/materials/rv_component_info.dart` 的 `RVComponentCatalog.components` 新增 `RVComponentInfo`。

裝飾範例：

```dart
RVComponentKind.newFurniture: RVComponentInfo(
  id: 'new_furniture',
  kind: RVComponentKind.newFurniture,
  nameZh: InventoryDictionary.get('[decoration]new_furniture').nameZh,
  nameEn: InventoryDictionary.get('[decoration]new_furniture').nameEn,
  category: RVComponentCategory.decoration,
  surface: RVSurface.floor,
  gridWidth: 2,
  gridDepth: 1,
  visualHeight: 2,
  inventoryId: '[decoration]new_furniture',
  imagePath: InventoryDictionary.get(
    '[decoration]new_furniture',
  ).imagePath,
  imageCanvasSize: const Size(<實際寬>, <實際高>),
  imageDisplayWidthScale: 1,
  imageDisplayHeightScale: 1,
  imageContentBounds: const Rect.fromLTWH(0, 0, 1, 1),
),
```

功能槽可直接使用 `assets/img/rv/...`，並依需求設定 `interaction`、`maxPlacementCount`、`ownerActionLabel` 與 `visitorActionLabel`。

### 7.2 裝飾額外要處理

在 `lib/materials/inventory_dictionary.dart` 新增完整定義：

```dart
'[decoration]new_furniture': InventoryItemDef(
  id: '[decoration]new_furniture',
  nameZh: '中文名稱',
  nameEn: 'English Name',
  imagePath: 'assets/img/collections/decorations/new_furniture.png',
  description: '簡短且符合世界觀的說明。',
),
```

之後所有 UI、交易與房車 catalog 都從這份字典取得裝飾資料。不得在活動商店、交易所、郵件領取或房車倉庫重新建立另一份名稱／圖片表。

`lib/services/rv/rv_service.dart` 已透過 `InventoryDictionary.decorations` 自動取得所有 `[decoration]` ID，普通裝飾通常不需要修改 service。

### 7.3 有新互動的功能槽才要處理

只有家具需要新的互動頁面或底部卡片時，才需要：

1. 在 `RVComponentInteraction` 新增互動類型。
2. 在 `lib/widgets/rv/rv_component_interaction.dart` 接上既有房車互動開啟流程。
3. 新增對應 bottom sheet／page，並保留：
   - 點擊卡片外空白處可關閉。
   - 房車 snackbar 顯示在最上層，不被 bottom sheet 擋住。
   - async 完成後檢查 `mounted`。
   - 防止連點與重複提交。
4. 若涉及庫存、貨幣、每日次數或訪客權限，再新增後端交易驗證；不可只信任 client。

純裝飾不應新增 interaction 或 Firebase read。

### 7.4 通常不需要修改的檔案

- `lib/screens/rv_page.dart`：倉庫會從 catalog 與 inventory 自動建立項目。除非新功能需要全新 UI 行為，否則不要逐件家具加判斷。
- `lib/classes/rv/rv_component.dart`：尺寸、分類與圖片資料由 catalog 提供，普通家具不需改 model。
- `lib/services/rv/rv_service.dart`：普通 decoration 會由 inventory dictionary 自動收錄。
- `pubspec.yaml`：既有資產目錄已註冊。
- Firestore Rules：單純新增家具不應需要改 Rules。
- Remote Config：只有活動期間、商店內容或營運設定需要時才修改。

### 7.5 Functions 的邊界

`functions/src/rv_schema.ts` 應持續遵守：

- `RVComponentKind` 是符合格式的字串，不建立後端家具 enum。
- 不建立 `componentSpecs`。
- 不複製 `gridWidth`、`gridDepth`、`surface`、圖片路徑或每件家具上限。
- 後端只驗證基本資料格式、總筆數、唱片／植物等特殊資料，並儲存前端提交的位置。
- 裝飾庫存差額依 `[decoration]${component.kind}` 計算。

因此普通新家具不需要修改或部署 Functions。只有新增新的後端交易行為、特殊狀態或 schema 時才修改 Functions。

## 8. 舊版相容性

新 App 可能在雲端看到較新版才認識的家具。讀取房車時必須：

- 使用 `RVComponent.fromMapIfSupported`。
- 遇到未知 `kind` 時跳過該家具，繼續顯示其他已支援家具。
- 儲存房車時保留 `unsupportedComponents`，避免舊版 App 把未知家具從雲端刪掉。
- 已支援家具的資料若損壞，仍要維持嚴格錯誤檢查。

新增家具時不得破壞以上相容邏輯，也不得把整份房車因單一未知家具判定為「資料格式異常」。

## 9. 測試與人工驗收

### 素材驗收

- [ ] 參考圖已實際輸入生成工具。
- [ ] 結構、零件數量、輪廓與需求一致。
- [ ] 沒有文字、Logo、校徽或多餘場景物件。
- [ ] 飽和度與 Near 現有家具一致。
- [ ] 長寬等比例，沒有壓扁或拉長。
- [ ] 最長邊與清晰度符合 256／512 規格。
- [ ] 透明 padding 已裁乾淨，尤其是底部。
- [ ] 地面家具不漂浮；牆面畫框內背景沒有被錯誤去背。

### 程式驗收

- [ ] inventory ID、component ID、kind 字串一致。
- [ ] decoration 的中英文名稱與圖片路徑只來自 `InventoryDictionary`。
- [ ] `surface`、`gridWidth`、`gridDepth` 符合需求。
- [ ] `imageCanvasSize` 與實際素材比例一致。
- [ ] `imageContentBounds` 來自實際 alpha 邊界。
- [ ] 預設 `imageDisplayWidthScale == 1`，圖片寬度 fit 格線。
- [ ] 牆面家具圖片與格線範圍吻合。
- [ ] 倉庫縮圖使用實際圖片比例，數量標籤位置不變。
- [ ] 放置／收回裝飾會正確扣除／歸還背包。
- [ ] 最左、最右、最上與最下排都能依格線合法放置。
- [ ] 與其他家具碰撞時會阻擋，不碰撞時可儲存。
- [ ] 功能槽 5 個、裝飾 50 個的既有限制未被改變。
- [ ] 舊版遇到未知家具時只跳過該家具。
- [ ] 拖曳時沒有兩個相同家具同時跟隨手指。

### 自動驗證

至少為 `test/widgets/rv_test.dart` 或相應房車測試補上：

- catalog 與 inventory 對應。
- asset 存在、像素尺寸與長寬比。
- surface 與 grid 尺寸。
- 場景顯示寬度及高度比例。
- 倉庫縮圖保留原圖比例。
- 邊界放置、碰撞與數量限制。
- 未知 kind 的相容行為。

完成後執行：

```bash
dart format <本次修改的 Dart 檔案>
dart analyze <本次修改的 Dart 檔案>
flutter test test/widgets/rv_test.dart
```

只有修改 Functions 時才執行 Functions build 與相關 emulator tests。不要啟動或干擾目前 VS Code 使用中的模擬器，也不要在未被要求時部署。

## 10. 給 Codex 的最小家具需求格式

未來提出新家具需求時，可附上本文件並只提供：

```text
請依 rv_decoration.md 新增房車家具。

名稱：
英文名稱：
類別：功能槽／裝飾
表面：牆面／地面
佔格：橫向 __ 格、直向 __ 格
數量限制：
互動：無／說明互動
參考圖片：
必須保留的結構：
不得出現的內容：
特殊顯示需求：
```

若需求未指定特殊顯示倍率，Codex 必須讓圖片寬度預設剛好 fit 格線寬度，並透過正確裁切、畫布尺寸與原始比例讓家具自然落在房車內。
