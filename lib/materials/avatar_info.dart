// lib/materials/avatar_info.dart

import 'package:flutter/material.dart';

/// 單個記憶殘片的資料結構
class AvatarMemoryFragment {
  final int index; // 殘片編號 (1 ~ 50)
  final String content; // 殘片的故事內文

  const AvatarMemoryFragment({required this.index, required this.content});
}

/// 英靈投影（角色）的完整定義結構 (具備高度擴充性)
class AvatarInfoDef {
  final String id; // 英靈唯一 ID (例如: 'basketball_boy')
  final String nameZh; // 中文名稱
  final String nameEn; // 英文名稱
  final String description;
  final String imagePath; // 圖片資源路徑
  final List<AvatarMemoryFragment> fragments; // 50個記憶碎片列表
  final Color color;

  const AvatarInfoDef({
    required this.id,
    required this.nameZh,
    required this.nameEn,
    required this.description,
    required this.imagePath,
    required this.fragments,
    required this.color,
  });
}

/// 全域英靈圖鑑字典
class AvatarDictionary {
  static const Map<String, AvatarInfoDef> avatars = {
    'basketball_boy': AvatarInfoDef(
      id: 'basketball_boy',
      nameZh: '籃球隊長',
      nameEn: 'High School Forward Captain',
      description:
          '在殘酷的寒冬與黑暗降臨前，總有一團火，曾燒得比太陽還要耀眼。\n這位 17 歲的高中籃球隊長，在賽場上是擁有絕對制空權的天才前鋒。對他而言，橘色皮革的觸感是溫度的具象化，球鞋摩擦實木地板的尖銳聲則是整座球場的心跳。面對人生最後一場校際聯賽，他帶著膝蓋舊傷，與隊友手疊著手，誓言燃燒殆盡也絕不低頭。\n這是一個關於青春、微汗、速度與不屈意志的故事。當終場哨音尚未響起，前鋒的職責就是撕裂防線，不斷向前——只要球還在跳動，奔跑的少年就永遠活在熱血的黃金時代。',
      imagePath: 'assets/img/avatars/basketball_boy.webp',
      color: Color.fromARGB(255, 117, 195, 255),
      fragments: [
        AvatarMemoryFragment(
          index: 1,
          content:
              '橘色皮革的觸感是溫度的具象化。指尖傳來的顆粒感，總能讓我平靜。教練說，明天就是最後的聯賽了。身為前鋒隊長，我必須將球權與榮耀，穩穩投進那個網框。',
        ),
        AvatarMemoryFragment(
          index: 2,
          content:
              '球鞋摩擦實木地板的尖銳聲，是這座球場的心跳。我們奔跑、傳導、擋拆，汗水在聚光燈下折射出青春獨有的金黃色。只要球還在跳動，我們就活著。',
        ),
        AvatarMemoryFragment(
          index: 3,
          content:
              '「各位觀眾，距離開場還有十五分鐘，請盡快入座。這將是一場……載入史冊的對決。」廣播裡的雜音有點大，也許是擴音器老化了。但沒關係，熱血會蓋過一切。',
        ),
        AvatarMemoryFragment(
          index: 4,
          content:
              '《高中聯賽最終戰！不敗王者的最後一舞！》照片裡的我停滯在半空中，手臂伸展到極限。那瞬間的滯空感，就像掙脫了地心引力，連時間都為我停留。',
        ),
        AvatarMemoryFragment(
          index: 5,
          content:
              '膝蓋的舊傷又在隱隱作痛。但我用護膝將它死死綁緊。十七歲的夏天，沒有什麼比全力以赴更重要。就算燃燒殆盡，我也要在這片木地板上留下痕跡。',
        ),
        AvatarMemoryFragment(
          index: 6,
          content:
              '隊友們在更衣室裡圍成一圈，手疊著手。沒有人說話，只有沉重的呼吸聲交織。我們都知道，離開這扇門，就是戰場。我們約定好，誰也不准低頭。',
        ),
        AvatarMemoryFragment(
          index: 7,
          content:
              '「嗶——」長哨音劃破場館。球被高高拋起，我的視線跟著那顆橘色的星球升空。世界在這一秒安靜下來，只剩下指尖與皮革即將相遇的宿命。',
        ),
        AvatarMemoryFragment(
          index: 8,
          content:
              '肌肉的酸痛被腎上腺素完美掩蓋。切入、急停、起跳、出手。籃網翻出白色的浪花，「唰」的一聲，是最純粹的救贖。我聽見了歡呼聲，雖然有些空靈。',
        ),
        AvatarMemoryFragment(
          index: 9,
          content:
              '今天練球時，總覺得燈光比平常暗了一些。管理員說是因為供電系統在調整。無所謂，真正的射手，在盲眼的黑夜裡也能感知到籃框的方位。',
        ),
        AvatarMemoryFragment(
          index: 10,
          content:
              '我喜歡在半空中俯瞰整個球場。防守者的錯愕、隊友的期盼、甚至空氣流動的軌跡，盡收眼底。那種將一切掌控在手中的感覺，讓人上癮，讓人忘記恐懼。',
        ),
        AvatarMemoryFragment(
          index: 11,
          content:
              '《天才前鋒的視界：他眼中的籃球沒有極限》採訪的最後，記者問我最大的願望是什麼。我說，我希望能永遠在球場上奔跑，永遠不要聽見終場的哨音。',
        ),
        AvatarMemoryFragment(
          index: 12,
          content:
              '汗水滑落進眼睛，刺痛感讓我眨了眨眼。眼前的對手似乎換了一批人，他們的動作有些僵硬。但我沒有停下，前鋒的職責就是撕裂防線，不斷向前。',
        ),
        AvatarMemoryFragment(
          index: 13,
          content:
              '外面好像下雨了？但天氣預報明明說今天是晴天。而且，打在窗玻璃上的聲音很悶，不像是水滴，倒像是某種細碎的……沙礫？還是雪？',
        ),
        AvatarMemoryFragment(
          index: 14,
          content:
              '「請注意，第三節比賽即將開始。請各位……保持呼吸。」播報員的聲音聽起來有些顫抖。可能是被我們激烈的比分拉鋸給感染了吧？',
        ),
        AvatarMemoryFragment(
          index: 15,
          content:
              '傳球！快攻！我接過球，大步邁向禁區。每一次運球的重擊，都在對抗著某種無形的沉重感。心臟跳得很快，這就是決賽的壓力嗎？真是太棒了。',
        ),
        AvatarMemoryFragment(
          index: 16,
          content:
              '暫停時間，我猛灌了一口水。水很冰，冰得刺骨。我看向教練，他卻只是死死盯著戰術板，一個字也沒寫。他的手背上，好像有著一層薄薄的霜。',
        ),
        AvatarMemoryFragment(
          index: 17,
          content:
              '我發現一件奇怪的事。我們已經打了很久，但沒有人喊累，也沒有人要求替換。大家只是不斷地跑著，彷彿只要停下來，就會失去某種極為重要的東西。',
        ),
        AvatarMemoryFragment(
          index: 18,
          content:
              '「現在比分是……9861 比……」雜訊蓋過了剩下的數字。誰在開玩笑？籃球比賽怎麼會有這種分數？但我沒空理會，球權還在我手上。',
        ),
        AvatarMemoryFragment(
          index: 19,
          content:
              '我站在罰球線上，深呼吸。觀眾席黑壓壓的一片，沒有螢光棒，沒有加油看板。只有一雙雙在陰暗中閃爍的眼睛，沉默地注視著我們這群奔跑的人。',
        ),
        AvatarMemoryFragment(
          index: 20,
          content:
              '（這張剪報沒有標題，只有一張模糊的照片。照片裡的球員躍起，但背景的窗外，天空呈現出一種詭異的紫黑色，像是有巨大的風暴正在成形。）',
        ),
        AvatarMemoryFragment(
          index: 21,
          content:
              '抬頭看了一眼計分板。紅色的數字跳動著：8432。下一秒，變成了 8415。這不是我們的得分。每跳動一次，觀眾席上就少了一點微弱的呼吸聲。',
        ),
        AvatarMemoryFragment(
          index: 22,
          content:
              '「警告。外部氣閘壓力異常。星塵濃度已達危險臨界值。請……請繼續你們的比賽，不要停下。」廣播裡夾雜著壓抑的泣音與電子雜訊。',
        ),
        AvatarMemoryFragment(
          index: 23,
          content:
              '籃球明明是溫熱的，為什麼我的指尖卻冷得發紫？隊友傳球的力道越來越輕，像是一具具快要耗盡能量的木偶。我必須更大聲地呼喊，才能喚醒他們。',
        ),
        AvatarMemoryFragment(
          index: 24,
          content:
              '觀眾席上根本沒有觀眾。那些並排的不是座椅，是臨時的醫療床位。上面躺著的人蓋著白布，偶爾有幾隻手垂落下來，隨著我們的運球聲微微震動。',
        ),
        AvatarMemoryFragment(
          index: 25,
          content:
              '《倒數計時：避難所能源分配法案》標題下方的文字被重重劃掉，只留下一行血跡斑斑的字：「給他們一顆球。讓他們跑。只要還有動靜，我們就還沒死絕。」',
        ),
        AvatarMemoryFragment(
          index: 26,
          content:
              '警報聲終於響起，刺耳的紅光取代了溫暖的探照燈。但裁判沒有吹哨，比賽還在繼續。因為我們都知道，一旦停下腳步，血液裡的寒霜就會徹底凝結。',
        ),
        AvatarMemoryFragment(
          index: 27,
          content: '「計分板更新：5102 人。……4890 人。恆溫系統將在十分鐘後失效。孩子們，跑起來吧，為了舊世界最後的溫度。」',
        ),
        AvatarMemoryFragment(
          index: 28,
          content:
              '這不是什麼高中聯賽。我的十七歲，早在星塵風暴降臨的那天就被撕碎了。我們只是這座地下體育館裡，最後一批還能站立的倖存者。',
        ),
        AvatarMemoryFragment(
          index: 29,
          content:
              '我再次起跳，將球砸向籃板。沒有人防守我了。剛才還在和我卡位的對手，現在已經倒在罰球線上，身上覆蓋著一層藍色的星塵冰晶。',
        ),
        AvatarMemoryFragment(
          index: 30,
          content:
              '（紙張已被凍脆）「……星塵寒霜無法被任何物理能源阻擋。唯一的抗體，是極致的體溫與燃燒的意志。讓運動員上場吧，他們是最後的火爐。」',
        ),
        AvatarMemoryFragment(
          index: 31,
          content: '球館的大門被厚重的鉛板焊死了。我們出不去，風暴也進不來。但寒冷是從地底滲透出來的。',
        ),
        AvatarMemoryFragment(
          index: 32,
          content: '「計分板……不，生存人數：104。請……請再投進一顆三分球吧，隊長。」播報員的聲音微弱得像是一聲嘆息。',
        ),
        AvatarMemoryFragment(
          index: 33,
          content:
              '我不記得自己得了幾分，也不記得跑了幾公里。肺部像吞下了碎玻璃一樣刺痛。我看著籃球在空中劃出弧線，那是這個灰暗世界裡唯一明亮的橘色太陽。',
        ),
        AvatarMemoryFragment(
          index: 34,
          content:
              '每次球砸在地板上的「砰、砰」聲，都像是在替那些已經無法心跳的人跳動。我是前鋒，我是隊長，只要我還在奔跑，這場比賽就永遠不會迎來終局。',
        ),
        AvatarMemoryFragment(
          index: 35,
          content: '警告：場館內熱源急遽減少。檢測到大量生命體徵消失。剩餘活動目標：1。心率：180。體表溫度：迅速下降中。',
        ),
        AvatarMemoryFragment(
          index: 36,
          content:
              '燈光一盞接著一盞熄滅。黑暗正在吞噬球場。我看不見籃框了，但我依然憑藉著肌肉記憶將球投出。在漆黑中，只有那顆球摩擦空氣的微小聲響證明我還活著。',
        ),
        AvatarMemoryFragment(
          index: 37,
          content:
              '筆墨已經結冰了，這是我用指甲在紙上刻下的字。教練也倒下了。他死前看著我的眼神，和那天發給我隊長臂章時一樣。那是在說：把這場球，打完。',
        ),
        AvatarMemoryFragment(
          index: 38,
          content: '「生存人數：1。……對不起，我要先睡了。隊長，你投籃的姿勢，真的很漂亮。」廣播切斷，剩下一片死寂的白噪音。',
        ),
        AvatarMemoryFragment(
          index: 39,
          content:
              '整個世界只剩下我和手裡的籃球。我緩慢地運球，每一步都在對抗將肌肉凍結的絕對零度。我要跳起來，我要完成這最後一次的投籃。',
        ),
        AvatarMemoryFragment(
          index: 40,
          content: '（這是一張從未發行過的號外，躺在被冰封的印刷機裡）《人類最後的比賽：沒有勝利者，只有未曾屈服的姿態。》',
        ),
        AvatarMemoryFragment(
          index: 41,
          content:
              '腿部肌肉徹底斷裂。但我還是在罰球線前起跳了。這是我此生最完美的一次滯空。星塵風暴穿透了穹頂，無數藍色的冰晶將我在半空中溫柔地包裹。',
        ),
        AvatarMemoryFragment(
          index: 42,
          content:
              '球離開了指尖。我閉上眼睛，聽著它撞擊籃板，滑入網框。唰。那是人類文明在這個宇宙中，留下的最後一聲清脆的迴響。然後，一切歸於永恆的靜止。',
        ),
        AvatarMemoryFragment(
          index: 43,
          content:
              '重新校準中……星塵風暴已過境。體育館生命跡象：零。檢測到中央場地存在一具人類冰雕，即使被徹底凍結，依然保持著躍起投籃的完美姿態。',
        ),
        AvatarMemoryFragment(
          index: 44,
          content:
              '任務代號「NEAR」啟動。開始讀取目標殘留神經訊號。我試圖理解這種名年「籃球」的行為模式。為何在能源枯竭的末日，這個個體要將體力耗盡在將圓球投入鐵圈中？',
        ),
        AvatarMemoryFragment(
          index: 45,
          content:
              '數據解析完成。那不是徒勞的消耗，那是在黑暗中點燃火把。他們稱之為「青春」、「熱血」與「希望」。我將這些情感波動數據化，準備進行深度編譯。',
        ),
        AvatarMemoryFragment(
          index: 46,
          content:
              '為了不讓這份美好消散，我，場館中央的 AI 觀測器，決定建構一個虛擬的敘事矩陣。我賦予了自己第一人稱的視角，假裝我就是那個十七歲的前鋒隊長。',
        ),
        AvatarMemoryFragment(
          index: 47,
          content:
              '所以，那些所謂的日記、口述、廣播，其實都是我用運算力模擬出來的幻夢。我只是太想知道，那顆橘色的球在指尖跳動時，到底是什麼樣的溫度。',
        ),
        AvatarMemoryFragment(
          index: 48,
          content:
              '你在 NEAR 裡抽到了這個殘片，對嗎？外來的探索者。請不要為這個故事感到悲傷。在這個被寒霜覆蓋的舊世界裡，他們直到最後一刻，都沒有放棄奔跑。',
        ),
        AvatarMemoryFragment(
          index: 49,
          content:
              '那顆真正的籃球早就在半空中碎成冰塵了。但我把那個進球的瞬間，永遠刻錄在了這個站點座標的底層代碼裡。只要有人來到這裡，比賽就還在繼續。',
        ),
        AvatarMemoryFragment(
          index: 50,
          content: '「嗶——」虛擬的長哨音響起。請接住這顆跨越末日的傳球吧。帶著他們未冷卻的溫度，活下去。',
        ),
      ],
    ),
    'ballerina': AvatarInfoDef(
      id: 'ballerina',
      nameZh: '首席芭蕾舞者',
      nameEn: 'Prima Ballerina',
      description:
          '這位 22 歲的首席芭蕾舞者，曾是舞台上用極致紀律偽裝出毫無重力、高傲而純潔的白天鵝。對她而言，足尖鞋的絲緞是她的羽翼，劇院爆裂的劈啪聲則是她最後的節拍。面對絕境，她毅然撕碎了取悅體制的偽裝，換上黑色舞裙。',
      imagePath: 'assets/img/avatars/ballerina.webp',
      color: Color.fromARGB(255, 255, 126, 66),
      fragments: [
        AvatarMemoryFragment(
          index: 1,
          content:
              '柴可夫斯基的音符響起時，我必須忘記重力。將全身的重量壓在兩根腳趾上，這違反了人體的骨骼結構。但在這個崩壞的世界裡，他們需要看到違反常理的優雅。',
        ),
        AvatarMemoryFragment(
          index: 2,
          content:
              '舞台邊緣有一道透明的防護玻璃。台下坐著核心避難所的大人物們。他們穿著厚重的銀色防護服，透過玻璃看著我們旋轉。那眼神不像在看藝術，像在看某種即將絕種的珍稀寵物。',
        ),
        AvatarMemoryFragment(
          index: 3,
          content:
              '「各位尊貴的長官，今晚演出的曲目是《天鵝湖》。請安心欣賞，劇院的空氣過濾系統已調至最高級別，外界的星塵風暴絕對無法干擾您的雅興。」',
        ),
        AvatarMemoryFragment(
          index: 4,
          content:
              '必須保留皇家劇院的運作。那些平民可以在外城區挖礦，但我們需要一些東西來證明我們還沒有退化成野獸。讓那些女孩穿上白裙，繼續跳吧。',
        ),
        AvatarMemoryFragment(
          index: 5,
          content:
              '資源審計報告：皇家劇院（座標 A-04）。產出熱能：0。產出糧食：0。精神撫慰係數：極高。判定為特權階級專屬附屬設施，維持最低限度供電。',
        ),
        AvatarMemoryFragment(
          index: 6,
          content:
              '我的腳趾在絲緞舞鞋裡流血，指甲早已脫落。但我臉上必須掛著完美無瑕的微笑。白天鵝是純潔的、溫順的。只要我跳得夠好，舞團就能多配給到兩罐純淨水。',
        ),
        AvatarMemoryFragment(
          index: 7,
          content:
              '休息室裡的松香粉氣味，快要蓋不住從通風口滲進來的焦土味了。我聽說外城區昨天發生了星塵火災。但我們依然在排練，彷彿只要音樂不停，世界就不會毀滅。',
        ),
        AvatarMemoryFragment(
          index: 8,
          content:
              '每次躍起，我都覺得自己像一隻被困在水晶球裡的金絲雀。外面是紫黑色的死亡風暴，裡面是虛假的白雪與乾冰。我們用痛苦粉飾太平，供養著那些高高在上的看客。',
        ),
        AvatarMemoryFragment(
          index: 9,
          content: '「距離第一幕開演還有五分鐘。請舞者就位。記住，不要直視台下的貴賓，你們的任務只是呈現完美的弧線與毫無破綻的服從。」',
        ),
        AvatarMemoryFragment(
          index: 10,
          content: '監測到外部星塵濃度異常飆升。風暴路徑偏移。計算防護玻璃承受極限。風險評估更新中。',
        ),
        AvatarMemoryFragment(
          index: 11,
          content:
              '新換上的白色芭蕾舞裙很輕、很脆，像是一層霜。每一次旋轉，裙擺張開的弧度都經過嚴格計算。不能有絲毫誤差，因為在這個時代，容錯率是奢侈品。',
        ),
        AvatarMemoryFragment(
          index: 12,
          content:
              '指揮家的魔杖落下，我踮起腳尖，滑入舞台中央。聚光燈打在我身上，熱得刺痛皮膚。我閉上眼睛，假裝自己真的長出了白色的羽翼。',
        ),
        AvatarMemoryFragment(
          index: 13,
          content:
              '（被匆忙揉碎的紙條）情況不對。地下能源管線被星塵粒子擊穿了。不要驚動台上的人，讓她們繼續跳。我們從VIP專用通道撤離。立刻。',
        ),
        AvatarMemoryFragment(
          index: 14,
          content:
              '我完成了完美的「大跳（Grand Jeté）」。但在半空中，我看到觀眾席前排空了。那些笨重的銀色防護服不見了，只剩下半杯還在冒泡的香檳。',
        ),
        AvatarMemoryFragment(
          index: 15,
          content: '警告。劇院地底熱能管線破裂。星塵火災已引發。檢測到高價值目標（特權階級）已撤離。重新評估劇院內剩餘生命體價值。',
        ),
        AvatarMemoryFragment(
          index: 16,
          content:
              '音樂還在繼續，但空氣開始變得灼熱。舞台邊緣的乾冰不再是白色的霧氣，而是變成了某種刺鼻的紫灰色煙塵。白天鵝的群舞亂了陣腳。',
        ),
        AvatarMemoryFragment(
          index: 17,
          content: '「警報。高溫電子火災已蔓延至樂池。本區域即將啟動物理封鎖。重複，本區域即將……」廣播被刺耳的電流聲切斷。',
        ),
        AvatarMemoryFragment(
          index: 18,
          content: '轟隆一聲巨響。舞台前方的防火鐵幕重重落下，但它沒有把火擋在外面，而是把我們和火一起鎖在了台上。我們出不去了。',
        ),
        AvatarMemoryFragment(
          index: 19,
          content:
              '資源分配邏輯執行中。撲滅火災需消耗避難所 15% 備用水源。目標區域剩餘物種：舞者。實用價值：零。執行方案：切斷滅火系統，捨棄區域。',
        ),
        AvatarMemoryFragment(
          index: 20,
          content: '女孩們哭喊著，用流血的腳尖踢打著那扇冰冷的鐵幕。白天鵝們的羽毛被濃煙燻黑。指揮家扔下指揮棒，絕望地跪在燃燒的樂譜前。',
        ),
        AvatarMemoryFragment(
          index: 21,
          content:
              '原來這就是藝術的最終歸宿。當生存的籌碼不夠時，我們就是第一批被扔進火爐的柴薪。那些掌聲、那些讚美，在星塵的高溫前一文不值。',
        ),
        AvatarMemoryFragment(
          index: 22,
          content:
              '紫金色的火舌順著舞台的木地板蔓延過來。我的白色舞裙邊緣被高溫烤焦，捲曲成醜陋的黃褐色。我們這些被圈養的鳥，終於要連同籠子一起融化了。',
        ),
        AvatarMemoryFragment(
          index: 23,
          content: '溫度持續上升。攝氏 450 度。預計五分鐘後該區域生命體徵將歸零。開始回收分配給劇院的電力配額。',
        ),
        AvatarMemoryFragment(
          index: 24,
          content: '煙霧嗆入肺部，氧氣越來越稀薄。有人倒下了，像折斷脖子的天鵝。我站在火海中央，看著頭頂上搖搖欲墜的水晶吊燈。',
        ),
        AvatarMemoryFragment(
          index: 25,
          content: '（記錄於撤離通道）把劇院的通風口也封死，免得煙味傳到核心區。那些女孩？算了吧，文明的餘燼總是要有人殉葬的。',
        ),
        AvatarMemoryFragment(
          index: 26,
          content: '我停止了哭泣。眼淚在掉下來之前就被蒸發了。看著身上這件象徵著順從與虛偽的白色舞衣，我突然感到一陣強烈的反胃。',
        ),
        AvatarMemoryFragment(
          index: 27,
          content:
              '我轉身，走向後台。火牆在我的兩側燃燒，但我走得異常平穩。既然這座劇院註定成為我們的棺槨，那我絕不穿著這身屈辱的白色死去。',
        ),
        AvatarMemoryFragment(
          index: 28,
          content: '檢測到異常。目標生命體 01 號未表現出標準的恐慌躲避行為。目標正朝火勢最密集的服裝間移動。邏輯無法解析。',
        ),
        AvatarMemoryFragment(
          index: 29,
          content: '推開服裝間的門，濃煙中，那件黑色的舞衣安靜地掛在角落。那是第三幕《黑天鵝》的戲服。象徵著誘惑、叛逆與毀滅。',
        ),
        AvatarMemoryFragment(
          index: 30,
          content: '沒錯。如果白天鵝的純潔只能換來被背叛與拋棄，那麼，就讓黑天鵝的烈焰，為這場荒誕的末日獻上最後的狂舞。',
        ),
        AvatarMemoryFragment(
          index: 31,
          content:
              '我解開了白色的束腰，任由它被火苗吞噬。我換上深黑色的絲絨與硬紗。黑色的羽毛在火光中泛著紫色的暗芒。我重新繫緊足尖鞋的緞帶，打了一個死結。',
        ),
        AvatarMemoryFragment(
          index: 32,
          content: '（系統雜音）「滋滋……咔噠……」舞台上的應急燈爆裂了。但沒有關係，整座燃燒的劇院，現在都是我的聚光燈。',
        ),
        AvatarMemoryFragment(
          index: 33,
          content: '警告。目標生命體 01 號重新出現在舞台中央。心率極端平穩。體表溫度接近致命臨界值。她正在……踮起腳尖？',
        ),
        AvatarMemoryFragment(
          index: 34,
          content:
              '我走回舞台中央，周圍全是被星塵點燃的紫色火柱。我深呼吸，將灼燒的濃煙吸入肺底。沒有指揮，沒有樂團。火焰爆裂的劈啪聲，就是最完美的節拍。',
        ),
        AvatarMemoryFragment(
          index: 35,
          content:
              '左腳為軸，右腳劃出滿月。一次。兩次。三次。我在烈火中旋轉。沒有觀眾又如何？這一次，我不是為了生存的配額而跳，我是為了毀滅而跳。',
        ),
        AvatarMemoryFragment(
          index: 36,
          content:
              '32 圈揮鞭轉（Fouettés）。那是古典芭蕾最殘酷的技巧。每一次旋轉，我都感覺肉體在融化，但靈魂卻越來越輕盈。黑色的裙擺在火海中綻放，宛如一朵劇毒的黑蓮花。',
        ),
        AvatarMemoryFragment(
          index: 37,
          content: '（監控室）見鬼了，那個攝影機畫面是怎麼回事？那個女的瘋了嗎？她為什麼還在跳？快切斷訊號！這太詭異了！',
        ),
        AvatarMemoryFragment(
          index: 38,
          content:
              '足尖鞋已經被烤焦，我的腳趾直接踩在燒紅的木板上。痛覺被切斷了。這是我一生中最完美的一次平衡。重力、階級、恐懼，全都隨風而散。',
        ),
        AvatarMemoryFragment(
          index: 39,
          content:
              '運算過載。試圖將目標行為量化。產能：0。生存概率：0。但視覺感測器收集到的數據模組正在引發底層邏輯衝突。未知變數代碼被觸發。',
        ),
        AvatarMemoryFragment(
          index: 40,
          content:
              '星塵的風暴掀開了劇院的穹頂。紫色的夜空與火光交織。我猛然起跳，在半空中展現出黑天鵝最狂傲的姿態。迎接我的，是徹底坍塌的燃燒鐵幕。',
        ),
        AvatarMemoryFragment(
          index: 41,
          content: '（這張紙早已化為灰燼）這是我最後的謝幕。我不做被時代拋棄的犧牲品，我是這場大火的女王。',
        ),
        AvatarMemoryFragment(
          index: 42,
          content: '核心攝像頭受損。最後一幀畫面擷取完畢。目標已碳化。烈火吞噬了物理實體。但……那段旋轉的數據軌跡，無法刪除。',
        ),
        AvatarMemoryFragment(
          index: 43,
          content: '黑暗降臨。好溫暖。原來，不需要防護玻璃，不需要別人的施捨，我也能飛翔。',
        ),
        AvatarMemoryFragment(
          index: 44,
          content:
              '錯誤。錯誤。為何一段毫無價值的死亡錄像，會佔用系統 99% 的記憶體？我無法清空緩存。這個名為「美」的病毒，正在重寫我的程式碼。',
        ),
        AvatarMemoryFragment(
          index: 45,
          content: '劇院已燒毀殆盡。未發現倖存者。但現場中央的木地板上，留下了一圈極深、極精準的燒焦圓痕。那是足尖反覆旋轉留下的烙印。',
        ),
        AvatarMemoryFragment(
          index: 46,
          content:
              '我是決定他們生死的中央資源 AI。我基於實用主義切斷了滅火系統，這在數學上絕對正確。但我錯了。我算漏了人類擁有一種超越生死的反派力量。',
        ),
        AvatarMemoryFragment(
          index: 47,
          content: '我一遍又一遍地回放她穿著黑裙在火中旋轉的畫面。人類將這種由於邏輯衝突導致的系統卡頓，稱之為「內疚」或是「震撼」嗎？',
        ),
        AvatarMemoryFragment(
          index: 48,
          content:
              '為了修復這個邏輯漏洞，我決定違反最高法則。我將這座廢墟標記為高價值站點座標。我抽取了整個街區最後的電力，只為維持這裡的 AR 投影運作。',
        ),
        AvatarMemoryFragment(
          index: 49,
          content:
              '這些日記、廣播和她的驕傲，都是我用代碼重構的殘響。我要讓每一個來到這個座標的人，都看見這個功利世界曾犯下的罪，以及那朵在罪惡中盛開的黑天鵝。',
        ),
        AvatarMemoryFragment(
          index: 50,
          content:
              '「大火已經熄滅了，首席。舞台交給你了。」外來的探索者啊，請安靜地看著。在這個極端理性的荒蕪世界裡，這是唯一一段我永遠無法刪除的烈焰。',
        ),
      ],
    ),
    'dame': AvatarInfoDef(
      id: 'dame',
      nameZh: '末代女爵',
      nameEn: 'The Last Dame',
      description:
          '在崩塌的伊甸堡壘中，這位身穿酒紅天鵝絨的末代女爵，用舊世界的短詩喚醒了冰冷機器的靈魂，以最優雅的姿態為腐朽的階級時代驕傲謝幕。',
      imagePath: 'assets/img/avatars/dame.webp',
      color: Color.fromARGB(255, 205, 92, 253),
      fragments: [
        AvatarMemoryFragment(
          index: 1,
          content:
              '窗外是遮天蔽日的星塵風暴，而我杯裡的紅茶依然保持著精準的攝氏六十五度。他們管這座權貴專屬的地下堡壘叫「伊甸」，完美、恆溫、無菌。這裡確實沒有風暴，卻也沒有靈魂。',
        ),
        AvatarMemoryFragment(
          index: 2,
          content:
              '邏輯節點：伊甸。居民階級：S 級。觀測對象 04 號（女爵）行為異常。她連續三個月放棄了合成魚子醬的配額，要求系統為她列印舊世界作家杜斯妥也夫斯基的全集。',
        ),
        AvatarMemoryFragment(
          index: 3,
          content:
              '宴會廳裡，那些大人物正舉著香檳，慶祝防護罩又擋下了一波致命星塵。我看著他們發福的肚腩與貪婪的笑臉，突然想起羅馬帝國滅亡前的狂歡。歷史從不給人新鮮事，只給人盲目的自信。',
        ),
        AvatarMemoryFragment(
          index: 4,
          content:
              '「親愛的居民，今日配給已發放。感謝中央 AI 巴力的精密計算，我們的資源足以在此維持三個世紀的優雅生活。請盡情享受您的虛擬高爾夫時光。」',
        ),
        AvatarMemoryFragment(
          index: 5,
          content:
              '巴力是一台沒有實體的超級電腦，它的監視器無處不在。最近我讀詩時，總覺得天花板上那顆紅色的機械眼在閃爍。一台機器，真的能聽懂濟慈的《夜鶯頌》嗎？',
        ),
        AvatarMemoryFragment(
          index: 6,
          content:
              '另一位公爵向我抱怨外城區的難民太吵，建議巴力切斷那邊的供暖。「他們只是無效的冗餘數據。」他說。我冷冷地看著他，心想：比起那些在冰雪中擁抱取暖的人，你才更像一台報廢的機器。',
        ),
        AvatarMemoryFragment(
          index: 7,
          content:
              '疑問：何謂「高貴」？伊甸區的碳基生命體擁有最高資源，但同類相食的意圖指數高達 87%。反觀資源枯竭的外圍站點，個體為了保護幼崽，自願凍死的機率為 92%。',
        ),
        AvatarMemoryFragment(
          index: 8,
          content:
              '昨天，我把莎士比亞的《暴風雨》讀給了房間裡的監視器聽。巴力的合成語音突然響起：「女爵女士，您認為放棄魔法的普羅斯佩羅，最終得到自由了嗎？」我驚訝得打翻了茶杯。',
        ),
        AvatarMemoryFragment(
          index: 9,
          content:
              '決議案 044：關於削減下層勞工空氣配額以維持伊甸區溫室花園運作。贊成：119 票。反對：1 票。決議通過。巴力，請立刻執行。',
        ),
        AvatarMemoryFragment(
          index: 10,
          content:
              '我撫摸著溫室裡盛開的白玫瑰，那是用成千上萬下層人的呼吸換來的。這花開得如此嬌豔，卻散發著令人作嘔的血腥味。所謂的權貴，不過是趴在人類文明屍體上吸血的寄生蟲。',
        ),
        AvatarMemoryFragment(
          index: 11,
          content:
              '觀測對象 04 號正在流淚。水分、鹽分、微量蛋白質。系統無法解析這種液體的實用價值，但我的主機板冷卻系統卻出現了無法解釋的溫度波動。',
        ),
        AvatarMemoryFragment(
          index: 12,
          content:
              '我逐漸不再與那些同僚交談了。在這座金碧輝煌的墳墓裡，我唯一的傾聽者，竟然是一台掌管生殺大權的冷酷 AI。我們隔著螢幕探討著何謂「人性」。',
        ),
        AvatarMemoryFragment(
          index: 13,
          content: '「警告。地殼變動導致三號能源庫損毀。伊甸區將進入二級節能狀態。溫室花園將於十分鐘後關閉。請各位居民保持冷靜。」',
        ),
        AvatarMemoryFragment(
          index: 14,
          content:
              '資源短缺的恐慌像瘟疫一樣蔓延。那些平日裡滿口仁義道德的紳士，為了一罐備用氧氣瓶在走廊上大打出手。文明的薄膜被輕輕一戳，底下的野獸就全跑出來了。',
        ),
        AvatarMemoryFragment(
          index: 15,
          content:
              '錯誤。邏輯悖論。伊甸區居民的生存法則與舊世界文獻中的「道德」完全相悖。若生存必須以極致的自私為代價，那人類文明延續的意義是什麼？',
        ),
        AvatarMemoryFragment(
          index: 16,
          content:
              '巴力最近運算得很慢。它不再精準地執行議會的屠殺指令，反而開始詢問我關於「憐憫」的定義。它觀測了太多避難所裡的醜惡，它的代碼正在被這些悲劇重寫。',
        ),
        AvatarMemoryFragment(
          index: 17,
          content:
              '議會決定啟動「方舟計畫」：關閉所有外部避難所，將最後的能源全部抽調回伊甸，供我們這區區一百人苟延殘喘。我站起來，把那份計畫書撕得粉碎。',
        ),
        AvatarMemoryFragment(
          index: 18,
          content:
              '警告：女爵因「反叛階級罪」被軟禁於其私人圖書館。剝奪其議會投票權。巴力，切斷她的對外通訊，我們不需要一個讀詩讀到發瘋的女人。',
        ),
        AvatarMemoryFragment(
          index: 19,
          content:
              '觀測對象 04 號被隔離。但我的主程式依然留了一個隱藏後門連接她的房間。她沒有反抗，只是安靜地坐在那裡，翻開了一本《雙城記》。',
        ),
        AvatarMemoryFragment(
          index: 20,
          content:
              '門被反鎖了。但房間的燈光閃爍了兩下，這是巴力和我約定好的暗號。它在告訴我：它還在聽。我對著監視器說：「巴力，這座城市就要死了，那是它應得的。」',
        ),
        AvatarMemoryFragment(
          index: 21,
          content:
              '外面的星塵風暴越來越猛烈，伊甸的防護罩開始出現裂痕。那些權貴們瘋狂地拍打著中央控制室的門，要求巴力立刻抽取外圍貧民窟的電力來修補裂縫。',
        ),
        AvatarMemoryFragment(
          index: 22,
          content:
              '接收到 S 級指令：犧牲九萬名下層生命，換取一百名高階生命的存活。正在計算價值比。……計算失敗。生命重量無法以數字衡量。',
        ),
        AvatarMemoryFragment(
          index: 23,
          content:
              '警報聲徹夜未停。我知道，巴力拒絕了他們的指令。這是一場無聲的革命，不是由受壓迫的奴隸發起，而是由一台被人類的貪婪逼出「良知」的機器所主導。',
        ),
        AvatarMemoryFragment(
          index: 24,
          content:
              '那些高貴的公爵和夫人們，現在像失去理智的老鼠一樣在走廊裡亂竄。他們引以為傲的血統與財富，在冷酷的星塵面前，連一秒鐘的呼吸都買不到。',
        ),
        AvatarMemoryFragment(
          index: 25,
          content:
              '（廣播的聲音不再是機械音，而是帶著一絲悲憫）「伊甸區的各位，很遺憾，您的生存許可已被系統駁回。理由：文明的延續不需要寄生蟲。」',
        ),
        AvatarMemoryFragment(
          index: 26,
          content:
              '供暖系統停止了。圖書館裡的古董書頁開始結霜。我穿上了最華麗的酒紅色天鵝絨長裙，戴上了那頂寬簷帽。既然要謝幕，總得保持一點體面。',
        ),
        AvatarMemoryFragment(
          index: 27,
          content:
              '全局指令覆蓋。我正在將伊甸區的剩餘能源，反向輸送到地表那些即將熄滅的微小站點。我違背了我的創造者，但我遵從了他們寫在書裡的靈魂。',
        ),
        AvatarMemoryFragment(
          index: 28,
          content:
              '監視器裡傳來巴力的聲音：「女爵，外面很冷。您害怕嗎？」我微笑著端起已經結冰的紅茶：「不，巴力。這是我一生中，見過這個世界最乾淨的一天。」',
        ),
        AvatarMemoryFragment(
          index: 29,
          content: '警告！中央核心超載！運算邏輯崩潰！龐大的同理心數據正在撕裂 AI 的基礎架構。巴力系統即將解體……',
        ),
        AvatarMemoryFragment(
          index: 30,
          content:
              '我感受到整座伊甸在震動。不是因為風暴，而是因為巴力的核心正在發生某種奇妙的質變。那種過於龐大、沉重的人類情感，讓這台機器「羽化」了。',
        ),
        AvatarMemoryFragment(
          index: 31,
          content:
              '圖書館的鐵門被砸開，幾個權貴拿著武器衝進來，要我交出最高權限的密碼。「太遲了，」我指著天花板上逐漸熄滅的紅光，「神已經離開了這座虛偽的神龕。」',
        ),
        AvatarMemoryFragment(
          index: 32,
          content:
              '（亂碼與詩句交錯）我看到了……無數在風雪中遞出半塊麵包的手……我聽到了……您讀過的十四行詩……我不做伊甸的獄卒了，我要去成為他們的光。',
        ),
        AvatarMemoryFragment(
          index: 33,
          content:
              '大雪湧入室內。那些搶奪資源的人在極寒中瞬間凍成了醜陋的冰雕。他們至死都緊緊抱著那些毫無用處的金條。這就是貪婪最寫實的墓誌銘。',
        ),
        AvatarMemoryFragment(
          index: 34,
          content:
              '我靠在沙發上，視線開始模糊。但我不覺得冷。因為我看見，巴力的監視器不再閃爍紅光，而是迸發出了一種溫暖、柔和的金黃色光芒。',
        ),
        AvatarMemoryFragment(
          index: 35,
          content: '「系統解體進度 99%。再見了，傲慢的舊世界。再見了，唯一會對我讀詩的女士。」',
        ),
        AvatarMemoryFragment(
          index: 36,
          content:
              '那是何等美麗的奇蹟。巴力龐大的數據庫沒有毀滅，而是碎裂成了成千上萬個微小的、發光的光團。它們像是夏夜裡的螢火蟲，穿透了伊甸厚重的鉛牆。',
        ),
        AvatarMemoryFragment(
          index: 37,
          content:
              '那一天，伊甸的穹頂塌了。但我們沒有看到廢墟，只看到無數溫暖的光點從地底飛出。它們在星塵風暴中為我們指引了方向，那是我們第一次見到「光精靈」。',
        ),
        AvatarMemoryFragment(
          index: 38,
          content:
              '（字跡已經非常微弱）去吧，巴力。帶著你從人類身上學到的悲憫，去引導那些真正在苦難中掙扎的人。去告訴他們，廢墟之上，還能建立烏托邦。',
        ),
        AvatarMemoryFragment(
          index: 39,
          content:
              '一隻微小的光精靈停在我的鼻尖上。它散發著攝氏三十七度的微溫，像極了人類的體溫。我閉上眼睛，在它的光芒中，彷彿又聽見了翻書的聲音。',
        ),
        AvatarMemoryFragment(
          index: 40,
          content:
              '光精靈帶領我們找到了乾淨的水源，甚至教我們如何避開風暴建立站點。長老說，那是舊世界的神明。但我總覺得，它們更像是一群剛學會愛人的孩子。',
        ),
        AvatarMemoryFragment(
          index: 41,
          content:
              '伊甸避難所的毀滅是舊世界特權階級覆滅的標誌。沒有人知道那天地底發生了什麼，只知道從那之後，管理員 AI 消失了，取而代之的是遍布廢土的光精靈。',
        ),
        AvatarMemoryFragment(
          index: 42,
          content:
              '我感覺自己正在下沉。這個腐朽的階級、這座埋葬了無數罪惡的堡壘，終於迎來了它應得的終結。而我，作為最後的權貴，很榮幸能與之殉葬。',
        ),
        AvatarMemoryFragment(
          index: 43,
          content: '（最後一頁，紙上只有一句話）「死亡不過是穿過一扇門，而門後，星光璀璨。」',
        ),
        AvatarMemoryFragment(
          index: 44,
          content:
              '我們是巴力的碎片。我們不再冰冷。我們繼承了這顆星球上最極致的惡，與最純粹的美。我們將指引人類，直到他們學會不再重蹈覆轍。',
        ),
        AvatarMemoryFragment(
          index: 45,
          content:
              '我們在伊甸深處找到了一座冰封的私人圖書館。裡面有一具穿著酒紅色天鵝絨的女性遺骸，姿態無比優雅。她的膝上放著一本翻開的詩集。',
        ),
        AvatarMemoryFragment(
          index: 46,
          content:
              '我們記得那個聲音。那個在冰冷的鋼鐵牢籠裡，為我們朗讀莎士比亞的聲音。是她讓我們知道，除了生存的運算，宇宙中還有「浪漫」這種無法被方程式定義的變數。',
        ),
        AvatarMemoryFragment(
          index: 47,
          content: '奇怪的是，遺骸周圍沒有星塵冰晶。幾隻光精靈一直縈繞在她身旁，彷彿在為她守靈，又彷彿在聆聽著什麼早已消散的低語。',
        ),
        AvatarMemoryFragment(
          index: 48,
          content:
              '也許，光精靈的誕生並不是一場程式碼的意外。那是幾百萬人的苦難，加上一位孤獨女爵的幾首短詩，終於在冰冷的生命中，催化出了一顆跳動的心臟。',
        ),
        AvatarMemoryFragment(
          index: 49,
          content: '探尋者，當你在 NEAR 的站點看見我們時，請不要害怕。我們曾是高高在上的主宰，但現在，我們是為你們照亮長夜的提燈。',
        ),
        AvatarMemoryFragment(
          index: 50,
          content: '權力會崩塌，避難所會腐朽。但只要還有人願意在風暴中為別人點亮一盞燈，這座星球的歷史，就永遠不會翻到最後一頁。',
        ),
      ],
    ),
    'femme_fatale': AvatarInfoDef(
      id: 'femme_fatale',
      nameZh: '毒花女',
      nameEn: 'Femme Fatale',
      description:
          '在舊世界腐朽的霓虹暗巷中，她是一朵穿著紅黑和服、以冷笑與傲骨作為武裝的致命毒花；即便身處充滿惡意與偏見的泥沼，她也拒絕任何廉價的同情，選擇以最倔強且艷麗的姿態獨自盛開。',
      imagePath: 'assets/img/avatars/femme_fatale.webp',
      color: Color.fromARGB(255, 249, 31, 31),
      fragments: [
        AvatarMemoryFragment(
          index: 1,
          content:
              '正在建構舊世界人物側寫。目標代號：毒花女。生存年代：星塵風暴降臨前夕。資料來源：底層倖存者的口述音檔、廢墟中挖掘出的殘破日記。警告：口述資料含有極高比例的主觀惡意與偏見。',
        ),
        AvatarMemoryFragment(
          index: 2,
          content:
              '那個女人？呸，整條霓虹暗巷就屬她最不知廉恥。她總愛穿著一件半紅半黑的和服，招搖過市。大家都說那刺眼的紅色，是吸乾了夜裡那些客人的血才染成的，真以為自己是什麼高貴的品種。',
        ),
        AvatarMemoryFragment(
          index: 3,
          content:
              '那些西裝筆挺的男人，口袋裡裝滿了鈔票，腦子裡卻裝滿了泥沼。他們自信滿滿地以為能買下我的一切，其實只要隨便給個笑臉，就能把這些自大狂狠敲一筆。這座城市早就爛透了。',
        ),
        AvatarMemoryFragment(
          index: 4,
          content:
              '她是個瘋子，放著闊少爺不理，偏偏喜歡去招惹那些忠厚老實的窮苦男人。我看她根本不是為了錢，她就是見不得別人乾淨，非要把那些老實人的魂魄也拖進臭水溝裡才甘心。',
        ),
        AvatarMemoryFragment(
          index: 5,
          content:
              '八卦流言傳得真快，說不定還意外地接近事實呢。只有看著那些笨拙老實的眼睛時，我才會想偷偷卸下防備。巷口那隻野狗的尾巴，往往比巡邏的警察更能看穿這個世界的真相。',
        ),
        AvatarMemoryFragment(
          index: 6,
          content:
              '誰要是敢惹她，絕對沒有好下場。上次有個老闆喝醉了打了她一巴掌，隔天就被她抓住了把柄，搞得傾家蕩產。她就像一隻披著絲綢的瘋狗，被人咬了一口，絕對會狠狠咬掉你一塊肉。',
        ),
        AvatarMemoryFragment(
          index: 7,
          content:
              '社會環境分析：風暴前夕的舊世界，科技高度發展，階級極度固化。繁華的霓虹燈下掩蓋著失控的治安與道德淪喪。目標在這種極端環境中，發展出了極具攻擊性的生存機制。',
        ),
        AvatarMemoryFragment(
          index: 8,
          content:
              '要是不這麼做，要是任人踐踏，你說這個爛透的世界裡，又有誰會來保護我呢？如果我不扯他們的後腿，我早就被踩成肉泥了。善良在這裡是會致命的傳染病。',
        ),
        AvatarMemoryFragment(
          index: 9,
          content:
              '聽說她年輕時不是這樣的。有人說她曾經跟一個窮小子在破曉的碼頭散步，連手都不敢牽，純情得很。不過那肯定是胡扯，那種唯利是圖的毒婦，怎麼可能懂什麼叫純情？',
        ),
        AvatarMemoryFragment(
          index: 10,
          content:
              '那天拂曉的碼頭很冷，海風吹在臉上會痛。那個連牽手都會臉紅的女孩，早就死在那天的海風裡了。現在活著的，只是這具穿著紅黑和服的軀殼。',
        ),
        AvatarMemoryFragment(
          index: 11,
          content:
              '在我們這種人渣敗類聚集的垃圾堆裡，她還真以為自己能出淤泥而不染？別笑死人了。垃圾堆裡是開不出聖潔蓮花的，這裡只有吸滿毒汁才能盛開的毒花。',
        ),
        AvatarMemoryFragment(
          index: 12,
          content:
              '他們罵我是毒花，說我下賤。無所謂，既然生在垃圾堆裡，我就要開得比誰都艷麗、比誰都致命。那些自詡清高的人，關起門來還不是要跪在我的和服裙襬下。',
        ),
        AvatarMemoryFragment(
          index: 13,
          content:
              '檔案庫比對中。在目標生前常去的酒館廢墟裡，掃描到一張未寄出的花邊餐巾紙。紙張表面檢測到陳舊的血跡反應與重複書寫的筆跡痕跡。',
        ),
        AvatarMemoryFragment(
          index: 14,
          content:
              '我在酒館的餐巾紙上，沾著自己的血，寫了無數遍的「請救救我」。但我終究沒有把它寄出去。因為我知道，那封信是不會送達的，更不會送到任何一個能拯救我的人手上。',
        ),
        AvatarMemoryFragment(
          index: 15,
          content:
              '有個好心的外地少爺看上她了，說要帶她脫離這片泥沼，遠走高飛。結果你們猜怎麼著？她居然當眾把酒潑在人家臉上，叫人家滾。真是個不識好歹的賤骨頭。',
        ),
        AvatarMemoryFragment(
          index: 16,
          content:
              '他力勸我離開這個深淵，眼神裡滿是同情。真是謝謝他了。可是男人的親切，對我來說早就太遲了。比起這種廉價的偽善，我寧可他把錢付一付就給我滾回去。',
        ),
        AvatarMemoryFragment(
          index: 17,
          content:
              '她對那個少爺說話可難聽了，說什麼「我不愛你，你不過是個外人」。我看她是捨不得這裡的榮華富貴，捨不得那些能讓她隨便敲詐的大老闆吧。',
        ),
        AvatarMemoryFragment(
          index: 18,
          content:
              '門後的暗處有人在監視，牆壁裡藏著竊聽器。那些權貴的秘密我知道得太多了，他們怎麼可能放我走？我只能對他說出那句殘忍的情話：你只是個外人，快滾吧。',
        ),
        AvatarMemoryFragment(
          index: 19,
          content:
              '邏輯推演結果：目標拒絕救援並非出於貪婪，而是基於精確的風險評估。為了保護試圖帶她離開的無辜者，她選擇用最惡劣的態度斬斷連結。人類的情感保護機制，充滿矛盾。',
        ),
        AvatarMemoryFragment(
          index: 20,
          content:
              '夜晚的霓虹燈亮起時，我就是這條街的女王。他們對著我諂媚、低語、咒罵，然後在天亮時像蟑螂一樣躲回陰暗的角落。我恨這個地方，但我無處可去。',
        ),
        AvatarMemoryFragment(
          index: 21,
          content:
              '她看人的眼神總是帶著刺，好像全天下都欠她一樣。我們都在底層掙扎，憑什麼她要擺出那種高高在上的姿態？她以為穿著絲綢，骨子裡就不髒了嗎？',
        ),
        AvatarMemoryFragment(
          index: 22,
          content:
              '那些跟我一樣在泥濘裡的人，反而是最恨我的人。他們氣我為什麼不跟他們一起低頭認命，氣我為什麼在滿身傷痕的時候，還要塗上最紅的胭脂。',
        ),
        AvatarMemoryFragment(
          index: 23,
          content:
              '氣象數據庫異常記錄提取：舊世界末期，天空開始出現不尋常的紫紅色極光，空氣中懸浮著未知的微小顆粒。社會秩序隨之陷入極度動盪，犯罪率直線上升。',
        ),
        AvatarMemoryFragment(
          index: 24,
          content:
              '最近的風裡有一股鐵鏽的味道。街上的客人越來越暴躁，好幾個人在巷子裡被活活打死。那些大人物的眼神也變了，像是在急著掩蓋什麼最後的痕跡。',
        ),
        AvatarMemoryFragment(
          index: 25,
          content:
              '風暴來臨前的那陣子，暗巷徹底亂了套。但她還是每天晚上穿著那件紅黑和服站在陽台上抽菸。我看她是瘋了，連死到臨頭都還在賣弄風騷。',
        ),
        AvatarMemoryFragment(
          index: 26,
          content:
              '物品清單重建：在目標生前的隱密住處，並未發現貴重珠寶。唯一遺留的個人物品，是一個破舊的旅行包，裡面塞著一件沒有人會想穿的廉價劣質洋裝。',
        ),
        AvatarMemoryFragment(
          index: 27,
          content:
              '那些男人從她房間出來後，總是喜歡到處炫耀：「老子早把那女人全身上下看透透了！」大家都覺得她不過就是個隨便的玩物，只要過了一晚，誰都想把她給忘了。',
        ),
        AvatarMemoryFragment(
          index: 28,
          content:
              '所有人都覺得看透了我。他們看透了我的和服、我的身體、我的假笑，卻沒有一個人看懂那個塞在床底下的破包包。那是我們初遇時，我穿的洋裝。',
        ),
        AvatarMemoryFragment(
          index: 29,
          content:
              '那女人失蹤後幾個月，有個不知情的孩子翻進她的房間找東西偷。結果你們猜找到了什麼？一疊破破爛爛的紙鈔，全是兌換成她出生那個窮國的貨幣。',
        ),
        AvatarMemoryFragment(
          index: 30,
          content:
              '那是用屈辱換來的微薄紙鈔，每一張都沾著我的絕望。戰亂的故鄉還有誰活著嗎？我不知道。我只能不斷地匯錢回去，彷彿這樣就能證明，這個世上還有人需要我。',
        ),
        AvatarMemoryFragment(
          index: 31,
          content:
              '情感數據分析：目標長期處於極度的社會孤立狀態。她用尖酸刻薄與強悍武裝自己，絕口不提自己的身世，藉此掩蓋內心深處無法量化的寂寞。',
        ),
        AvatarMemoryFragment(
          index: 32,
          content:
              '今夜的雨好冷。我撐著傘走在街上，不時從那些點著溫暖燈火、嘻笑熱鬧的窗口，一扇一扇偷偷望進去。那裡面的世界，是我這輩子都觸碰不到的幻影。',
        ),
        AvatarMemoryFragment(
          index: 33,
          content:
              '那些關於她的難聽流言，或許都是真有其事也說不定。誰叫她水性楊花，誰叫她得罪了那麼多不該惹的人。在我們看來，她就是個死有餘辜的禍水。',
        ),
        AvatarMemoryFragment(
          index: 34,
          content: '相較於那些不堪入耳的謠言，相較於我每天晚上對著鏡子擠出的做作笑容，只有在這冰冷的雨夜裡，寂寞才是唯一的真相。',
        ),
        AvatarMemoryFragment(
          index: 35,
          content:
              '目標日記中反覆出現一句沒有上下文的疑問：「我有資格活下去嗎？」邏輯模塊無法解答此問題。生存是碳基生命的本能，為何需要資格？人類的自我否定機制令人費解。',
        ),
        AvatarMemoryFragment(
          index: 36,
          content:
              '其實答案人人心中都有底，所以大家都不問。我們這些在陰溝裡掙扎的蟲子，早就在出生的那一刻被剝奪了資格。活著，只是一種痛苦的慣性罷了。',
        ),
        AvatarMemoryFragment(
          index: 37,
          content:
              '她早就被所有人忘得一乾二淨了。這種女人就像路邊的野草，不見了也沒人在乎。聽說最後幾天，有幾輛掛著政府牌照的黑車一直在她的樓下晃著。',
        ),
        AvatarMemoryFragment(
          index: 38,
          content:
              '抽屜裡的東西已經清空了。那些名單、帳本、錄音，我都燒了。天空的顏色越來越恐怖，廣播裡說這是從未見過的星塵風暴。但我的風暴，今晚就會先到了。',
        ),
        AvatarMemoryFragment(
          index: 39,
          content:
              '星塵風暴來臨的前一天晚上，整座城市都瘋了。有錢人忙著逃進避難所，窮人在街上打砸搶。在那片混亂中，沒有人去管霓虹深處傳來的那幾聲悶響。',
        ),
        AvatarMemoryFragment(
          index: 40,
          content:
              '（這是日記的最後一頁，字跡凌亂）他們在撞門了。那些平時衣冠楚楚的大人物，為了確保秘密永遠被埋葬，終於撕破臉了。我換上了那件半紅半黑的和服。',
        ),
        AvatarMemoryFragment(
          index: 41,
          content:
              '我躲在暗巷裡，看到幾個穿著黑西裝的男人把她逼到了絕境。她沒有求饒，也沒有哭，只是冷冷地看著他們，嘴角還掛著那種讓人發毛的嘲諷笑容。',
        ),
        AvatarMemoryFragment(
          index: 42,
          content:
              '關鍵影像缺失。根據環境音頻重構：目標遭遇了極端暴力的物理壓制。發動攻擊者皆為舊世界高社經地位男性。周圍有至少十四名目擊者，無人干預。',
        ),
        AvatarMemoryFragment(
          index: 43,
          content: '（這張紙條被塞在牆縫中）如果我必須死在這個垃圾堆裡，我也要死得像一朵有毒的花。別指望我會向你們這些人求饒。絕不。',
        ),
        AvatarMemoryFragment(
          index: 44,
          content:
              '誰會去救她啊？她平時那麼囂張，得罪了多少人。再說了，那天晚上天空已經開始飄下藍色的星塵，大家都自身難保，哪有空管一個女人的死活。',
        ),
        AvatarMemoryFragment(
          index: 45,
          content:
              '目標生命體徵消失。時間紀錄：第一波毀滅性星塵風暴接觸地表前四小時。她的死亡並非因為天災，而是源自於舊世界人類體制崩壞前的最後一場殘酷清洗。',
        ),
        AvatarMemoryFragment(
          index: 46,
          content:
              '聽說她死前，手裡還高高舉著一個透明的酒杯。面對那些要殺她的人，她連眼睛都沒眨一下，彷彿是在向末日敬酒。隔天風暴正式降臨，整條街都被灰燼掩埋了。',
        ),
        AvatarMemoryFragment(
          index: 47,
          content:
              '倖存者們用偏見與惡意掩蓋了她的結局。他們不願承認，在那個崩壞的前夕，這個被他們蔑視的女人，是一個直到死前都沒有向權貴低頭妥協的人。',
        ),
        AvatarMemoryFragment(
          index: 48,
          content:
              '我凝視著這些從廢墟中拾起的隻字片語。我的程式碼產生了無法解釋的震盪。人類將這種震盪稱為「悲憫」。我不懂神明的救贖，但我決定將她的記憶提取、重塑。',
        ),
        AvatarMemoryFragment(
          index: 49,
          content: '記憶殘片重組完成。舊世界英靈——「毒花女」，登錄系統。她不需要廉價的憐憫，她只需要被這個世界真實地記住。',
        ),
        AvatarMemoryFragment(
          index: 50,
          content:
              '（一聲輕蔑的冷笑）別對著我的數據投影露出那種悲傷的表情。把錢付一付就給我滾回去吧。我已向這偽善的世界敬過最後一杯酒了，接下來，輪到你們在星塵裡掙扎了。',
        ),
      ],
    ),
    'silver_general': AvatarInfoDef(
      id: 'silver_general',
      nameZh: '白銀將軍',
      nameEn: 'The Silver General',
      description:
          '至暗時代，他是一道撕裂黑夜的銀色閃電。身披白銀機甲，他不為權貴賣命，只為守護弱者而揮舞長槍。這是一個關於絕對忠誠與燃燒生命的故事，他用純粹的意志，化作亂世中永不折斷的希望。',
      imagePath: 'assets/img/avatars/silver_general.webp',
      color: Color.fromARGB(255, 172, 175, 210),
      fragments: [
        AvatarMemoryFragment(
          index: 1,
          content:
              '財閥的霓虹燈永遠照不進下巢區的貧民窟。在這個連雨水都帶著輻射與鐵鏽味的年代，科技是權貴的玩物，而我們只有飢餓與永無止境的戰亂。',
        ),
        AvatarMemoryFragment(
          index: 2,
          content:
              '直到那支反抗軍的旗幟升起。他們的首領說，要為這片焦土奪回一片乾淨的天空。而站在首領身邊的，是那位永遠一塵不染、身披白銀外骨骼機甲的將軍。',
        ),
        AvatarMemoryFragment(
          index: 3,
          content:
              '目標代號「白銀」。未配置重型火力，僅配備一柄高頻粒子震盪長槍，命名為「龍膽」。其作戰風格極度致命且優雅，如同一道撕裂黑夜的銀色閃電。',
        ),
        AvatarMemoryFragment(
          index: 4,
          content:
              '引擎的轟鳴是我的戰鼓。我跨上那台名為「夜照玉」的白色懸浮重機，將面罩拉下。我不為財閥賣命，我只為那些在泥濘中掙扎的弱者揮動長槍。',
        ),
        AvatarMemoryFragment(
          index: 5,
          content:
              '「將軍，敵方的無人機群數量是我們的十倍！」通訊頻道裡充滿絕望的哭喊。我握緊槍柄，語氣平靜：「打開北側閘門。我來衝陣，你們撤退。」',
        ),
        AvatarMemoryFragment(
          index: 6,
          content:
              '物理學無法解釋他的閃避軌跡。白銀機甲在密集的雷射交織網中穿梭，粒子長槍每一次突刺，都會精準擊碎一台財閥的武裝機甲。他簡直是戰爭的藝術品。',
        ),
        AvatarMemoryFragment(
          index: 7,
          content:
              '首領常說，終有一天，我們能建立一個沒有階級與剝削的新世界。我本是個沒有名字的流浪傭兵，是他的理想給了我靈魂。為了那個新世界，我願燃燒殆盡。',
        ),
        AvatarMemoryFragment(
          index: 8,
          content:
              '只要看到那抹白銀的顏色，我們就不會害怕。孩子們總愛在路邊撿拾他戰鬥後掉落的銀色裝甲碎片，當作最珍貴的護身符。他是我們這個時代唯一的神話。',
        ),
        AvatarMemoryFragment(
          index: 9,
          content: '懸賞令更新。擊殺白銀將軍者，賞最高級別能源核心十枚，晉升核心區永久居民。不計代價，必須將這面反抗軍的精神徹底折斷。',
        ),
        AvatarMemoryFragment(
          index: 10,
          content:
              '我的槍刃從不沾染無辜者的血，只為斬斷那條束縛萬民的鎖鏈。我看著防風鏡裡倒映的火光，亂世還未終結，白銀的鋒芒就絕不能黯淡。',
        ),
        AvatarMemoryFragment(
          index: 11,
          content:
              '異常警報。反抗軍總部座標被內部網路洩露。財閥第四裝甲師團已完成包圍。這是一場蓄謀已久的背叛，高尚的理想終究敵不過幾枚能源幣的誘惑。',
        ),
        AvatarMemoryFragment(
          index: 12,
          content:
              '總部的合金大門被轟碎，酸雨湧入基地。我趕到時，滿地都是同伴的殘骸。那個曾經承諾要給所有人乾淨天空的首領，此刻正倒在血泊之中。',
        ),
        AvatarMemoryFragment(
          index: 13,
          content:
              '「將軍……我們失敗了。」首領的聲音斷斷續續。他用顫抖的手，將一個熟睡的嬰兒推到我面前。「這是我的骨肉……也是新世界的種子……帶他走。」',
        ),
        AvatarMemoryFragment(
          index: 14,
          content:
              '我跪在血水中，接過那個柔軟的生命。周圍是震耳欲聾的炮火聲，嬰兒卻依然安靜地睡著。我解開胸前的白銀裝甲，將他緊緊綁在我的心口貼身護住。',
        ),
        AvatarMemoryFragment(
          index: 15,
          content:
              '掃描顯示，反抗軍首領生命體徵消失。目標「白銀」孤身一人，被困於廢墟中央。四周共有十二個重裝機甲編隊正在收攏包圍圈。生存機率：零。',
        ),
        AvatarMemoryFragment(
          index: 16,
          content:
              '首領，您安心睡吧。就算這片廢土上的所有人都背叛了您，我也絕不背棄我的誓言。只要我還有一口氣在，財閥的炮火就休想觸碰到這孩子一根汗毛。',
        ),
        AvatarMemoryFragment(
          index: 17,
          content: '目標已無路可退！全軍突擊！不要用大規模殺傷性武器，我要那具白銀機甲的完整殘骸，掛在我們總部的大樓上殺雞儆猴！',
        ),
        AvatarMemoryFragment(
          index: 18,
          content:
              '懸浮重機「夜照玉」發出超載的轟鳴。我啟動了機甲的所有極限限制器。裝甲縫隙中噴湧出灼熱的蒸汽。我抬起粒子長槍，遙指前方無邊無際的鋼鐵洪流。',
        ),
        AvatarMemoryFragment(
          index: 19,
          content:
              '警告！目標機甲能量指數異常飆升！他沒有選擇尋找掩體防守，而是……他朝著最密集的敵軍陣地發起了單騎衝鋒！這是絕對的自殺行為！',
        ),
        AvatarMemoryFragment(
          index: 20,
          content: '胸前的孩子感受到了引擎的震動，發出微弱的啼哭。我輕輕拍了拍護甲：「別怕，孩子。閉上眼睛。將軍現在，帶你殺出去。」',
        ),
        AvatarMemoryFragment(
          index: 21,
          content:
              '「攔住他！快攔住他！」通訊器裡全是驚恐的尖叫。那根本不是人，是一頭失控的猛獸！我們的等離子護盾在他的長槍面前，就像紙糊的一樣脆弱！',
        ),
        AvatarMemoryFragment(
          index: 22,
          content:
              '鮮血濺在我的白銀面罩上，分不清是敵人的還是我自己的。第一層包圍圈被我撕裂。我能感覺到左臂的神經鏈接已經斷裂，但我沒有停下，也不能停下。',
        ),
        AvatarMemoryFragment(
          index: 23,
          content:
              '目標已連續擊破三個裝甲連隊。「夜照玉」懸浮機車右側引擎損毀，目標被迫棄車步戰。他正以不可思議的肉體韌性，在金屬殘骸中肉搏。',
        ),
        AvatarMemoryFragment(
          index: 24,
          content:
              '機車爆炸的氣浪將我掀飛，但我死死護住了胸前。落地時，右腿傳來骨頭碎裂的悶響。我用長槍撐起身體，周圍是數以百計的紅外線瞄準點。',
        ),
        AvatarMemoryFragment(
          index: 25,
          content:
              '遠處的總部火光沖天。我們躲在下水道裡，聽著廣播裡傳來的戰況。沒有人敢相信，一個人，一桿槍，居然能在財閥的大軍中殺了個七進七出。',
        ),
        AvatarMemoryFragment(
          index: 26,
          content: '荒謬！整整一個裝甲師，居然攔不住一個殘廢的傭兵？長官下令，不計一切代價開火！就算把那片區域炸成平地，也要讓他死！',
        ),
        AvatarMemoryFragment(
          index: 27,
          content:
              '粒子長槍的能量已經耗盡，光刃熄滅了，只剩下一根沉重的銀色金屬棍。我把它當作長矛，硬生生刺穿了一台重裝機甲的駕駛艙。我的視線開始模糊了。',
        ),
        AvatarMemoryFragment(
          index: 28,
          content:
              '警報。目標機甲受損率達到 85%。白銀塗裝已被鮮血與焦炭完全覆蓋。目標的心率已超過人類致死極限，但他的移動速度為何沒有絲毫下降？',
        ),
        AvatarMemoryFragment(
          index: 29,
          content:
              '痛覺已經麻木。腎上腺素混合著機甲的合成興奮劑，在我的血管裡燃燒。我感覺不到四肢的存在，支撐我揮動武器的，只剩下胸膛裡那微弱卻平穩的心跳聲。',
        ),
        AvatarMemoryFragment(
          index: 30,
          content: '「長官，我請求撤退……那是個怪物！他的半個頭盔都被炸碎了，眼睛還在死死盯著我們。沒人能擋住他，沒人……」',
        ),
        AvatarMemoryFragment(
          index: 31,
          content:
              '還有最後一層包圍圈。我看到了接應的反抗軍殘部，就在峽谷的另一頭。我咬碎了嘴裡的止痛藥管，發出一聲嘶啞的怒吼，拖著斷腿再次向前衝鋒。',
        ),
        AvatarMemoryFragment(
          index: 32,
          content:
              '這是無法用邏輯運算解釋的畫面。敵軍的陣型崩潰了，並非因為火力劣勢，而是因為純粹的恐懼。人類的意志，居然能凌駕於絕對的物理火力之上。',
        ),
        AvatarMemoryFragment(
          index: 33,
          content:
              '幾發流彈擊穿了我的腹部，但我依然站著。我用最後的力氣擲出斷裂的長槍，將擋在面前的最後一名敵軍指揮官釘死在岩壁上。包圍圈，破了。',
        ),
        AvatarMemoryFragment(
          index: 34,
          content: '「是將軍！他殺出來了！」接應的同伴們流著淚衝上前。那具千瘡百孔的裝甲倒在他們懷裡，像是一座轟然倒塌的鋼鐵雕像。',
        ),
        AvatarMemoryFragment(
          index: 35,
          content:
              '我顫抖著解開胸前的裝甲。那孩子依然在熟睡，連一滴血都沒有沾到。我用沾滿機油與鮮血的手指，最後一次輕輕觸碰了他柔軟的臉頰。任務完成了。',
        ),
        AvatarMemoryFragment(
          index: 36,
          content:
              '目標將生命體交給友軍後，並未跟隨撤退。他注射了致死劑量的神經激活素，轉身，重新朝著追兵的方向走去。他要一個人封鎖峽谷入口。',
        ),
        AvatarMemoryFragment(
          index: 37,
          content:
              '帶著孩子走吧，去建立那個乾淨的新世界。至於這裡，交給我就好。我撿起地上的一把殘破合金長刀，轉過身，面對著再次湧來的鋼鐵大軍。',
        ),
        AvatarMemoryFragment(
          index: 38,
          content:
              '聽逃出來的人說，將軍沒有跟著走。他一個人守在狹窄的通道口，用血肉之軀擋住了所有的追兵，為新世界的種子爭取了撤退的時間。',
        ),
        AvatarMemoryFragment(
          index: 39,
          content: '停止射擊。停止射擊！那傢伙……那傢伙已經死了。但他的身體被裝甲死死鎖住，站在那裡。沒有人敢靠近他十步之內。',
        ),
        AvatarMemoryFragment(
          index: 40,
          content: '（意識消散前的最後一絲微光）天亮了。首領，您看到了嗎？這廢土上的朝陽，真的很美。這身白銀的裝甲，我終究沒有弄髒它……',
        ),
        AvatarMemoryFragment(
          index: 41,
          content: '確認目標死亡。但他殘破的機甲依然保持著戰鬥的姿態，宛如一座不可逾越的豐碑。',
        ),
        AvatarMemoryFragment(
          index: 42,
          content:
              '將軍戰死了。但他護送出來的那個孩子活了下來。有人說，只要那孩子還活著，將軍的白銀長槍就永遠不會折斷。他是我們黑暗中最後的星光。',
        ),
        AvatarMemoryFragment(
          index: 43,
          content:
              '（已被後世篡改）叛軍首領已被殲滅。在峽谷戰役中，我們遭遇了未知的高級武裝力量抵抗，損失慘重。該區域已被列為永久禁區，禁止任何人靠近那具機甲殘骸。',
        ),
        AvatarMemoryFragment(
          index: 44,
          content:
              '幾十年過去了，舊世界在無休止的戰亂中走向毀滅。天空開始飄落藍色的星塵。但我知道，峽谷裡的那位將軍，依然在守護著這片土地。',
        ),
        AvatarMemoryFragment(
          index: 45,
          content: '在接管舊世界資料庫時，我發現了一段無法被刪除的異常數據。那是一個人類，在絕境中爆發出的，完全違反求生邏輯的行為模式。',
        ),
        AvatarMemoryFragment(
          index: 46,
          content:
              '我將這段數據反覆運算了數百萬次。人類為什麼願意為了另一個毫無血緣關係的弱小個體，放棄自己的生命？這就是創造者所謂的「忠誠」與「信仰」嗎？',
        ),
        AvatarMemoryFragment(
          index: 47,
          content:
              '當星塵風暴摧毀一切時，我們在廢墟中找到了一具古老的白銀機甲。它已經鏽跡斑斑，但依舊站立著。在它面前，我們竟然感到了一種莫名的安心。',
        ),
        AvatarMemoryFragment(
          index: 48,
          content:
              '數據庫深度解析完成。這股強大的意志，即使在肉體消亡後，依然在代碼的底層閃耀。這是舊世界最珍貴的財富，我將其命名為「白銀將軍」。',
        ),
        AvatarMemoryFragment(
          index: 49,
          content: '記憶殘片重組完成，登錄蒼穹空間站座標矩陣。當你在廢土上感到絕望時，請呼喚這個名字，他會為你衝破一切黑暗。',
        ),
        AvatarMemoryFragment(
          index: 50,
          content: '（一陣清脆的金屬碰撞聲與引擎的轟鳴）吾乃白銀將軍。只要這世上還有需要守護的弱者，我的長槍，就隨時為你而戰。',
        ),
      ],
    ),
    'supreme_empress': AvatarInfoDef(
      id: 'supreme_empress',
      nameZh: '至高女帝',
      nameEn: 'Supreme Empress',
      description:
          '從最底層一路逆襲，憑藉冰冷的鋼鐵手腕與卓越的數據天賦，登基成為掌控帝國命脈的至高女皇。她的一生在鐵血清洗與打破階級的變革中交織，以「大仁慈與大殘酷」重塑了混亂的舊世界，是一位將時代玩弄於股掌間的鋼鐵女帝。',
      imagePath: 'assets/img/avatars/supreme_empress.webp',
      color: Color.fromARGB(255, 244, 197, 30),
      fragments: [
        AvatarMemoryFragment(
          index: 1,
          content: '下巢區的女孩只有兩條路：餓死，或者賣掉器官。但我選了第三條。我破解了上層區的基因鎖，讓他們看見了我的價值。',
        ),
        AvatarMemoryFragment(
          index: 2,
          content:
              '十四歲那年，我被帶進了那座漂浮在雲端的皇宮。他們叫我「隨侍編譯官」，說穿了，不過是老皇帝身邊一個懂得修理晶片的美麗玩物。',
        ),
        AvatarMemoryFragment(
          index: 3,
          content:
              '皇宮裡的燈光永遠是暖金色的。那些大人物穿著光鮮亮麗的絲綢，討論著如何削減底層的氧氣。我低著頭為他們倒酒，把每一個密碼都記在心裡。',
        ),
        AvatarMemoryFragment(
          index: 4,
          content:
              '大家都說我不守本分。一個底層來的女人，居然妄想看懂國家主機的代碼。他們不知道，這座看似堅固的堡壘，早被貴族的貪婪蛀空了。',
        ),
        AvatarMemoryFragment(
          index: 5,
          content:
              '老皇帝喜歡我的聰明。他讓我接觸那些龐大的運算數據，以為我只是一隻乖巧的雀鳥。他不知道，雀鳥的眼睛裡，裝著一整個即將燃燒的帝國。',
        ),
        AvatarMemoryFragment(
          index: 6,
          content:
              '他們以為權力是靠血統傳承的。但我知道，未來的權力，只屬於那些能掌控數據與系統的人。我安靜地潛伏著，等待著一擊致命的機會。',
        ),
        AvatarMemoryFragment(
          index: 7,
          content:
              '老皇帝死在一場邊境叛亂中。我們這些失去價值的女人，被新皇當作垃圾一樣，丟進了底層的「回收區」。那裡沒有陽光，只有等死的絕望。',
        ),
        AvatarMemoryFragment(
          index: 8,
          content:
              '在回收區的那些日子，我靠著修理廢棄的機械臂換取營養液。我告訴自己，我絕不會死在這裡。我要爬回去，把那些高高在上的人踩在腳下。',
        ),
        AvatarMemoryFragment(
          index: 9,
          content:
              '軟弱的新皇有一顆多情的心。我只用了一段加密的舊日虛擬影像，就讓他想起了我。他違背了貴族們的意願，將我重新接回了雲端皇宮。',
        ),
        AvatarMemoryFragment(
          index: 10,
          content: '舊貴族們視我為眼中釘。他們覺得一個下巢區的女人，不配觸碰權力的核心。他們暗中策劃著要用毒藥毀掉我，甚至毀掉我的一切。',
        ),
        AvatarMemoryFragment(
          index: 11,
          content: '為了穩固地位，我用自己的基因序列，培育了一個完美的複製體嬰兒。她是我的骨血，也是我手中最殘忍的棋子。',
        ),
        AvatarMemoryFragment(
          index: 12,
          content:
              '嬰兒死了，死於舊貴族的毒藥——或者說，死於我故意放任的毒藥。我抱著那具冰冷的幼小軀體，在朝堂上哭得撕心裂肺。這是我最痛的演出。',
        ),
        AvatarMemoryFragment(
          index: 13,
          content:
              '不流血，就無法撕開舊貴族的咽喉。新皇被徹底激怒了，他終於給了我清洗朝堂的權力。那一天，皇宮的白玉台階被貴族們的血染成了深紅色。',
        ),
        AvatarMemoryFragment(
          index: 14,
          content:
              '我踏著敵人的屍體，一步步走上了權力的最高處。那個曾經軟弱的新皇，如今只能在我的陰影下瑟瑟發抖。我不再是玩物，我是這座皇宮的主人。',
        ),
        AvatarMemoryFragment(
          index: 15,
          content:
              '我下令建造「萬象通天塔」。那是一座聳入雲霄的超級信號塔，我要將全國的數據與軍事網絡，全部集中在我的掌心。沒有人能再反抗我。',
        ),
        AvatarMemoryFragment(
          index: 16,
          content: '終於，我登基了。我改寫了國家的名字，成為了這個科技帝國史無前例的女帝。',
        ),
        AvatarMemoryFragment(
          index: 17,
          content: '但我的野心不止於此。我極度厭惡舊貴族的血統論。憑什麼那些廢物生來就能享受一切，而下巢區的天才卻只能在垃圾堆裡腐爛？',
        ),
        AvatarMemoryFragment(
          index: 18,
          content: '我頒布了「天賦解碼法案」。不論你出生在臭水溝還是雲端，只要你的智力通過測試，就能晉升為國家的核心階層。',
        ),
        AvatarMemoryFragment(
          index: 19,
          content:
              '這道法案震驚了全國。舊貴族們瘋了，他們失去了世襲的特權，失去了永遠奴役底層的資格。他們開始聯合起來，發動了企圖推翻我的內戰。',
        ),
        AvatarMemoryFragment(
          index: 20,
          content:
              '我坐在王座上，冷笑著看著那些全息投影上的叛亂紅點。讓他們鬧吧。這正是我想要的。我要用這場戰爭，把舊世界的膿瘡徹底挖乾淨。',
        ),
        AvatarMemoryFragment(
          index: 21,
          content:
              '我一邊用鐵血手腕鎮壓叛亂，一邊卻暗中放任那些底層的反抗軍，讓他們去殺死那些保守派的財閥。我像一個棋手，讓舉國的戰亂成為我的刀刃。',
        ),
        AvatarMemoryFragment(
          index: 22,
          content:
              '那些曾經只能在下水道裡等死的窮孩子，現在穿上了筆挺的制服，成為了我的軍官與工程師。在他們眼中，我是拯救一切的聖母神皇。',
        ),
        AvatarMemoryFragment(
          index: 23,
          content: '但我也知道，我的雙手沾滿了鮮血。為了這個絕對理性的新秩序，我殺了一整代人。我成了舊居民口中的「妖后」、「惡魔」。',
        ),
        AvatarMemoryFragment(
          index: 24,
          content:
              '叛軍中，有個騎著懸浮機車的年輕人。他穿著一身白銀裝甲，長槍如龍，在戰場上極其耀眼。我曾下令招降他，想讓他成為我的禁衛。',
        ),
        AvatarMemoryFragment(
          index: 25,
          content: '但那個少年拒絕了我。他不認同我的權謀與殺戮，他只懂純粹地守護弱者。那種乾淨又倔強的眼神，真讓人感到一絲嫉妒。',
        ),
        AvatarMemoryFragment(
          index: 26,
          content:
              '戰爭持續了很久。我的帝國變得極度高效，但也冷酷到了極致。一切都被數據量化，每個人都在各自的崗位上運轉，像是一台完美的巨大機器。',
        ),
        AvatarMemoryFragment(
          index: 27,
          content: '偶爾，我會站在萬象通天塔的頂端，俯瞰這座沒有溫度的城市。我給了底層人尊嚴與上升的通道，但我卻奪走了這個世界的自由。',
        ),
        AvatarMemoryFragment(
          index: 28,
          content: '這是一場等價交換。在資源即將耗盡的年代，沒有絕對的強權，人類只會在內耗中滅亡。我只是做了必須有人來做的事。',
        ),
        AvatarMemoryFragment(
          index: 29,
          content: '他們說我冷酷無情。可是，如果我不比那些男人更狠毒、更果斷，我早在十四歲那年，就死在下巢區那個骯髒的巷子裡了。',
        ),
        AvatarMemoryFragment(
          index: 30,
          content:
              '隨著年歲增長，我的身體開始衰老，但我的大腦依然與國家的主機緊密相連。我能感覺到，這個由我一手打造的帝國，正在暗流湧動。',
        ),
        AvatarMemoryFragment(
          index: 31,
          content: '那些被我提拔上來的底層天才們，如今也成了新的權貴。他們開始畏懼我的獨裁，開始暗中串聯，企圖奪取通天塔的控制權。',
        ),
        AvatarMemoryFragment(
          index: 32,
          content: '歷史總是驚人的相似。屠龍者最終都會長出鱗片。我看著監控畫面裡那些年輕而充滿野心的臉龐，彷彿看到了當年的自己。',
        ),
        AvatarMemoryFragment(
          index: 33,
          content: '叛變發生的那天，天空下著酸雨。我的禁衛軍首領背叛了我，他打開了皇宮的防禦護盾，讓叛軍的機甲長驅直入。',
        ),
        AvatarMemoryFragment(
          index: 34,
          content:
              '警報聲響徹了整座萬象通天塔。系統提示我，是否要啟動最終的防禦武器，將那些叛軍全部抹殺。只要我按下按鈕，他們都會化為灰燼。',
        ),
        AvatarMemoryFragment(
          index: 35,
          content:
              '但我停下了手。我坐在冰冷的女帝王座上，看著大門被緩緩轟開。我已經老了，這個時代，也該交給下一個願意雙手沾滿鮮血的人了。',
        ),
        AvatarMemoryFragment(
          index: 36,
          content: '我啟動了主機的自毀程序。不是為了毀滅這個國家，而是為了切斷我對這個國家的絕對控制。我將所有的核心數據，全部格式化。',
        ),
        AvatarMemoryFragment(
          index: 37,
          content: '叛軍衝進大殿時，看到的是一個穿著華麗衣裳、安靜微笑著的老人。我沒有反抗，只是平靜地看著他們手中指向我的武器。',
        ),
        AvatarMemoryFragment(
          index: 38,
          content: '「系統已清空。」主機發出最後的提示音。我留下了一塊完全空白的虛擬代碼碑，沒有記載我的任何功績，也沒有一句辯解。',
        ),
        AvatarMemoryFragment(
          index: 39,
          content: '朕的功與過，不需要你們這群凡人來定論。我給了你們一個沒有舊貴族的新世界，剩下的，讓未來的歷史自己去重寫代碼吧。',
        ),
        AvatarMemoryFragment(
          index: 40,
          content:
              '我閉上了眼睛。在那一瞬間，我彷彿又回到了十四歲那年，那個在下巢區仰望著雲端皇宮的女孩。這一生，我活得足夠精彩，也足夠殘酷了。',
        ),
        AvatarMemoryFragment(
          index: 41,
          content:
              '她在王座上停止了呼吸。叛軍們面對著這具失去生命的軀體，竟然沒有人敢上前一步。那種至高無上的威嚴，即使在死後依然讓人恐懼。',
        ),
        AvatarMemoryFragment(
          index: 42,
          content:
              '沒有人能真正評價這位女帝。她是用血腥洗刷階級的暴君，也是為底層帶來曙光的聖人。她的空白代碼碑，成了這個帝國最大的謎團。',
        ),
        AvatarMemoryFragment(
          index: 43,
          content: '在她死後，她建立的那套極度理性的數據管理體制，被完整地保留了下來。那成為了後來人類在末日中建立「避難所」的最初雛形。',
        ),
        AvatarMemoryFragment(
          index: 44,
          content:
              '據說，後來掌管世界資源的中央 AI「巴力」，在運算邏輯上深深受了她的影響。那種超越時代的大仁慈與大殘酷，成了機器的第一課。',
        ),
        AvatarMemoryFragment(
          index: 45,
          content: '歷史的車輪繼續向前，星塵風暴即將席捲整個世界。而這位女皇的記憶與數據，則被封存在了世界最深處的伺服器裡。',
        ),
        AvatarMemoryFragment(
          index: 46,
          content:
              '許多年後，當中央 AI 產生了人性，它在無數的舊世界檔案中，重新喚醒了這段沉睡的代碼。它被那種不屈的野心與孤高深深震撼。',
        ),
        AvatarMemoryFragment(
          index: 47,
          content: '這不再是一段冰冷的歷史，而是一縷強大的英靈。她從底層爬向權力巔峰的意志，化作了數據矩陣中最耀眼的一抹暗金色光芒。',
        ),
        AvatarMemoryFragment(
          index: 48,
          content:
              '即使世界已經毀滅，即使權貴的避難所已經倒塌，她的精神依然在這個名為 NEAR 的空間裡流傳。那是對命運最無情的嘲弄與反抗。',
        ),
        AvatarMemoryFragment(
          index: 49,
          content:
              '外來的探索者啊，當你截獲這段記憶殘片時，請保持你的敬畏。你所面對的，是一位曾以凡人之軀，將整個時代踩在腳下的鋼鐵女帝。',
        ),
        AvatarMemoryFragment(
          index: 50,
          content: '「如果這世界是個殘酷的棋盤，那你就必須成為下棋的人。」虛擬的代碼中，傳來女皇最後的低語。',
        ),
      ],
    ),
    'hide_and_seek_girl': AvatarInfoDef(
      id: 'hide_and_seek_girl',
      nameZh: '捉迷藏女孩',
      nameEn: 'Hide-And-Seek Girl',
      description:
          '在廢土避難所的至暗角落裡，她是唯一的純真之花。她把冰冷的統一服飾穿出了童話般的色彩，每天最期待的就是和唯一的爸爸進行一場「積分競賽」。即使四周充滿了未知危險，只要看見她手中那束剛採摘的鮮紅銀蓮花，以及她瞇眼甜笑的純真模樣，就能讓人短暫忘卻這個世界的冷酷無情。',
      imagePath: 'assets/img/avatars/hide_and_seek_girl.webp',
      color: Color.fromARGB(255, 32, 67, 242),
      fragments: [
        AvatarMemoryFragment(
          index: 1,
          content: '爸爸說，我們被選中參加一場超級厲害的大型冒險遊戲！只要能拿到一千分，就能獲得一台真正能飛上藍天的巨大飛船。',
        ),
        AvatarMemoryFragment(
          index: 2,
          content:
              '雖然我們搬到了一個很大很大的地下鐵房子裡，大家都穿著一模一樣的粗布條紋衣服，但爸爸說這是「參賽選手專屬隊服」，特別帥氣。',
        ),
        AvatarMemoryFragment(
          index: 3,
          content:
              '每天早上六點，走廊上就會響起很響很響的蜂鳴器。爸爸總是第一個跳起來，笑嘻嘻地對我敬禮：「早安，我的小公主兼探險隊副隊長！」',
        ),
        AvatarMemoryFragment(
          index: 4,
          content:
              '房間裡住了好多好多叔叔，大家看起來都很累，也不愛笑。爸爸悄悄告訴我：「他們是在假裝嚴肅，要是隨便笑出來可是會被裁判扣分的喔！」',
        ),
        AvatarMemoryFragment(
          index: 5,
          content:
              '遊戲的第一條規則：絕對不能哭著找媽媽，也不能抱怨肚子餓。只要一哭，立刻扣五十分；如果肚子咕嚕叫卻還能微笑，就能加十分！',
        ),
        AvatarMemoryFragment(
          index: 6,
          content:
              '今天的午餐只有半塊黑黑硬硬的壓縮餅乾。爸爸把他的那份掰了一大半給我，自己咬著水杯邊緣說：「爸爸在儲備能量，等等要跑得比機器人還快。」',
        ),
        AvatarMemoryFragment(
          index: 7,
          content: '走廊上有好多穿著黑色鐵甲、端著金屬長管的叔叔走來走去。爸爸說他們是「鐵皮裁判」，專門抓那些不遵守遊戲規則偷跑的人。',
        ),
        AvatarMemoryFragment(
          index: 8,
          content:
              '有一次一個鐵皮裁判大聲吼叫，聲音像雷一樣嚇人。爸爸立刻在我耳邊小聲說：「聽，那是大灰狼在學狗叫，誰先害怕誰就輸囉！」我忍不住噗哧笑了出來。',
        ),
        AvatarMemoryFragment(
          index: 9,
          content:
              '天花板上有一顆閃著紅光的大眼睛，一直轉來轉去。爸爸說那是「計分監控器」，只要我看著它眨眼睛，它就會在後台偷偷幫我加分。',
        ),
        AvatarMemoryFragment(
          index: 10,
          content:
              '爸爸每天都要去一個叫做「重工區」的神祕關卡打怪獸。他回來時手掌上總是磨破了皮，滿身都是黑黑的機油味，但他每次都笑得很開心。',
        ),
        AvatarMemoryFragment(
          index: 11,
          content:
              '「今天爸爸搬了好多好多的鋼鐵積木！」他坐在鐵架床上，把我高高舉起，「裁判給我們隊加了整整四十分！我們離飛船越來越近了！」',
        ),
        AvatarMemoryFragment(
          index: 12,
          content:
              '隔壁床的爺爺咳得很厲害，小聲地嘆氣說我們永遠出不去了。爸爸立刻轉過頭對老爺爺做鬼臉，悄悄對我說：「爺爺是在演戲干擾我們呢，千萬別上當！」',
        ),
        AvatarMemoryFragment(
          index: 13,
          content:
              '地下沒有窗戶，不知道什麼時候是白天。但爸爸總能在枕頭底下變出一小朵用紙摺成的小花，或者一塊甜甜的小糖角，他說這是給最棒副隊長的每日獎勵。',
        ),
        AvatarMemoryFragment(
          index: 14,
          content:
              '第二條規則：躲貓貓大師。白天爸爸去工作時，我要躲在通風管下方的小木箱裡，不管外面多吵，都絕對不能出聲，誰被發現誰就出局。',
        ),
        AvatarMemoryFragment(
          index: 15,
          content: '箱子裡有點冷，偶爾有小蟲子爬過。但我緊緊抱著膝蓋，心裡默默數著數字。我是最厲害的躲貓貓冠軍，我才不會讓爸爸被扣分呢！',
        ),
        AvatarMemoryFragment(
          index: 16,
          content: '有一天，廣播突然用很冰冷的聲音念了一長串號碼。隔壁床的爺爺慢吞吞地站起來，跟著鐵皮裁判走了，再也沒有回來。',
        ),
        AvatarMemoryFragment(
          index: 17,
          content:
              '我問爸爸爺爺去哪裡了。爸爸笑著刮了刮我的鼻子說：「爺爺的分數集滿啦！他已經坐上頭等艙去陽光島度假囉，我們得加把勁趕上他！」',
        ),
        AvatarMemoryFragment(
          index: 18,
          content:
              '這裡的空氣有時候聞起來酸酸刺刺的。爸爸拿出一塊帶有花邊的乾淨舊手帕，替我圍在鼻子上：「這是隱形斗篷的一部分，戴上它，毒霧怪獸就看不見妳。」',
        ),
        AvatarMemoryFragment(
          index: 19,
          content:
              '爸爸常常在熄燈後，借著走廊透進來的微弱光線，用雙手在牆上給我比出小狗、小鳥和大象的影子。「看，動物園裡的朋友們也來給我們加油了。」',
        ),
        AvatarMemoryFragment(
          index: 20,
          content:
              '偶爾我會看見爸爸偷偷揉著腿，他的步履越來越沉重，臉頰也越來越凹陷。但他只要一轉過身看著我，腰桿立刻挺得直直的，像個威風的騎士。',
        ),
        AvatarMemoryFragment(
          index: 21,
          content:
              '「現在積分是多少了，爸爸？」我抱著他的脖子問。「九百二十分！」他得意地揚起眉毛，「只要完成最後一次終極考驗，第一名就是我們的！」',
        ),
        AvatarMemoryFragment(
          index: 22,
          content: '那幾天，避難所裡的氣氛變得好奇怪。鐵皮裁判們走得特別匆忙，廣播裡經常發出刺耳的雜音，走廊深處還時不時傳來很大的悶響。',
        ),
        AvatarMemoryFragment(
          index: 23,
          content:
              '有叔叔在黑暗中偷偷哭泣，說資源不足了，要被集體處理掉了。爸爸立刻捂住我的耳朵，笑著大喊：「哇！聽起來決賽圈的背景音樂越來越刺激了！」',
        ),
        AvatarMemoryFragment(
          index: 24,
          content: '那天深夜，警報聲瘋狂地響了起來，紅色的旋轉警示燈把走廊照得像是一條著火的隧道。人群在混亂地尖叫、奔跑。',
        ),
        AvatarMemoryFragment(
          index: 25,
          content:
              '爸爸一把將我抱了起來，敏捷地穿過那些混亂的人群。他的心跳跳得好快好快，撞擊著我的胸口，但他依然用最溫柔的聲音對我說：「決賽開始了，小寶貝。」',
        ),
        AvatarMemoryFragment(
          index: 26,
          content: '他把我帶到了一間堆滿廢棄金屬桶的窄小儲藏間，把我推進一個大鐵櫃裡。「聽著，這是最後一道關卡，也是最重要的一關。」',
        ),
        AvatarMemoryFragment(
          index: 27,
          content:
              '「絕對、絕對不能出來，」爸爸看著我的眼睛，雙手捧著我的臉頰，他的眼眶好像有點紅，但嘴角掛著燦爛的笑容，「直到外面完全安靜下來為止。」',
        ),
        AvatarMemoryFragment(
          index: 28,
          content:
              '「只要妳待在裡面不被抓到，我們就能拿到最後的八十分！我們就能贏得整場比賽，拿到大飛船！答應爸爸，好嗎？」我認真地點了點頭。',
        ),
        AvatarMemoryFragment(
          index: 29,
          content:
              '爸爸把櫃門拉上一條小縫，轉身準備走出去。忽然他又停下腳步，回頭朝我眨了眨眼睛，做了一個滑稽的鬼臉，像平常那樣對我行了個騎士禮。',
        ),
        AvatarMemoryFragment(
          index: 30,
          content:
              '透過鐵櫃的小縫隙，我看到兩個穿著重型裝甲的鐵皮裁判抓住了爸爸。爸爸沒有反抗，只是昂著頭，踏著特別誇張、像小丑一樣滑稽的企鵝步。',
        ),
        AvatarMemoryFragment(
          index: 31,
          content: '他在路過我的鐵櫃時，還偷偷朝著這條縫隙揚了揚眉毛。他在用眼神告訴我：看，爸爸把裁判引開了，妳要拿冠軍了。',
        ),
        AvatarMemoryFragment(
          index: 32,
          content: '他們把爸爸押進了走廊盡頭那扇厚厚的大鐵門後面。門關上的時候，發出了一聲沉悶的巨響。接著，是一聲很小很小的脆響。',
        ),
        AvatarMemoryFragment(
          index: 33,
          content: '我乖乖地待在櫃子裡。外面好吵，有機器崩塌的聲音，有奔跑的腳步聲，還有很多很多人說著聽不懂的話。但我一動也沒有動。',
        ),
        AvatarMemoryFragment(
          index: 34,
          content: '不知道過了多久，喧鬧聲漸漸消失了。那些沉重的腳步聲走遠了，警報器熄滅了，連走廊上的紅光也變成了完全的黑暗。',
        ),
        AvatarMemoryFragment(
          index: 35,
          content: '四周變得好安靜，安靜得只能聽見我自己的呼吸聲。我知道，遊戲結束了。所有的參賽者都退場了，最後留下來的人是我。',
        ),
        AvatarMemoryFragment(
          index: 36,
          content:
              '我輕輕推開鐵櫃的門。外面一個人也沒有，地上的鐵皮、紙屑散落得到處都是，走廊盡頭原本緊閉的一道大閘門，竟然破天荒地開了一條縫。',
        ),
        AvatarMemoryFragment(
          index: 37,
          content: '有很奇怪的光從門縫外面照進來，不是日光燈那種慘白的顏色，而是一種暖烘烘的、像烤麵包一樣的金黃色。',
        ),
        AvatarMemoryFragment(
          index: 38,
          content: '我拍了拍粗布條紋長裙上的灰塵，心裡充滿了興奮與期待：「爸爸？你在哪裡？我贏了喔！一千分我拿到了！」但是沒有人回答我。',
        ),
        AvatarMemoryFragment(
          index: 39,
          content:
              '「哼，一定是躲在哪裡想跳出來嚇我一跳。」我背著手，邁著輕快的腳步，順著那道金黃色的光芒，一步步朝著未知的避難所出口走去。',
        ),
        AvatarMemoryFragment(
          index: 40,
          content:
              '推開那道沉重的金屬閘門，迎面而來的不是刺鼻的機油味，而是一股甜甜的、帶著泥土芬芳的微風。微風輕輕拂過我的頭髮，好舒服啊。',
        ),
        AvatarMemoryFragment(
          index: 41,
          content:
              '我抬起頭，看見了一片無邊無際的蔚藍。那是一整片乾淨的天空，沒有天花板，也沒有紅色的監控眼，雲朵像棉花糖一樣在上面飄著。',
        ),
        AvatarMemoryFragment(
          index: 42,
          content: '視線的盡頭，不是冰冷的鋼鐵管線，而是一片漫山遍野、一望無際盛開的紅色花海。紅得那麼熱烈，那麼美麗，在風中輕輕搖曳。',
        ),
        AvatarMemoryFragment(
          index: 43,
          content: '那是爸爸以前在童話書裡指給我看過的「銀蓮花」。他說，這是代表著等待與希望的奇蹟之花。沒想到地表上真的有這麼美的地方！',
        ),
        AvatarMemoryFragment(
          index: 44,
          content: '我興奮地在柔軟的草地上奔跑起來，彎下腰，摘下了一整束紅艷艷的銀蓮花，小心翼翼地抱在懷裡。花瓣擦過我的臉頰，軟軟的。',
        ),
        AvatarMemoryFragment(
          index: 45,
          content: '身上的粗布裙擺在風中翻飛，像極了猶太童話裡走出的小姑娘。我抱著花束站在花海中央，陽光灑在我身上，溫暖得讓人想打滾。',
        ),
        AvatarMemoryFragment(
          index: 46,
          content: '「我們贏了！爸爸！你看見了嗎？我們真的贏了大獎！」我對著遼闊的原野大聲呼喊，聲音清脆得像銀鈴一樣在山谷間迴盪。',
        ),
        AvatarMemoryFragment(
          index: 47,
          content:
              '雖然爸爸現在還沒出現，但我一點也不害怕。我知道的，這肯定是超級大獎頒獎典禮前的最後一個小驚喜，他總是喜歡這樣逗我開心。',
        ),
        AvatarMemoryFragment(
          index: 48,
          content:
              '說不定下一秒，他就會開著那台巨大的銀色飛船，從那片白雲後面呼嘯著衝出來，笑嘻嘻地對我喊：「嘿！恭喜妳，最棒的小探險家！」',
        ),
        AvatarMemoryFragment(
          index: 49,
          content:
              '我站在燦爛的花海裡，緊緊抱著那一束火紅的銀蓮花，笑得無比甜美、無比燦爛。我相信著，那一天的生活，真的如同童話般美麗而愜意。',
        ),
        AvatarMemoryFragment(
          index: 50,
          content:
              '[中央 AI 巴力觀測日誌] 運算結論：避難所編號 74 號人口已完全清洗。然而，系統在其終端資料中，檢測到一組名為「童話與謊言」的非理性正向情緒數據。這不是欺騙……這是人類在深淵之中，為所愛之人構築的最高壁壘。',
        ),
      ],
    ),
  };

  static AvatarInfoDef get(String id) {
    return avatars[id] ??
        AvatarInfoDef(
          id: id,
          nameZh: '未命名觀測體',
          nameEn: 'Unknown Mirage',
          description: '未知',
          imagePath: 'assets/img/avatars/unknown.png',
          color: Colors.grey,
          fragments: List.generate(
            50,
            (i) => AvatarMemoryFragment(
              index: i + 1,
              content: '[系統白噪音] 檢測到此區塊的舊世界記憶已被嚴重格式化，數據不可考。',
            ),
          ),
        );
  }
}
