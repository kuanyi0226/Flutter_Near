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
      nameZh: '高中前鋒隊長',
      nameEn: 'High School Forward Captain',
      description:
          '在殘酷的寒冬與黑暗降臨前，總有一團火，曾燒得比太陽還要耀眼。\n這位 17 歲的高中籃球隊長，在賽場上是擁有絕對制空權的天才前鋒。對他而言，橘色皮革的觸感是溫度的具象化，球鞋摩擦實木地板的尖銳聲則是整座球場的心跳。面對人生最後一場校際聯賽，他帶著膝蓋舊傷，與隊友手疊著手，誓言燃燒殆盡也絕不低頭。\n這是一個關於青春、微汗、速度與不屈意志的故事。當終場哨音尚未響起，前鋒的職責就是撕裂防線，不斷向前——只要球還在跳動，奔跑的少年就永遠活在熱血的黃金時代。',
      imagePath: 'assets/img/avatars/basketball_boy.png',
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
              '籃球明明是溫熱的，為什麼我的指尖卻冷得發紫？隊友傳球的力道越來越輕，像是一具具快要耗盡發條的木偶。我必須更大聲地呼喊，才能喚醒他們。',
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
          content:
              '球館的大門被厚重的鉛板焊死了。我們出不去，風暴也進不來。但寒冷是從地底滲透出來的。我們在封閉的牢籠裡打著一場沒有對手的全場緊迫盯人。',
        ),
        AvatarMemoryFragment(
          index: 32,
          content:
              '「計分板……不，生存人數：104。請……請再投進一顆三分球吧，隊長。我的手快要按不到麥克風了。」播報員的聲音微弱得像是一聲嘆息。',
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
              '整個世界只剩下我和手裡的籃球。我緩慢地運球，每一步都在對抗將肌肉凍結的絕對零度。我要跳起來，我要完成這最後一次的灌籃。',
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
