class CafeTopicPrompt {
  final String id;
  final String question;

  const CafeTopicPrompt({required this.id, required this.question});
}

class CafeTopicCards {
  CafeTopicCards._();

  static const List<CafeTopicPrompt> prompts = [
    CafeTopicPrompt(id: 'quiet_corner', question: '如果能選一個角落休息，你會選窗邊還是靠牆的位置？'),
    CafeTopicPrompt(id: 'today_weather', question: '哪一種天氣最適合讓你慢下來？'),
    CafeTopicPrompt(id: 'small_sound', question: '今天如果能收藏一種聲音，你想留下什麼聲音？'),
    CafeTopicPrompt(id: 'warm_drink', question: '想放空的時候，你偏好溫熱飲品還是冰涼飲品？'),
    CafeTopicPrompt(id: 'old_world_item', question: '如果能留下舊世界的一件日常小物，你會選什麼？'),
    CafeTopicPrompt(id: 'soft_light', question: '清晨的微光和深夜的燈火，你比較喜歡哪一個？'),
    CafeTopicPrompt(id: 'short_walk', question: '散步時，你比較常留意天空、建築，還是路邊的小東西？'),
    CafeTopicPrompt(id: 'simple_food', question: '有哪一道簡單的食物，總能讓你覺得安心？'),
    CafeTopicPrompt(id: 'free_hour', question: '突然多出一小時自由時間，你最想拿來做什麼？'),
    CafeTopicPrompt(id: 'tiny_skill', question: '如果明天醒來多會一項小技能，你希望是什麼？'),
    CafeTopicPrompt(
      id: 'book_or_music',
      question: '安靜待著時，你會選一本書、一段音樂，還是完全沒有聲音？',
    ),
    CafeTopicPrompt(id: 'season_color', question: '你覺得哪一種顏色最像現在的季節？'),
    CafeTopicPrompt(
      id: 'gentle_machine',
      question: '如果避難所有一台貼心機器，你希望它幫忙做什麼小事？',
    ),
    CafeTopicPrompt(id: 'window_view', question: '房間的窗外只能保留一種風景，你想看見什麼？'),
    CafeTopicPrompt(id: 'slow_hobby', question: '有哪一件事即使做得很慢，你也會覺得很享受？'),
    CafeTopicPrompt(id: 'morning_evening', question: '一天之中，你最喜歡哪一段安靜的時間？'),
    CafeTopicPrompt(id: 'travel_companion', question: '短途旅行時，你最想帶上的一件非必需品是什麼？'),
    CafeTopicPrompt(id: 'cafe_seat', question: '來到陌生咖啡廳，你通常先看座位、菜單，還是店內擺設？'),
    CafeTopicPrompt(id: 'comfort_scent', question: '有沒有一種氣味，會讓你自然地放鬆下來？'),
    CafeTopicPrompt(id: 'found_object', question: '在廢墟裡找到一個完好的盒子，你希望裡面裝著什麼？'),
    CafeTopicPrompt(id: 'one_plant', question: '如果桌邊只能種一種植物，你會選哪一種？'),
    CafeTopicPrompt(id: 'cloud_shape', question: '看見形狀特別的雲時，你會停下來多看一會兒嗎？'),
    CafeTopicPrompt(id: 'kind_message', question: '今天若能收到一句簡短訊息，你希望它帶來哪種感覺？'),
    CafeTopicPrompt(id: 'tomorrow_plan', question: '明天只安排一件輕鬆的小事，你會選什麼？'),
  ];

  static CafeTopicPrompt forRound({
    required int sessionSeed,
    required int sequence,
  }) {
    final base = sessionSeed % prompts.length;
    final normalizedBase = base < 0 ? base + prompts.length : base;
    // 5 與 24 互質，因此同一段雙人入座期間，24 題內不會重複。
    final index = (normalizedBase + sequence * 5) % prompts.length;
    return prompts[index];
  }
}
