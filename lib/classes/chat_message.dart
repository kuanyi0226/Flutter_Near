import 'package:cloud_firestore/cloud_firestore.dart';

/// Model for a chat message stored in Firestore.
class ChatMessage {
  static const String textType = 'text';
  static const String guardianBlessingType = 'guardian_blessing';
  static const String collectableType = 'collectable';
  static const String feastType = 'feast';
  static const String weatherType = 'weather';
  static const String diaryShareType = 'diary_share';
  static const String rvInvitationType = 'rv_invitation';
  static const String halloweenTrickOrTreatType = 'halloween_trick_or_treat';
  static const List<String> rvInvitationOptions = <String>[
    '來人呀！幫我的植物澆水',
    '來我的房車聽歌吧！',
    '我的房車有新的裝潢',
  ];

  final String messageId;
  final String messageType;
  final String text;
  final String senderId;
  final String senderName;
  final String? senderImgUrl;
  final DateTime sentTime;
  final String? senderTitle;
  final String? senderAvatar;
  final String? senderBadge;

  /// 房車邀請的固定附言；null 代表「無」。
  final String? rvInvitationText;

  /// 萬聖訊息中，各玩家對此訊息的回應。key 是 responder uid，value 是
  /// `give` 或 `trick`。保留舊版單一回應欄位以相容活動更新前的訊息。
  final Map<String, String> halloweenResponses;
  final String? halloweenResponseType;
  final String? halloweenResponderUid;

  /// Guardian blessing fields. Null for normal chat messages.
  final String? guardianId;
  final String? tokenItemId;
  final String? blessingText;
  final String? claimedBy;

  /// 收藏品與星釀宴會共用的收藏品 key，例如 [collectable]brew_xxx。
  final String? collectableKey;

  /// 保留展示當下的 artifact 快照；即使之後舉行宴會刪除 artifact，舊訊息仍可顯示。
  final Map<String, dynamic>? collectableData;
  final DateTime? feastEndsAt;
  final List<String> cheeredBy;
  final int cheerCount;

  /// Structured CWA snapshot used only by weather messages.
  final WeatherMessageData? weatherData;

  const ChatMessage({
    this.messageId = '',
    this.messageType = textType,
    required this.text,
    required this.senderId,
    required this.senderName,
    this.senderImgUrl,
    required this.sentTime,
    this.senderTitle,
    this.senderAvatar,
    this.senderBadge,
    this.rvInvitationText,
    this.halloweenResponses = const <String, String>{},
    this.halloweenResponseType,
    this.halloweenResponderUid,
    this.guardianId,
    this.tokenItemId,
    this.blessingText,
    this.claimedBy,
    this.collectableKey,
    this.collectableData,
    this.feastEndsAt,
    this.cheeredBy = const <String>[],
    this.cheerCount = 0,
    this.weatherData,
  });

  bool get isGuardianBlessing => messageType == guardianBlessingType;

  bool get isCollectable => messageType == collectableType;

  bool get isFeast => messageType == feastType;

  bool get isWeather => messageType == weatherType && weatherData != null;

  bool get isDiaryShare => messageType == diaryShareType;

  bool get isRVInvitation => messageType == rvInvitationType;

  bool get isHalloweenTrickOrTreat => messageType == halloweenTrickOrTreatType;

  bool hasHalloweenResponseFor(String? uid) {
    if (uid == null || uid.isEmpty) return false;
    if (halloweenResponses.containsKey(uid)) return true;
    return halloweenResponderUid == uid && halloweenResponseType != null;
  }

  bool get isClaimed => claimedBy != null && claimedBy!.isNotEmpty;

  bool isClaimedBy(String? uid) =>
      uid != null && uid.isNotEmpty && claimedBy == uid;

  bool isCheeredBy(String? uid) =>
      uid != null && uid.isNotEmpty && cheeredBy.contains(uid);

  factory ChatMessage.fromJson(
    Map<String, dynamic> json, {
    String messageId = '',
  }) {
    final rawSentTime = json['sentTime'];
    final sentTime = rawSentTime is Timestamp
        ? rawSentTime.toDate()
        : DateTime.now();

    final rawClaimedBy = json['claimedBy'];
    final claimedBy = rawClaimedBy is String && rawClaimedBy.isNotEmpty
        ? rawClaimedBy
        : null;

    final rawFeastEndsAt = json['feastEndsAt'];
    final feastEndsAt = rawFeastEndsAt is Timestamp
        ? rawFeastEndsAt.toDate()
        : rawFeastEndsAt is String
        ? DateTime.tryParse(rawFeastEndsAt)?.toLocal()
        : null;

    final rawCheeredBy = json['cheeredBy'];
    final cheeredBy = rawCheeredBy is List
        ? rawCheeredBy.whereType<String>().toList(growable: false)
        : const <String>[];
    final rawCollectableData = json['collectableData'];
    final collectableData = rawCollectableData is Map
        ? Map<String, dynamic>.from(rawCollectableData)
        : null;
    final rawWeatherData = json['weatherData'];
    final weatherData = rawWeatherData is Map
        ? WeatherMessageData.tryParse(Map<String, dynamic>.from(rawWeatherData))
        : null;
    final rawRVInvitationText = json['rvInvitationText'];
    final rvInvitationText =
        rawRVInvitationText is String &&
            rvInvitationOptions.contains(rawRVInvitationText)
        ? rawRVInvitationText
        : null;
    final rawHalloweenResponse = json['halloweenResponse'];
    final halloweenResponse = rawHalloweenResponse is Map
        ? Map<String, dynamic>.from(rawHalloweenResponse)
        : const <String, dynamic>{};
    final rawHalloweenResponses = json['halloweenResponses'];
    final halloweenResponses = <String, String>{};
    if (rawHalloweenResponses is Map) {
      rawHalloweenResponses.forEach((key, value) {
        if (key is! String) return;
        final rawType = value is Map ? value['type'] : value;
        if (rawType == 'give' || rawType == 'trick') {
          halloweenResponses[key] = rawType as String;
        }
      });
    }
    final legacyResponderUid = halloweenResponse['responderUid'];
    final legacyResponseType = halloweenResponse['type'];
    if (legacyResponderUid is String &&
        legacyResponseType is String &&
        (legacyResponseType == 'give' || legacyResponseType == 'trick')) {
      halloweenResponses.putIfAbsent(
        legacyResponderUid,
        () => legacyResponseType,
      );
    }

    return ChatMessage(
      messageId: messageId,
      messageType: json['messageType'] as String? ?? textType,
      text: json['text'] as String? ?? '',
      senderId: json['senderId'] as String? ?? '',
      senderName: json['senderName'] as String? ?? '',
      senderImgUrl: json['senderImgUrl'] as String?,
      sentTime: sentTime,
      senderTitle: json['senderTitle'] as String?,
      senderAvatar: json['senderAvatar'] as String?,
      senderBadge: json['senderBadge'] as String?,
      rvInvitationText: rvInvitationText,
      halloweenResponses: Map<String, String>.unmodifiable(halloweenResponses),
      halloweenResponseType: halloweenResponse['type'] as String?,
      halloweenResponderUid: halloweenResponse['responderUid'] as String?,
      guardianId: json['guardianId'] as String?,
      tokenItemId: json['tokenItemId'] as String?,
      blessingText: json['blessingText'] as String?,
      claimedBy: claimedBy,
      collectableKey: json['collectableKey'] as String?,
      collectableData: collectableData,
      feastEndsAt: feastEndsAt,
      cheeredBy: cheeredBy,
      cheerCount: (json['cheerCount'] as num?)?.toInt() ?? cheeredBy.length,
      weatherData: weatherData,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'messageType': messageType,
      'text': text,
      'senderId': senderId,
      'senderName': senderName,
      'senderImgUrl': senderImgUrl,
      'sentTime': Timestamp.fromDate(sentTime),
      'senderTitle': senderTitle,
      'senderAvatar': senderAvatar,
      'senderBadge': senderBadge,
      if (guardianId != null) 'guardianId': guardianId,
      if (tokenItemId != null) 'tokenItemId': tokenItemId,
      if (blessingText != null) 'blessingText': blessingText,
      if (isGuardianBlessing) 'claimedBy': claimedBy,
      if (collectableKey != null) 'collectableKey': collectableKey,
      if (collectableData != null) 'collectableData': collectableData,
      if (feastEndsAt != null) 'feastEndsAt': Timestamp.fromDate(feastEndsAt!),
      if (weatherData != null) 'weatherData': weatherData!.toMap(),
      if (isRVInvitation &&
          rvInvitationText != null &&
          rvInvitationOptions.contains(rvInvitationText))
        'rvInvitationText': rvInvitationText,
    };
  }
}

class WeatherMessageData {
  final double? currentTemperatureC;
  final String currentCondition;
  final String currentDescription;
  final bool isDaytime;
  final List<WeatherHourlyForecast> hourly;
  final List<WeatherInsight> insights;

  const WeatherMessageData({
    required this.currentTemperatureC,
    required this.currentCondition,
    required this.currentDescription,
    required this.isDaytime,
    required this.hourly,
    required this.insights,
  });

  static WeatherMessageData? tryParse(Map<String, dynamic> raw) {
    final currentTemperature = raw['currentTemperatureC'];
    final rawHourly = raw['hourly'];
    final rawInsights = raw['insights'];
    final hourly = rawHourly is List
        ? rawHourly
              .whereType<Map>()
              .map(
                (item) => WeatherHourlyForecast.tryParse(
                  Map<String, dynamic>.from(item),
                ),
              )
              .whereType<WeatherHourlyForecast>()
              .take(5)
              .toList(growable: false)
        : const <WeatherHourlyForecast>[];
    final insights = rawInsights is List
        ? rawInsights
              .whereType<Map>()
              .map(
                (item) =>
                    WeatherInsight.tryParse(Map<String, dynamic>.from(item)),
              )
              .whereType<WeatherInsight>()
              .take(3)
              .toList(growable: false)
        : const <WeatherInsight>[];
    final temperature = currentTemperature is num
        ? currentTemperature.toDouble()
        : null;
    final condition = raw['currentCondition']?.toString() ?? 'unknown';
    final description = raw['currentDescription']?.toString() ?? '';
    if (temperature == null && hourly.isEmpty && insights.isEmpty) return null;
    return WeatherMessageData(
      currentTemperatureC: temperature,
      currentCondition: condition,
      currentDescription: description,
      isDaytime: raw['isDaytime'] == true,
      hourly: hourly,
      insights: insights,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'currentTemperatureC': currentTemperatureC,
    'currentCondition': currentCondition,
    'currentDescription': currentDescription,
    'isDaytime': isDaytime,
    'hourly': hourly.map((item) => item.toMap()).toList(growable: false),
    'insights': insights.map((item) => item.toMap()).toList(growable: false),
  };
}

class WeatherHourlyForecast {
  final DateTime at;
  final double? temperatureC;
  final String condition;
  final String description;
  final double? rainProbability;
  final bool isDaytime;

  const WeatherHourlyForecast({
    required this.at,
    required this.temperatureC,
    required this.condition,
    required this.description,
    required this.rainProbability,
    required this.isDaytime,
  });

  static WeatherHourlyForecast? tryParse(Map<String, dynamic> raw) {
    final rawAt = raw['at'];
    final at = rawAt is Timestamp
        ? rawAt.toDate()
        : rawAt is DateTime
        ? rawAt
        : rawAt is String
        ? DateTime.tryParse(rawAt)
        : null;
    if (at == null) return null;
    final rawTemperature = raw['temperatureC'];
    final rawRainProbability = raw['rainProbability'];
    return WeatherHourlyForecast(
      at: at,
      temperatureC: rawTemperature is num ? rawTemperature.toDouble() : null,
      condition: raw['condition']?.toString() ?? 'unknown',
      description: raw['description']?.toString() ?? '',
      rainProbability: rawRainProbability is num
          ? rawRainProbability.toDouble()
          : null,
      isDaytime: raw['isDaytime'] == true,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'at': Timestamp.fromDate(at),
    'temperatureC': temperatureC,
    'condition': condition,
    'description': description,
    'rainProbability': rainProbability,
    'isDaytime': isDaytime,
  };
}

class WeatherInsight {
  final String category;
  final String text;

  const WeatherInsight({required this.category, required this.text});

  static WeatherInsight? tryParse(Map<String, dynamic> raw) {
    final category = raw['category']?.toString() ?? '';
    final text = raw['text']?.toString() ?? '';
    if (category.isEmpty || text.isEmpty) return null;
    return WeatherInsight(category: category, text: text);
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'category': category,
    'text': text,
  };
}

/// Mutable state of the single feast currently associated with a station.
///
/// The feast message remains an immutable event record. Live countdown,
/// cheer count, and per-user cheer state are stored in
/// `station_status/status.chat_room_feast` instead.
class ChatRoomFeastStatus {
  final String messageId;
  final String senderId;
  final String senderName;
  final String? collectableKey;
  final String? brewColorHex;
  final DateTime startedAt;
  final DateTime endTime;
  final int cheerCount;
  final List<String> cheeredBy;

  const ChatRoomFeastStatus({
    required this.messageId,
    required this.senderId,
    required this.senderName,
    required this.collectableKey,
    required this.brewColorHex,
    required this.startedAt,
    required this.endTime,
    required this.cheerCount,
    required this.cheeredBy,
  });

  bool get isActive => endTime.isAfter(DateTime.now());

  bool isCheeredBy(String? uid) =>
      uid != null && uid.isNotEmpty && cheeredBy.contains(uid);

  static ChatRoomFeastStatus? tryParse(Map<String, dynamic>? raw) {
    if (raw == null) return null;

    final messageId = raw['messageId']?.toString() ?? '';
    final senderId = raw['senderId']?.toString() ?? '';
    final senderName = raw['senderName']?.toString() ?? '';
    final startedAt = _parseDate(raw['startedAt']);
    final endTime = _parseDate(raw['endTime']);
    if (messageId.isEmpty || startedAt == null || endTime == null) {
      return null;
    }

    final rawCheeredBy = raw['cheeredBy'];
    final cheeredBy = rawCheeredBy is List
        ? rawCheeredBy.whereType<String>().toList(growable: false)
        : const <String>[];

    return ChatRoomFeastStatus(
      messageId: messageId,
      senderId: senderId,
      senderName: senderName,
      collectableKey: raw['collectableKey']?.toString(),
      brewColorHex: raw['brewColorHex']?.toString(),
      startedAt: startedAt,
      endTime: endTime,
      cheerCount: (raw['cheerCount'] as num?)?.toInt() ?? cheeredBy.length,
      cheeredBy: cheeredBy,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'messageId': messageId,
    'senderId': senderId,
    'senderName': senderName,
    if (collectableKey != null) 'collectableKey': collectableKey,
    if (brewColorHex != null) 'brewColorHex': brewColorHex,
    'startedAt': Timestamp.fromDate(startedAt),
    'endTime': Timestamp.fromDate(endTime),
    'cheerCount': cheerCount,
    'cheeredBy': cheeredBy,
  };

  static DateTime? _parseDate(Object? raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw)?.toLocal();
    return null;
  }
}
