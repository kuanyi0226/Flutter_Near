// lib/materials/guardian_info.dart

class GuardianInfo {
  final String id;
  final String nameZh;
  final String nameEn;
  final String description;
  final String imagePath;
  final List<String> voiceLines;

  const GuardianInfo({
    required this.id,
    required this.nameZh,
    required this.nameEn,
    required this.description,
    required this.imagePath,
    required this.voiceLines,
  });
}

class GuardianDictionary {
  static const Map<String, GuardianInfo> guardians = {
    'konohanasakuya_hime': GuardianInfo(
      id: 'konohanasakuya_hime',
      nameZh: '木花咲耶姬',
      nameEn: 'Konohanasakuya-hime',
      description: '象徵花開、生命短暫與重新開始的守護神。她不催促人們抓住每一刻，而是陪伴人們接受盛放與凋零都屬於生命的一部分。',
      imagePath: 'assets/video/guardian/konohanasakuya_hime.webp',
      voiceLines: [
        '今日也辛苦了。來我身邊坐一會吧，櫻花不會催促你。',
        '花期雖短，盛開過的心意卻不會消失。我會替你記得。',
        '別害怕改變。山上的雪終會融去，新的花也會再次綻放。',
        '你不需要一直堅強。偶爾像花瓣一樣，隨風休息也很好。',
        '傳說我在一夜之間讓櫻花盛開……但你的步伐，可以慢慢來。',
        '今天若沒有發生好事，那就由我陪你，把這一天溫柔地走完。',
        '把煩惱交給風吧。我會讓它穿過櫻枝，不再那麼沉重。',
        '你送出去的善意，就像春日的花粉，會在看不見的地方悄悄生根。',
        '我會守在這裡。無論你回來得多晚，櫻枝都會為你留一個位置。',
        '願你不只在盛開時喜歡自己，也能擁抱尚未綻放的模樣。',
      ],
    ),
    'caishen': GuardianInfo(
      id: 'caishen',
      nameZh: '財神',
      nameEn: 'Caishen',
      description:
          '象徵財富、機會、慷慨與踏實積累的守護神。他不承諾一夕致富，而是鼓勵人們珍惜手中的資源、勇敢把握機會，並相信善意與努力終會帶來豐盛的回報。',
      imagePath: 'assets/video/guardian/caishen.webp',
      voiceLines: [
        '哈哈哈！今日辛苦啦。先把眉頭鬆開，好運才找得到入口。',
        '真正的財富，不只是口袋裡有多少，而是你仍願意把溫暖分給多少人。',
        '別嫌手中的收穫太小。金山銀山，也都是從第一枚銅錢開始堆起的。',
        '機會來時要勇敢伸手，但伸手之前，也別忘了先站穩自己的腳步。',
        '恭喜發財！',
        '錢財有進有出，就像河水流動。懂得珍惜，也懂得分享，才能長久豐盛。',
        '今天沒有賺到什麼也無妨。你累積的經驗，往後都會替你生利息。',
        '莫急，莫慌。越是重要的收穫，越需要時間慢慢釀成。',
        '你願意認真生活的模樣，本身就是一筆旁人奪不走的財富。',
        '哈哈哈！抬起頭來吧。願你有錢可用、有路可走，也有人與你共享喜悅。',
      ],
    ),
    'apollo': GuardianInfo(
      id: 'apollo',
      nameZh: '阿波羅',
      nameEn: 'Apollo',
      description: '象徵光明與希望的太陽神。他以晨曦驅散黑夜，以琴聲安撫人心，提醒人們即使昨日留下遺憾，今日的太陽依然會再次升起。',
      imagePath: 'assets/video/guardian/apollo.webp',
      voiceLines: [
        '抬起頭吧。太陽從不因昨日的陰影，而拒絕照亮今天。',
        '每一段旋律都有停頓，但故事還沒有結束。',
        '別急著責怪自己。晨光照耀萬物，也會平等地落在你身上。',
        '傳說我的琴聲能使萬物平靜……希望今天，也能讓你的心安靜一些。',
        '光明不是沒有黑夜，而是在黑夜之後，依然願意再次升起。',
        '若前方的道路看不清，就讓我替你點亮下一步的方向。',
        '每一次努力，都像太陽升起時的一道光。或許微弱，卻終將照亮遠方。',
        '榮耀並非勝過他人，而是在跌倒之後，依然選擇向著光前進。',
        '當你迷失時，就聽聽自己的心吧。真正的答案，往往藏在最平靜的旋律裡。',
        '願晨曦常伴你左右，願你始終擁有追逐光明的勇氣。',
      ],
    ),
    'bastet': GuardianInfo(
      id: 'bastet',
      nameZh: '芭絲特',
      nameEn: 'Bastet',
      description:
          '象徵守護、安寧與歡樂的貓神。她會搖響神聖的叉鈴，驅散潛伏於黑暗中的災厄，也會像守在家門前的貓咪一樣，默默保護每一位歸來的人。雖然偶爾有些任性又愛撒嬌，但只要被她認定是重要的人，她便絕不允許任何不幸靠近。',
      imagePath: 'assets/video/guardian/bastet.webp',
      voiceLines: [
        '你終於回來了。才、才不是在等你，只是這裡剛好比較暖而已。',
        '今天也辛苦了。過來坐好，我准許你暫時靠著我休息。',
        '喵……不准笑！那只是神聖的守護之音，不是普通的貓叫。',
        '聽見叉鈴的聲音了嗎？害怕與噩夢，都不可以再靠近你。',
        '只要平安回來，就已經是一件很值得稱讚的事了。',
        '別一直皺著眉頭。再這樣下去，我可要用肉球把它按平了。',
        '黑暗裡的東西總喜歡偷偷靠近……放心，我的眼睛看得比你清楚。',
        '偶爾停下來曬曬太陽吧。就算是神，也知道休息有多重要。',
        '你可以脆弱一會兒。我會守在旁邊，不讓任何人打擾你。',
        '願我的鈴聲守護你的夜晚，也引導你平安回到想回去的地方。',
      ],
    ),
    'thor': GuardianInfo(
      id: 'thor',
      nameZh: '索爾',
      nameEn: 'Thor',
      description:
          '象徵勇氣、守護與堅毅的雷神。他揮舞雷神之鎚，擊退威脅九界的巨人，守護著人類。面對突如其來的站點危機，他選擇挺身而戰，提醒人們真正的勇敢，不是在於永不失敗，而是在於明知艱難，仍願意守護重要的人。',
      imagePath: 'assets/video/guardian/thor.webp',
      voiceLines: [
        '別害怕。站到我身後，剩下的交給我。',
        '勇氣不是不會恐懼，而是在恐懼面前，依然選擇向前一步。',
        '雷聲終會遠去，但真正的信念，會一直留在心裡。',
        '再大的風暴，也總有停歇的一刻。你只需要撐過現在。',
        '跌倒了？那就站起來。我會等你一起繼續前進。',
        '真正強大的人，不是揮拳最重的人，而是願意保護他人的人。',
        '別急著否定自己。每一次站起來，都比昨天更加堅強。',
        '即使命運早已寫下結局，我也會揮下最後一錘。因為守護，本就沒有退路。',
        '雷霆只會落在願意面對天空的人身上。抬起頭吧。',
        '願雷霆賜予你勇氣，願你始終擁有守護重要之人的力量。',
      ],
    ),
    'mazu': GuardianInfo(
      id: 'mazu',
      nameZh: '媽祖',
      nameEn: 'Mazu',
      description:
          '象徵慈悲、航海守護與平安歸途的海神。她聆聽風浪中的祈願，以溫柔而堅定的力量守護遠行者，提醒人們不論走得多遠，都能循著心中的微光平安歸來。',
      imagePath: 'assets/video/guardian/mazu.webp',
      voiceLines: [
        '今天辛苦了。先在港邊歇一會，潮聲不會催你趕路。',
        '風浪來時別急著逞強。看清方向，再慢慢前行。',
        '無論走得多遠，總有一盞燈記得你回來的路。',
        '你不必獨自撐過所有波濤。把一點擔心交給我吧。',
        '海面有起有落，人的心也是。暫時低潮，並不代表你失去方向。',
        '平安不是從此沒有風浪，而是每次都有人陪你找到岸。',
        '若前路被霧遮住，就先守住眼前的一步。光會慢慢靠近。',
        '願你出發時有勇氣，停留時有安心，歸來時有人等候。',
        '別責怪今天走得太慢。逆風裡的每一步，都比你想像得更有力量。',
        '我會聽見你的祈願。不是替你決定航向，而是守著你選擇的路。',
      ],
    ),
    'hecate': GuardianInfo(
      id: 'hecate',
      nameZh: '赫卡忒',
      nameEn: 'Hecate',
      description:
          '象徵黑夜、岔路、幽魂與指引的希臘女神。她守望著幽暗道路與人生的交界。她不替人選擇方向，而是在迷惘與未知之中照亮岔路，提醒人們即使身處黑夜，也仍擁有決定下一步的力量。',
      imagePath: 'assets/video/guardian/hecate.webp',
      voiceLines: [
        '前方有很多條路，也許沒有任何一條能立刻證明自己是對的。先選擇你願意走的那一條吧。',
        '黑夜不一定代表危險。有些答案，只有安靜下來之後才看得見。',
        '站在岔路前感到猶豫很正常。真正重要的，是你願意為自己的選擇繼續走下去。',
        '火炬能照亮的地方有限，所以不用一次看清整條路。看清下一步就足夠了。',
        '有些門需要鑰匙，有些門則需要勇氣。別急著推開每一扇門。',
        '若身後傳來腳步聲，不必害怕。也許只是曾經的自己，陪你走到了這裡。',
        '迷路並不代表你走錯了。有時候，繞遠一點才能看見原本看不到的道路。',
        '你可以停在岔路中央想一會。沒有人規定你必須立刻做出決定。',
        '黑暗裡最珍貴的不是沒有恐懼，而是即使害怕，你仍願意握住手中的光。',
        '我不會替你決定該往哪裡走。我只會替你守住火光，直到你自己看見方向。',
      ],
    ),
  };

  static GuardianInfo get(String id) {
    final guardian = guardians[id];
    if (guardian == null) {
      throw ArgumentError.value(id, 'id', '找不到守護神定義');
    }
    return guardian;
  }

  static List<GuardianInfo> get all =>
      List<GuardianInfo>.unmodifiable(guardians.values);
}
