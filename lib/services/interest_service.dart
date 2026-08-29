import 'dart:convert';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../materials/app_data.dart';
import 'crash_reporting_service.dart';
import 'local_database_service.dart';

DateTime? _interestDateTime(Object? raw) {
  if (raw is Timestamp) return raw.toDate();
  if (raw is DateTime) return raw;
  if (raw is num) {
    final value = raw.toInt();
    final milliseconds = value.abs() >= 100000000000 ? value : value * 1000;
    return DateTime.fromMillisecondsSinceEpoch(milliseconds);
  }
  if (raw is Map) {
    final seconds = raw['seconds'] ?? raw['_seconds'];
    final nanoseconds = raw['nanoseconds'] ?? raw['_nanoseconds'] ?? 0;
    if (seconds is num && nanoseconds is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        seconds.toInt() * 1000 + nanoseconds.toInt() ~/ 1000000,
      );
    }
  }
  return DateTime.tryParse(raw?.toString() ?? '');
}

enum MatchingFrequency { high, medium, low }

class InterestCategory {
  final String id;
  final String title;
  final bool enabled;
  final String? replacementId;

  const InterestCategory(
    this.id,
    this.title, {
    this.enabled = true,
    this.replacementId,
  });
}

class InterestOption {
  final String id;
  final String label;

  const InterestOption(this.id, this.label);
}

class InterestQuestion {
  final String id;
  final String categoryId;
  final String prompt;
  final List<InterestOption> options;
  final int revision;
  final bool enabled;

  const InterestQuestion({
    required this.id,
    required this.categoryId,
    required this.prompt,
    required this.options,
    this.revision = 1,
    this.enabled = true,
  });
}

class InterestAnswer {
  final String questionId;
  final String categoryId;
  final String optionId;
  final int revision;

  const InterestAnswer({
    required this.questionId,
    required this.categoryId,
    required this.optionId,
    this.revision = 1,
  });
}

class StationPresenceCandidate {
  final String presenceId;
  final List<String> categoryIds;
  final DateTime expiresAt;

  const StationPresenceCandidate({
    required this.presenceId,
    required this.categoryIds,
    required this.expiresAt,
  });
}

class StationTopic {
  final String topicId;
  final String prompt;
  final List<String> options;
  final Map<String, int> voteCounts;
  final List<String> categoryIds;
  final DateTime expiresAt;
  final bool hasVoted;
  final String? selectedOption;

  const StationTopic({
    required this.topicId,
    required this.prompt,
    required this.options,
    required this.voteCounts,
    required this.categoryIds,
    required this.expiresAt,
    this.hasVoted = false,
    this.selectedOption,
  });

  bool get isExpired => !expiresAt.isAfter(DateTime.now());

  factory StationTopic.fromMap(Map<String, dynamic> data) {
    final expiresAt =
        _interestDateTime(data['expiresAt']) ??
        DateTime.now().add(const Duration(hours: 1));
    final rawCounts = data['voteCounts'];
    final voteCounts = <String, int>{};
    if (rawCounts is Map) {
      for (final entry in rawCounts.entries) {
        voteCounts[entry.key.toString()] = entry.value is num
            ? (entry.value as num).toInt()
            : 0;
      }
    }
    return StationTopic(
      topicId: data['topicId']?.toString() ?? '',
      prompt: data['prompt']?.toString() ?? '今日站點話題',
      options:
          (data['options'] is List
                  ? (data['options'] as List).whereType<String>()
                  : const <String>[])
              .take(3)
              .toList(growable: false),
      voteCounts: voteCounts,
      categoryIds:
          (data['categoryIds'] is List
                  ? (data['categoryIds'] as List).whereType<String>()
                  : const <String>[])
              .take(5)
              .toList(growable: false),
      expiresAt: expiresAt,
      hasVoted: data['hasVoted'] == true,
      selectedOption: data['selectedOption']?.toString(),
    );
  }
}

class StationMatchingSnapshot {
  final int activeCount;
  final List<StationPresenceCandidate> candidates;
  final List<String> topCategoryIds;
  final StationTopic? topic;

  const StationMatchingSnapshot({
    required this.activeCount,
    required this.candidates,
    required this.topCategoryIds,
    required this.topic,
  });

  static StationMatchingSnapshot fromDocuments(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
  ) {
    final now = DateTime.now();
    final candidates = <StationPresenceCandidate>[];
    final categoryCounts = <String, int>{};
    StationTopic? topic;

    for (final document in documents) {
      final data = document.data();
      final type = data['recordType']?.toString();
      if (type == 'topic') {
        final parsed = StationTopic.fromMap(data);
        if (!parsed.isExpired) topic = parsed;
        continue;
      }
      if (type != 'presence' || data['available'] != true) continue;

      final expiresAt = _interestDateTime(data['expiresAt']) ?? now;
      if (!expiresAt.isAfter(now)) continue;

      final categoryIds =
          (data['categoryIds'] is List
                  ? (data['categoryIds'] as List).whereType<String>()
                  : const <String>[])
              .take(12)
              .toList(growable: false);
      for (final categoryId in categoryIds) {
        categoryCounts[categoryId] = (categoryCounts[categoryId] ?? 0) + 1;
      }
      candidates.add(
        StationPresenceCandidate(
          presenceId: document.id,
          categoryIds: categoryIds,
          expiresAt: expiresAt,
        ),
      );
    }

    final topCategoryIds = categoryCounts.entries.toList()
      ..sort((left, right) => right.value.compareTo(left.value));

    return StationMatchingSnapshot(
      activeCount: candidates.length,
      candidates: candidates,
      topCategoryIds: topCategoryIds
          .take(5)
          .map((entry) => entry.key)
          .toList(growable: false),
      topic: topic,
    );
  }

  factory StationMatchingSnapshot.fromSummary(Map<String, dynamic> data) {
    final now = DateTime.now();
    final topicExpiresAt =
        _interestDateTime(data['topicExpiresAt']) ??
        now.subtract(const Duration(minutes: 1));
    final rawCounts = data['topicVoteCounts'];
    final categoryCounts = <String, int>{};
    final rawCategoryCounts = data['categoryCounts'];
    if (rawCategoryCounts is Map) {
      for (final entry in rawCategoryCounts.entries) {
        if (entry.value is num) {
          categoryCounts[entry.key.toString()] = (entry.value as num).toInt();
        }
      }
    }
    final topCategories = categoryCounts.entries.toList()
      ..sort((left, right) => right.value.compareTo(left.value));
    final rawPresenceExpiries = data['presenceExpiresAt'];
    var livePresenceCount = 0;
    var parsedPresenceExpiry = false;
    if (rawPresenceExpiries is Map) {
      for (final rawPresenceExpiresAt in rawPresenceExpiries.values) {
        final presenceExpiresAt = _interestDateTime(rawPresenceExpiresAt);
        if (presenceExpiresAt != null) {
          parsedPresenceExpiry = true;
        }
        if (presenceExpiresAt != null && presenceExpiresAt.isAfter(now)) {
          livePresenceCount += 1;
        }
      }
    }
    final advertisedCount = (data['activeCount'] as num?)?.toInt() ?? 0;
    final hasTopic =
        data['topicId'] is String &&
        (data['topicId'] as String).isNotEmpty &&
        topicExpiresAt.isAfter(DateTime.now());
    return StationMatchingSnapshot(
      activeCount: parsedPresenceExpiry ? livePresenceCount : advertisedCount,
      candidates: const <StationPresenceCandidate>[],
      topCategoryIds: topCategories
          .take(5)
          .map((entry) => entry.key)
          .toList(growable: false),
      topic: hasTopic
          ? StationTopic.fromMap(<String, dynamic>{
              'topicId': data['topicId'],
              'prompt': data['topicPrompt'],
              'options': data['topicOptions'],
              'categoryIds': data['topicCategoryIds'],
              'voteCounts': rawCounts,
              'hasVoted': data['topicVotedByUser'] == true,
              'selectedOption': data['topicVotedOption'],
              'expiresAt': topicExpiresAt,
            })
          : null,
    );
  }
}

class MatchTopicPreview {
  final String questionId;
  final String optionId;
  final String relation;

  const MatchTopicPreview({
    required this.questionId,
    required this.optionId,
    required this.relation,
  });

  factory MatchTopicPreview.fromMap(Map<String, dynamic> data) {
    return MatchTopicPreview(
      questionId: data['questionId']?.toString() ?? '',
      optionId: data['optionId']?.toString() ?? '',
      relation: data['relation']?.toString() ?? 'both_answered',
    );
  }
}

class MatchResult {
  final String status;
  final String? matchId;
  final Map<String, dynamic> cardData;
  final List<String> reasonIds;
  final List<String> sharedCategoryIds;
  final List<String> commonQuestionIds;
  final List<MatchTopicPreview> topicPreviews;
  final String? role;
  final DateTime? expiresAt;

  const MatchResult({
    required this.status,
    this.matchId,
    this.cardData = const <String, dynamic>{},
    this.reasonIds = const <String>[],
    this.sharedCategoryIds = const <String>[],
    this.commonQuestionIds = const <String>[],
    this.topicPreviews = const <MatchTopicPreview>[],
    this.role,
    this.expiresAt,
  });

  factory MatchResult.fromData(Object? raw) {
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};
    return MatchResult(
      status: data['status']?.toString() ?? 'none',
      matchId: data['matchId']?.toString(),
      cardData: data['cardData'] is Map
          ? Map<String, dynamic>.from(data['cardData'] as Map)
          : const <String, dynamic>{},
      reasonIds: data['reasonIds'] is List
          ? (data['reasonIds'] as List).whereType<String>().toList()
          : const <String>[],
      sharedCategoryIds: data['sharedCategoryIds'] is List
          ? (data['sharedCategoryIds'] as List).whereType<String>().toList()
          : const <String>[],
      commonQuestionIds: data['commonQuestionIds'] is List
          ? (data['commonQuestionIds'] as List).whereType<String>().toList()
          : const <String>[],
      topicPreviews: data['topicPreviews'] is List
          ? (data['topicPreviews'] as List)
                .whereType<Map>()
                .map(
                  (item) => MatchTopicPreview.fromMap(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .where(
                  (item) =>
                      item.questionId.isNotEmpty && item.optionId.isNotEmpty,
                )
                .take(3)
                .toList(growable: false)
          : const <MatchTopicPreview>[],
      role: data['role']?.toString(),
      expiresAt: _interestDateTime(data['expiresAt']),
    );
  }
}

class PresenceEntryResult {
  final String presenceId;
  final StationMatchingSnapshot snapshot;
  final MatchResult matchResult;

  const PresenceEntryResult({
    required this.presenceId,
    required this.snapshot,
    required this.matchResult,
  });
}

class _InterestQuestionSeed {
  final String prompt;
  const _InterestQuestionSeed(this.prompt);
}

class _InterestQuestionProfile {
  final String title;
  final List<List<String>> choices;
  const _InterestQuestionProfile(this.title, this.choices);
}

class InterestBank {
  static const String _fallbackBankVersion = 'embedded-fallback-2026.08.22';
  static String? _activeBankVersion;
  static List<InterestCategory>? _remoteCategories;
  static Map<String, List<InterestQuestion>>? _remoteQuestions;

  static String get bankVersion => _activeBankVersion ?? _fallbackBankVersion;

  /// The JSON bank is authoritative after InitPage loads it.  The embedded
  /// category list remains as a safe UI fallback when Remote Config is
  /// unavailable or its payload fails validation.
  static List<InterestCategory> get categories =>
      _remoteCategories ?? _fallbackCategories;

  /// Fallback category metadata only. Question content is in question_bank.json.
  static const List<InterestCategory> _fallbackCategories = <InterestCategory>[
    InterestCategory('sports_fitness', '運動與健身'),
    InterestCategory('food', '美食'),
    InterestCategory('cooking', '烹飪'),
    InterestCategory('photography', '攝影'),
    InterestCategory('design', '設計'),
    InterestCategory('crafts', '手作'),
    InterestCategory('music', '音樂'),
    InterestCategory('instruments', '樂器'),
    InterestCategory('dance', '舞蹈'),
    InterestCategory('reading', '閱讀'),
    InterestCategory('movies', '電影'),
    InterestCategory('animation', '動漫'),
    InterestCategory('games', '遊戲'),
    InterestCategory('board_games', '桌遊'),
    InterestCategory('travel', '旅遊'),
    InterestCategory('pets', '寵物'),
    InterestCategory('plants', '植物'),
    InterestCategory('fashion', '時尚'),
    InterestCategory('beauty', '美妝'),
    InterestCategory('technology', '3C與科技'),
    InterestCategory('programming', '程式'),
    InterestCategory('finance', '理財'),
    InterestCategory('languages', '語言'),
    InterestCategory('philosophy', '哲學'),
    InterestCategory('history', '歷史'),
    InterestCategory('astronomy', '天文'),
    InterestCategory('vehicles', '車輛'),
    InterestCategory('idols', '追星'),
    InterestCategory('dramas', '追劇'),
    InterestCategory('fishing', '釣魚'),
    InterestCategory('chess', '棋藝'),
    InterestCategory('aerospace', '航太'),
    InterestCategory('politics', '政治'),
    InterestCategory('psychology', '心理'),
    InterestCategory('military', '軍事'),
    InterestCategory('architecture', '建築'),
    InterestCategory('science', '科學'),
    InterestCategory('education', '教育'),
    InterestCategory('environment', '環保'),
    InterestCategory('current_events', '時事'),
    InterestCategory('shopping', '購物'),
    InterestCategory('astrology', '星座'),
  ];

  /// 舊 ID 保留給歷史答案解析，不再顯示在新問卷。
  static const List<InterestCategory> legacyCategories = <InterestCategory>[
    InterestCategory(
      'fitness',
      '健身訓練',
      enabled: false,
      replacementId: 'sports_fitness',
    ),
    InterestCategory(
      'running',
      '跑步',
      enabled: false,
      replacementId: 'sports_fitness',
    ),
    InterestCategory(
      'ball_sports',
      '球類運動',
      enabled: false,
      replacementId: 'sports_fitness',
    ),
    InterestCategory('coffee', '咖啡品飲', enabled: false, replacementId: 'food'),
    InterestCategory(
      'restaurant_discovery',
      '餐廳探索',
      enabled: false,
      replacementId: 'food',
    ),
    InterestCategory(
      'gadgets',
      '消費型 3C',
      enabled: false,
      replacementId: 'technology',
    ),
    InterestCategory(
      'robotics',
      '機器人與自動化',
      enabled: false,
      replacementId: 'technology',
    ),
    InterestCategory('cars', '汽車', enabled: false, replacementId: 'vehicles'),
    InterestCategory(
      'motorcycles',
      '機車',
      enabled: false,
      replacementId: 'vehicles',
    ),
    InterestCategory('art', '手作藝術', enabled: false, replacementId: 'crafts'),
    InterestCategory(
      'exhibitions',
      '展覽參觀',
      enabled: false,
      replacementId: 'design',
    ),
    InterestCategory(
      'science_old',
      '科學知識',
      enabled: false,
      replacementId: 'science',
    ),
    InterestCategory(
      'campus',
      '校園生活',
      enabled: false,
      replacementId: 'education',
    ),
    InterestCategory(
      'work',
      '職涯與職場',
      enabled: false,
      replacementId: 'entrepreneurship',
    ),
    InterestCategory(
      'business',
      '創業實作',
      enabled: false,
      replacementId: 'entrepreneurship',
    ),
    InterestCategory(
      'youtube',
      'YouTube 影片',
      enabled: false,
      replacementId: 'current_events',
    ),
    InterestCategory(
      'podcast',
      'Podcast 聲音節目',
      enabled: false,
      replacementId: 'current_events',
    ),
    InterestCategory(
      'live_streaming',
      '直播觀看',
      enabled: false,
      replacementId: 'current_events',
    ),
    InterestCategory(
      'music_festivals',
      '音樂祭',
      enabled: false,
      replacementId: 'music',
    ),
    InterestCategory('nightlife', '夜生活', enabled: false, replacementId: 'food'),
    InterestCategory('desserts', '甜點', enabled: false, replacementId: 'food'),
    InterestCategory(
      'tea_drinks',
      '手搖飲',
      enabled: false,
      replacementId: 'food',
    ),
    InterestCategory(
      'hiking',
      '登山',
      enabled: false,
      replacementId: 'sports_fitness',
    ),
    InterestCategory('camping', '露營', enabled: false, replacementId: 'travel'),
    InterestCategory(
      'gardening',
      '植物園藝',
      enabled: false,
      replacementId: 'plants',
    ),
    InterestCategory('cards', '集換式卡牌', enabled: false, replacementId: 'games'),
    InterestCategory(
      'personality',
      '性格偏好',
      enabled: false,
      replacementId: 'psychology',
    ),
    InterestCategory('outdoors', '戶外', enabled: false, replacementId: 'travel'),
    InterestCategory(
      'learning',
      '學習',
      enabled: false,
      replacementId: 'education',
    ),
    InterestCategory(
      'social_media',
      '社群媒體',
      enabled: false,
      replacementId: 'current_events',
    ),
    InterestCategory(
      'daily_habits',
      '日常習慣',
      enabled: false,
      replacementId: 'psychology',
    ),
    InterestCategory(
      'lifestyle',
      '生活方式',
      enabled: false,
      replacementId: 'psychology',
    ),
  ];

  static List<InterestCategory> get allCategories => <InterestCategory>[
    ...categories,
    ...legacyCategories,
  ];

  static void initializeFromJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('interest question bank must be an object');
    }
    final root = Map<String, dynamic>.from(decoded);
    final rawCategories = root['categories'];
    if (rawCategories is! List || rawCategories.isEmpty) {
      throw const FormatException('interest question bank has no categories');
    }

    final nextCategories = <InterestCategory>[];
    final nextQuestions = <String, List<InterestQuestion>>{};
    final ids = <String>{};
    for (final rawCategory in rawCategories) {
      if (rawCategory is! Map) {
        throw const FormatException('invalid interest category');
      }
      final category = Map<String, dynamic>.from(rawCategory);
      final categoryId = category['id']?.toString().trim() ?? '';
      final title = category['title']?.toString().trim() ?? '';
      if (categoryId.isEmpty || title.isEmpty || !ids.add(categoryId)) {
        throw const FormatException('invalid or duplicate interest category');
      }
      final rawQuestions = category['questions'];
      if (rawQuestions is! List || rawQuestions.isEmpty) {
        throw FormatException('category $categoryId has no questions');
      }

      final questions = <InterestQuestion>[];
      final questionIds = <String>{};
      for (final rawQuestion in rawQuestions) {
        if (rawQuestion is! Map) {
          throw FormatException('invalid question in $categoryId');
        }
        final question = Map<String, dynamic>.from(rawQuestion);
        final questionId = question['id']?.toString().trim() ?? '';
        final prompt = question['prompt']?.toString().trim() ?? '';
        final rawOptions = question['options'];
        if (questionId.isEmpty ||
            !questionId.startsWith('$categoryId.q_') ||
            !questionIds.add(questionId) ||
            prompt.isEmpty ||
            rawOptions is! List ||
            rawOptions.length != 2) {
          throw FormatException('invalid question $questionId');
        }
        final options = <InterestOption>[];
        final optionIds = <String>{};
        for (final rawOption in rawOptions) {
          if (rawOption is! Map) {
            throw FormatException('invalid option in $questionId');
          }
          final option = Map<String, dynamic>.from(rawOption);
          final optionId = option['id']?.toString().trim() ?? '';
          final label = option['label']?.toString().trim() ?? '';
          if (optionId.isEmpty || label.isEmpty || !optionIds.add(optionId)) {
            throw FormatException('invalid option in $questionId');
          }
          options.add(InterestOption(optionId, label));
        }
        questions.add(
          InterestQuestion(
            id: questionId,
            categoryId: categoryId,
            prompt: prompt,
            options: List<InterestOption>.unmodifiable(options),
            revision: (question['revision'] as num?)?.toInt() ?? 1,
            enabled: question['enabled'] != false,
          ),
        );
      }
      nextCategories.add(
        InterestCategory(
          categoryId,
          title,
          enabled: category['enabled'] != false,
        ),
      );
      nextQuestions[categoryId] = List<InterestQuestion>.unmodifiable(
        questions.where((question) => question.enabled),
      );
    }
    if (nextCategories.length < 1 ||
        nextQuestions.values.every((list) => list.isEmpty)) {
      throw const FormatException('interest question bank is empty');
    }

    _remoteCategories = List<InterestCategory>.unmodifiable(nextCategories);
    _remoteQuestions = Map<String, List<InterestQuestion>>.unmodifiable(
      nextQuestions,
    );
    _activeBankVersion =
        root['bankVersion']?.toString().trim().isNotEmpty == true
        ? root['bankVersion'].toString().trim()
        : _fallbackBankVersion;
  }

  static void resetToFallback() {
    _remoteCategories = null;
    _remoteQuestions = null;
    _activeBankVersion = null;
  }

  static const List<_InterestQuestionSeed> _seeds = <_InterestQuestionSeed>[
    _InterestQuestionSeed('你是哪一派：「{left}」還是「{right}」？'),
    _InterestQuestionSeed('這題丟到群組裡，你會投「{left}」還是「{right}」？'),
    _InterestQuestionSeed('如果只能選一個，你會選「{left}」還是「{right}」？'),
    _InterestQuestionSeed('看到別人在社群分享，你比較想點開「{left}」還是「{right}」？'),
    _InterestQuestionSeed('朋友第一次問你的時候，你會回答「{left}」還是「{right}」？'),
    _InterestQuestionSeed('約朋友一起，你會提議「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你願意為「{left}」還是「{right}」多花一點預算？'),
    _InterestQuestionSeed('社群常見的兩派裡，你站「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你比較常把「{left}」還是「{right}」放進收藏？'),
    _InterestQuestionSeed('如果寫在交友軟體自介，你會寫「{left}」還是「{right}」？'),
    _InterestQuestionSeed('和新朋友聊天，你會先聊「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你比較相信「{left}」還是「{right}」的推薦？'),
    _InterestQuestionSeed('選活動時，你會先看「{left}」還是「{right}」？'),
    _InterestQuestionSeed('在台灣生活，你比較常遇到「{left}」還是「{right}」？'),
    _InterestQuestionSeed('和朋友意見不同時，你會為「{left}」還是「{right}」辯護？'),
    _InterestQuestionSeed('哪一個比較能代表你的{topic}口味：「{left}」還是「{right}」？'),
    _InterestQuestionSeed('如果要入門，你會先從「{left}」還是「{right}」開始？'),
    _InterestQuestionSeed('你的照片、限動或貼文比較可能出現「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你最在意的是「{left}」還是「{right}」？'),
    _InterestQuestionSeed('要推薦給朋友，你會先推薦「{left}」還是「{right}」？'),
    _InterestQuestionSeed('遇到不順利時，你會繼續「{left}」還是改試「{right}」？'),
    _InterestQuestionSeed('你通常會在「{left}」還是「{right}」的時候做這件事？'),
    _InterestQuestionSeed('兩個人一起時，你會選「{left}」還是「{right}」？'),
    _InterestQuestionSeed('這個話題你比較想聊「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你對這件事的直覺比較接近「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你會收藏「{left}」還是「{right}」的內容？'),
    _InterestQuestionSeed('朋友傳連結給你，你希望它是「{left}」還是「{right}」？'),
    _InterestQuestionSeed('參加活動時，你比較想認識喜歡「{left}」還是「{right}」的人？'),
    _InterestQuestionSeed('你會用「{left}」還是「{right}」的方法開始？'),
    _InterestQuestionSeed('你希望這個興趣帶給你「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你會為了「{left}」還是「{right}」改變原本安排？'),
    _InterestQuestionSeed('你喜歡「{left}」還是「{right}」的節奏？'),
    _InterestQuestionSeed('你覺得這個興趣適合「{left}」還是「{right}」一起做？'),
    _InterestQuestionSeed('你是因為「{left}」還是「{right}」開始喜歡它？'),
    _InterestQuestionSeed('你的預算會留給「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你比較想看「{left}」還是「{right}」的真實分享？'),
    _InterestQuestionSeed('你比較偏好「{left}」還是「{right}」？'),
    _InterestQuestionSeed('第一次嘗試，你會選「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你希望朋友記得你喜歡「{left}」還是「{right}」？'),
    _InterestQuestionSeed('要長期維持，你會選「{left}」還是「{right}」？'),
    _InterestQuestionSeed('在台灣看到相關活動，你會先注意「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你比較想把它帶進「{left}」還是「{right}」的約會？'),
    _InterestQuestionSeed('你會因為「{left}」還是「{right}」推薦一個帳號？'),
    _InterestQuestionSeed('你願意嘗試「{left}」還是「{right}」的新玩法？'),
    _InterestQuestionSeed('你希望討論最後變成「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你對它的記憶通常來自「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你比較想和陌生人聊「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你會把它當作「{left}」還是「{right}」的生活樂趣？'),
    _InterestQuestionSeed('只能選一個方向，你會選「{left}」還是「{right}」？'),
    _InterestQuestionSeed('你最想和附近的人交換「{left}」還是「{right}」的經驗？'),
  ];

  static const Map<String, _InterestQuestionProfile> _profiles =
      <String, _InterestQuestionProfile>{
        'sports_fitness': _InterestQuestionProfile('運動與健身', <List<String>>[
          <String>['健身房重訓', '戶外跑步'],
          <String>['瑜伽伸展', '高強度間歇'],
          <String>['自己練', '跟團課'],
          <String>['看球賽', '親自下場'],
          <String>['固定課表', '依照狀態自由選'],
        ]),
        'food': _InterestQuestionProfile('美食', <List<String>>[
          <String>['咖哩飯拌飯', '咖哩飯分開吃'],
          <String>['甜豆漿', '鹹豆漿'],
          <String>['珍奶正常冰', '珍奶少冰'],
          <String>['夜市小吃', '巷口老店'],
          <String>['排隊名店', '不用排隊的私房店'],
        ]),
        'cooking': _InterestQuestionProfile('烹飪', <List<String>>[
          <String>['電鍋料理', '瓦斯爐現炒'],
          <String>['照食譜秤重', '憑感覺調味'],
          <String>['一鍋到底', '煎煮炒炸都用'],
          <String>['便當菜', '週末大菜'],
          <String>['先備好料', '做到哪切到哪'],
        ]),
        'photography': _InterestQuestionProfile('攝影', <List<String>>[
          <String>['台北街拍', '台灣山海風景'],
          <String>['朋友日常', '咖啡與食物'],
          <String>['手機隨手拍', '相機認真拍'],
          <String>['抓到自然表情', '先安排畫面'],
          <String>['保留台灣原色', '套自己喜歡的色調'],
        ]),
        'design': _InterestQuestionProfile('設計', <List<String>>[
          <String>['好不好用', '好不好看'],
          <String>['海報排版', 'App介面'],
          <String>['留白極簡', '資訊豐富'],
          <String>['先訪談使用者', '先畫概念草圖'],
          <String>['數位作品集', '實體展覽作品'],
        ]),
        'crafts': _InterestQuestionProfile('手作', <List<String>>[
          <String>['縫紉改衣', '毛線編織'],
          <String>['木工', '陶土捏塑'],
          <String>['紙膠帶手帳', '羊毛氈黏土'],
          <String>['做來使用', '做來收藏'],
          <String>['照YouTube教學', '自己試錯'],
        ]),
        'music': _InterestQuestionProfile('音樂', <List<String>>[
          <String>['華語流行', '韓團K-pop'],
          <String>['獨立樂團', '主流歌手'],
          <String>['Live House', '演唱會'],
          <String>['先聽歌詞', '先聽旋律'],
          <String>['華語經典歌曲', '挖掘冷門好歌'],
        ]),
        'instruments': _InterestQuestionProfile('樂器', <List<String>>[
          <String>['鋼琴', '木吉他'],
          <String>['電吉他', '爵士鼓'],
          <String>['自己看譜', '找老師帶'],
          <String>['古典曲', '流行歌改編'],
          <String>['上台演出', '自己錄音'],
        ]),
        'dance': _InterestQuestionProfile('舞蹈', <List<String>>[
          <String>['街舞', '爵士舞'],
          <String>['K-pop翻跳', '自由舞動'],
          <String>['看舞展', '自己去上課'],
          <String>['背固定編舞', '跟音樂即興'],
          <String>['自己練鏡子', '和舞團排舞'],
        ]),
        'reading': _InterestQuestionProfile('閱讀', <List<String>>[
          <String>['台灣小說', '實用非虛構'],
          <String>['紙本書', '電子書'],
          <String>['租書店', '網路書店買書'],
          <String>['熬夜看完', '每天讀幾頁'],
          <String>['圖書館借', '買來畫線'],
        ]),
        'movies': _InterestQuestionProfile('電影', <List<String>>[
          <String>['威秀看首映', '在家看串流'],
          <String>['劇情片', '爽片商業片'],
          <String>['台灣電影', '好萊塢大片'],
          <String>['一個人看', '揪朋友看'],
          <String>['先看預告', '完全不看雷'],
        ]),
        'animation': _InterestQuestionProfile('動漫', <List<String>>[
          <String>['日本動畫', '台灣漫畫'],
          <String>['熱血長篇', '一季完結'],
          <String>['世界觀設定', '角色作畫'],
          <String>['追連載作品', '補完結經典'],
          <String>['買單行本', '線上追連載'],
        ]),
        'games': _InterestQuestionProfile('遊戲', <List<String>>[
          <String>['單機遊戲', '多人連線'],
          <String>['看劇情', '拚操作'],
          <String>['PC', '主機'],
          <String>['和朋友合作', '排位競技'],
          <String>['獨立遊戲', '3A大作'],
        ]),
        'board_games': _InterestQuestionProfile('桌遊', <List<String>>[
          <String>['策略桌遊', '歡樂派對桌遊'],
          <String>['兩人對決', '四人同樂'],
          <String>['合作打王', '互相陷害'],
          <String>['一小時內', '玩到深夜'],
          <String>['世界觀沉浸', '規則設計精巧'],
        ]),
        'travel': _InterestQuestionProfile('旅遊', <List<String>>[
          <String>['城市散步', '自然景點'],
          <String>['國內旅行', '海外旅行'],
          <String>['行程排滿', '留白即興'],
          <String>['美食踩點', '文化參觀'],
          <String>['自由行', '跟團旅行'],
        ]),
        'pets': _InterestQuestionProfile('寵物', <List<String>>[
          <String>['貓', '狗'],
          <String>['陪伴互動', '安靜相處'],
          <String>['領養', '品種了解'],
          <String>['日常照顧', '寵物活動'],
          <String>['分享萌照', '分享照護知識'],
        ]),
        'plants': _InterestQuestionProfile('植物', <List<String>>[
          <String>['室內觀葉', '陽台蔬果'],
          <String>['多肉植物', '大型植栽'],
          <String>['自己繁殖', '直接購買'],
          <String>['觀察生長', '佈置空間'],
          <String>['本土植物', '異國植物'],
        ]),
        'fashion': _InterestQuestionProfile('時尚', <List<String>>[
          <String>['日常休閒', '正式穿搭'],
          <String>['經典耐穿', '追逐潮流'],
          <String>['二手古著', '新品單品'],
          <String>['配色', '版型'],
          <String>['平價搭配', '質感投資'],
        ]),
        'beauty': _InterestQuestionProfile('美妝', <List<String>>[
          <String>['底妝', '眼妝'],
          <String>['保養', '彩妝'],
          <String>['自然妝感', '特色妝容'],
          <String>['藥妝', '專櫃'],
          <String>['看評測', '親自試用'],
        ]),
        'technology': _InterestQuestionProfile('3C與科技', <List<String>>[
          <String>['手機', '電腦'],
          <String>['耳機音響', '智慧穿戴'],
          <String>['實用功能', '沉浸體驗'],
          <String>['規格研究', '實際口碑'],
          <String>['尖端技術', '成熟產品'],
        ]),
        'programming': _InterestQuestionProfile('程式', <List<String>>[
          <String>['前端', '後端'],
          <String>['手機 App', '網站服務'],
          <String>['自己做作品', '解題練習'],
          <String>['開源協作', '個人專案'],
          <String>['前沿技術', '穩定技術'],
        ]),
        'finance': _InterestQuestionProfile('理財', <List<String>>[
          <String>['定期定額', '一次投入'],
          <String>['股票', '指數基金'],
          <String>['現金流', '資產成長'],
          <String>['自己研究', '請教專業'],
          <String>['保守配置', '承擔波動'],
        ]),
        'entrepreneurship': _InterestQuestionProfile('創業', <List<String>>[
          <String>['做產品', '做服務'],
          <String>['個人品牌', '團隊公司'],
          <String>['先驗證市場', '先做出原型'],
          <String>['本地市場', '海外市場'],
          <String>['穩定成長', '快速擴張'],
        ]),
        'languages': _InterestQuestionProfile('語言', <List<String>>[
          <String>['英文', '日文'],
          <String>['口說', '閱讀'],
          <String>['影集學習', '課本學習'],
          <String>['實用溝通', '文法精準'],
          <String>['交換語伴', '自己練習'],
        ]),
        'philosophy': _InterestQuestionProfile('哲學', <List<String>>[
          <String>['倫理問題', '人生意義'],
          <String>['古典哲學', '當代思潮'],
          <String>['讀原典', '看白話解讀'],
          <String>['理性辯論', '生活反思'],
          <String>['自由意志', '社會正義'],
        ]),
        'history': _InterestQuestionProfile('歷史', <List<String>>[
          <String>['台灣史', '世界史'],
          <String>['政治變遷', '日常生活'],
          <String>['古代文明', '近現代史'],
          <String>['史料考證', '人物故事'],
          <String>['博物館', '歷史現場'],
        ]),
        'astronomy': _InterestQuestionProfile('天文', <List<String>>[
          <String>['觀星', '看天文資料'],
          <String>['行星', '深空天體'],
          <String>['望遠鏡', '肉眼觀察'],
          <String>['太空任務', '宇宙理論'],
          <String>['城市星空', '郊區星空'],
        ]),
        'vehicles': _InterestQuestionProfile('車輛', <List<String>>[
          <String>['汽車', '機車'],
          <String>['性能', '舒適'],
          <String>['自己保養', '交給保養廠'],
          <String>['燃油', '電動'],
          <String>['公路旅行', '城市通勤'],
        ]),
        'idols': _InterestQuestionProfile('追星', <List<String>>[
          <String>['音樂作品', '綜藝戲劇'],
          <String>['現場演唱會', '線上直播'],
          <String>['關注團體', '關注個人'],
          <String>['收藏周邊', '支持作品'],
          <String>['追演出消息', '慢慢補作品'],
        ]),
        'dramas': _InterestQuestionProfile('追劇', <List<String>>[
          <String>['台劇', '韓劇'],
          <String>['懸疑', '愛情'],
          <String>['一口氣看完', '等待連載更新'],
          <String>['角色關係', '劇情反轉'],
          <String>['短集數', '長篇連續劇'],
        ]),
        'fishing': _InterestQuestionProfile('釣魚', <List<String>>[
          <String>['海釣', '溪釣'],
          <String>['岸釣', '船釣'],
          <String>['研究裝備', '享受等待'],
          <String>['釣獲分享', '安靜放空'],
          <String>['城市近郊', '遠程釣點'],
        ]),
        'chess': _InterestQuestionProfile('棋藝', <List<String>>[
          <String>['象棋', '圍棋'],
          <String>['線上對弈', '實體棋局'],
          <String>['研究定式', '臨場判斷'],
          <String>['快棋', '慢棋'],
          <String>['和朋友下', '參加比賽'],
        ]),
        'aerospace': _InterestQuestionProfile('航太', <List<String>>[
          <String>['火箭', '衛星'],
          <String>['載人任務', '無人探測'],
          <String>['台灣太空產業', '國際太空合作'],
          <String>['工程設計', '任務故事'],
          <String>['近地軌道', '深空探索'],
        ]),
        'politics': _InterestQuestionProfile('政治', <List<String>>[
          <String>['地方治理', '中央政策'],
          <String>['公共預算', '社會福利'],
          <String>['選舉觀察', '日常政策'],
          <String>['看原始資料', '看整理分析'],
          <String>['理性討論', '價值立場'],
        ]),
        'psychology': _InterestQuestionProfile('心理', <List<String>>[
          <String>['人格特質', '人際互動'],
          <String>['情緒調節', '壓力管理'],
          <String>['看研究', '生活練習'],
          <String>['自我理解', '理解他人'],
          <String>['個人諮商', '大眾心理'],
        ]),
        'military': _InterestQuestionProfile('軍事', <List<String>>[
          <String>['軍事史', '現代軍制'],
          <String>['武器科技', '戰略推演'],
          <String>['台灣防衛', '國際安全'],
          <String>['看資料分析', '看紀錄片'],
          <String>['陸軍', '海空軍'],
        ]),
        'architecture': _InterestQuestionProfile('建築', <List<String>>[
          <String>['住宅空間', '公共建築'],
          <String>['老屋保存', '新建設計'],
          <String>['結構工程', '空間美學'],
          <String>['台灣街屋', '國際地標'],
          <String>['看平面圖', '實地走訪'],
        ]),
        'science': _InterestQuestionProfile('科學', <List<String>>[
          <String>['生物', '物理'],
          <String>['化學', '地球科學'],
          <String>['看實驗', '讀科普'],
          <String>['基礎原理', '生活應用'],
          <String>['未解問題', '經典理論'],
        ]),
        'education': _InterestQuestionProfile('教育', <List<String>>[
          <String>['學習方法', '教學設計'],
          <String>['兒童教育', '成人教育'],
          <String>['線上課程', '實體課堂'],
          <String>['考試制度', '教育公平'],
          <String>['知識傳授', '能力培養'],
        ]),
        'environment': _InterestQuestionProfile('環保', <List<String>>[
          <String>['減塑', '節能'],
          <String>['回收', '重複使用'],
          <String>['個人習慣', '政策制度'],
          <String>['城市綠化', '自然保育'],
          <String>['看數據', '參加行動'],
        ]),
        'current_events': _InterestQuestionProfile('時事', <List<String>>[
          <String>['台灣新聞', '國際新聞'],
          <String>['科技產業', '社會議題'],
          <String>['即時快訊', '深度報導'],
          <String>['看多方來源', '追一個專題'],
          <String>['政策影響', '生活故事'],
        ]),
        'shopping': _InterestQuestionProfile('購物', <List<String>>[
          <String>['網路購物', '實體逛街'],
          <String>['比價', '直接購買'],
          <String>['平價實用', '質感耐用'],
          <String>['看評價', '問朋友'],
          <String>['促銷折扣', '需要才買'],
        ]),
        'astrology': _InterestQuestionProfile('星座', <List<String>>[
          <String>['星座性格', '星盤解讀'],
          <String>['感情互動', '工作人際'],
          <String>['看每日運勢', '研究出生盤'],
          <String>['娛樂參考', '認真探索'],
          <String>['自己查資料', '聽占星師分享'],
        ]),
      };

  static const List<List<String>> _legacyAxes = <List<String>>[
    <String>['安靜慢慢探索', '熱鬧一起挑戰'],
    <String>['先看故事背景', '先研究玩法細節'],
    <String>['熟悉搭配', '創意搭配'],
    <String>['自己專注完成', '和朋友一起完成'],
    <String>['短時間輕鬆享受', '長時間沉浸其中'],
    <String>['講究簡單純粹', '喜歡豐富層次'],
    <String>['先做好完整規劃', '邊走邊即興調整'],
    <String>['重視實用功能', '重視風格氛圍'],
    <String>['分享心得交流', '留給自己慢慢品味'],
    <String>['追求穩定熟練', '享受未知變化'],
  ];

  static List<InterestQuestion> questionsFor(String categoryId) {
    final remoteQuestions = _remoteQuestions?[categoryId];
    if (remoteQuestions != null) return remoteQuestions;
    final category = allCategories.firstWhere(
      (item) => item.id == categoryId,
      orElse: () => const InterestCategory('unknown', '興趣'),
    );
    final profile = _profiles[categoryId];
    return List<InterestQuestion>.generate(50, (index) {
      final seed = _seeds[index];
      final choices =
          profile?.choices[index % profile.choices.length] ??
          _legacyAxes[index % _legacyAxes.length];
      String fill(String value) => value
          .replaceAll('{topic}', profile?.title ?? category.title)
          .replaceAll('{left}', choices[0])
          .replaceAll('{right}', choices[1]);
      return InterestQuestion(
        id: '$categoryId.q_${(index + 1).toString().padLeft(3, '0')}',
        categoryId: categoryId,
        prompt: fill(seed.prompt),
        options: <InterestOption>[
          InterestOption('left_$index', choices[0]),
          InterestOption('right_$index', choices[1]),
        ],
      );
    });
  }

  static InterestQuestion? questionById(String questionId) {
    final separator = questionId.indexOf('.q_');
    if (separator <= 0) return null;
    final categoryId = questionId.substring(0, separator);
    for (final question in questionsFor(categoryId)) {
      if (question.id == questionId) return question;
    }
    return null;
  }
}

class InterestService {
  InterestService({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
    LocalDatabaseService? localDatabase,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _functions = functions ?? FirebaseFunctions.instance,
       _localDatabase = localDatabase ?? LocalDatabaseService.instance;

  static const String surveyEnabledKey = 'interest_survey_enabled';
  static const String matchingEnabledKey = 'interest_matching_enabled';
  static const String matchingFrequencyKey = 'interest_matching_frequency';
  static const String lastMatchAttemptKey = 'interest_last_match_attempt_ms';
  static const String _resonanceCardSeenKeyPrefix =
      'interest_resonance_card_seen_';
  static const String questionBankRemoteConfigKey =
      'interest_question_bank_json';
  static const String questionBankVersionRemoteConfigKey =
      'interest_question_bank_version';
  static const Duration presenceRefreshInterval = Duration(minutes: 20);
  static const Duration stationCountRefreshInterval = Duration(minutes: 10);
  static const Duration presenceTtl = Duration(minutes: 35);
  static const int maxPresenceInterestCategories = 50;

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;
  final LocalDatabaseService _localDatabase;

  Future<HttpsCallableResult<dynamic>> _callMatchingFunction(
    String name,
    Map<String, dynamic> data,
  ) {
    return CrashReportingService.runBoundary(
      feature: 'station_matching',
      operation: '${name}_function',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => _functions.httpsCallable(name).call<dynamic>(data),
    );
  }

  DocumentReference<Map<String, dynamic>> _profileRef(String uid) => _firestore
      .collection('users')
      .doc(uid)
      .collection('interests')
      .doc('profile');

  static String taipeiDateKey([DateTime? value]) {
    final taipei = (value ?? DateTime.now()).toUtc().add(
      const Duration(hours: 8),
    );
    return '${taipei.year.toString().padLeft(4, '0')}'
        '${taipei.month.toString().padLeft(2, '0')}'
        '${taipei.day.toString().padLeft(2, '0')}';
  }

  Future<bool> getBoolSetting(
    String uid,
    String key, {
    bool fallback = true,
  }) async {
    final value = await _localDatabase.getLocalSetting(userId: uid, key: key);
    if (value == null) return fallback;
    return value == '1' || value == 'true';
  }

  Future<void> setBoolSetting(String uid, String key, bool value) {
    return _localDatabase.setLocalSetting(
      userId: uid,
      key: key,
      value: value ? '1' : '0',
    );
  }

  Future<MatchingFrequency> getMatchingFrequency(String uid) async {
    final value = await _localDatabase.getLocalSetting(
      userId: uid,
      key: matchingFrequencyKey,
    );
    return MatchingFrequency.values.firstWhere(
      (item) => item.name == value,
      orElse: () => MatchingFrequency.high,
    );
  }

  Future<void> setMatchingFrequency(String uid, MatchingFrequency value) {
    return _localDatabase.setLocalSetting(
      userId: uid,
      key: matchingFrequencyKey,
      value: value.name,
    );
  }

  Future<bool> canAttemptMatch(String uid, MatchingFrequency frequency) async {
    final raw = await _localDatabase.getLocalSetting(
      userId: uid,
      key: lastMatchAttemptKey,
    );
    final lastMs = int.tryParse(raw ?? '') ?? 0;
    final cooldown = switch (frequency) {
      MatchingFrequency.high => Duration.zero,
      MatchingFrequency.medium => const Duration(hours: 1),
      MatchingFrequency.low => const Duration(days: 1),
    };
    return DateTime.now().millisecondsSinceEpoch - lastMs >=
        cooldown.inMilliseconds;
  }

  Future<void> markMatchAttempt(String uid) {
    return _localDatabase.setLocalSetting(
      userId: uid,
      key: lastMatchAttemptKey,
      value: DateTime.now().millisecondsSinceEpoch.toString(),
    );
  }

  Future<bool> hasSeenResonanceCard(String uid, String matchId) async {
    final value = await _localDatabase.getLocalSetting(
      userId: uid,
      key: '$_resonanceCardSeenKeyPrefix$matchId',
    );
    return value == '1';
  }

  Future<void> markResonanceCardSeen(String uid, String matchId) {
    return _localDatabase.setLocalSetting(
      userId: uid,
      key: '$_resonanceCardSeenKeyPrefix$matchId',
      value: '1',
    );
  }

  Future<int> getLastMatchAttemptMs(String uid) async {
    final raw = await _localDatabase.getLocalSetting(
      userId: uid,
      key: lastMatchAttemptKey,
    );
    return int.tryParse(raw ?? '') ?? 0;
  }

  Future<bool> hasShownToday(String uid) async {
    final row = await _localDatabase.getInterestPrompt(
      userId: uid,
      taipeiDateKey: taipeiDateKey(),
    );
    return row != null;
  }

  Future<Set<String>> getSelectedCategories(String uid) {
    return _localDatabase.getSelectedInterestCategories(uid);
  }

  Future<void> reserveTodayPrompt(String uid, String mode) {
    return _localDatabase.saveInterestPrompt(
      userId: uid,
      taipeiDateKey: taipeiDateKey(),
      mode: mode,
      questionIds: '',
      status: 'shown',
    );
  }

  Future<void> saveSurvey({
    required String uid,
    required Set<String> categoryIds,
    required List<InterestAnswer> answers,
    bool recordDailyPrompt = true,
  }) async {
    await _localDatabase.setSelectedInterestCategories(
      userId: uid,
      categoryIds: categoryIds,
    );
    final answeredAtMs = DateTime.now().millisecondsSinceEpoch;
    await _localDatabase.saveInterestAnswers(
      userId: uid,
      answers: answers
          .map(
            (answer) => <String, Object?>{
              'question_id': answer.questionId,
              'category_id': answer.categoryId,
              'option_id': answer.optionId,
              'bank_version': InterestBank.bankVersion,
              'question_revision': answer.revision,
              'answered_at_ms': answeredAtMs,
            },
          )
          .toList(growable: false),
    );
    if (recordDailyPrompt) {
      await _localDatabase.saveInterestPrompt(
        userId: uid,
        taipeiDateKey: taipeiDateKey(),
        mode: answers.isEmpty ? 'categories' : 'questions',
        questionIds: jsonEncode(
          answers.map((answer) => answer.questionId).toList(),
        ),
        status: 'completed',
      );
    }
    try {
      await syncProfile(uid, newAnswers: answers);
    } catch (error, stackTrace) {
      // SQLite remains authoritative; the next foreground sync retries.
      developer.log(
        'Interest profile sync failed',
        name: 'InterestService',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> syncProfile(
    String uid, {
    List<InterestAnswer> newAnswers = const <InterestAnswer>[],
  }) async {
    final selected = await _localDatabase.getSelectedInterestCategories(uid);
    // AppData.stationUser 是本地快取，不能作為 Firestore Rules 的身份依據。
    // 只用目前 Firebase Auth session 的 UID 建立寫入 path，避免快取資料
    // 過期或舊帳號資料造成 users/{uid} 不等於 request.auth.uid。
    final authUid = FirebaseAuth.instance.currentUser?.uid;
    developer.log(
      'Interest profile sync authSignedIn=${authUid != null} '
      'requestedUidMatchesAuth=${authUid == uid} '
      'categories=${selected.length} answers=${newAnswers.length}',
      name: 'InterestService',
    );
    if (authUid == null || authUid.isEmpty) {
      throw StateError('Cannot sync interest profile without Firebase Auth');
    }
    final profileRef = _profileRef(authUid);
    final answerData = <String, Map<String, dynamic>>{
      for (final answer in newAnswers)
        answer.questionId: <String, dynamic>{
          'categoryId': answer.categoryId,
          'optionId': answer.optionId,
          'bankVersion': InterestBank.bankVersion,
          'revision': answer.revision,
          'answeredAtMs': DateTime.now().millisecondsSinceEpoch,
        },
    };
    final data = <String, dynamic>{
      'schemaVersion': 1,
      'bankVersion': InterestBank.bankVersion,
      'categoryIds': selected.toList(growable: false),
      'updatedAt': Timestamp.now(),
      if (answerData.isNotEmpty) 'answers': answerData,
    };
    final mergeFields = <Object>[
      'schemaVersion',
      'bankVersion',
      'categoryIds',
      'updatedAt',
      ...answerData.keys.map(
        (questionId) => FieldPath(['answers', questionId]),
      ),
    ];
    // mergeFields 讓每個新 questionId 只更新自己的巢狀欄位，
    // 不會以本地完整答案 map 覆蓋 profile 既有答案，也不需要先讀 profile。
    await profileRef.set(data, SetOptions(mergeFields: mergeFields));
  }

  Future<List<InterestQuestion>> selectQuestions(
    String uid, {
    Set<String> excludedQuestionIds = const <String>{},
  }) async {
    final selected = await _localDatabase.getSelectedInterestCategories(uid);
    final answeredRows = await _localDatabase.getInterestAnswers(uid);
    final answered = answeredRows
        .map((row) => row['question_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();

    List<InterestQuestion> pendingQuestions(Iterable<String> categoryIds) {
      final questions = <InterestQuestion>[];
      for (final categoryId in categoryIds) {
        questions.addAll(
          InterestBank.questionsFor(categoryId).where(
            (question) =>
                !answered.contains(question.id) &&
                !excludedQuestionIds.contains(question.id),
          ),
        );
      }
      questions.shuffle();
      return questions;
    }

    final selectedCategoryIds = InterestBank.categories
        .where((category) => selected.contains(category.id))
        .map((category) => category.id);
    final prioritized = pendingQuestions(selectedCategoryIds);
    if (prioritized.length >= 3) return prioritized.take(3).toList();

    final otherCategoryIds = InterestBank.categories
        .where((category) => !selected.contains(category.id))
        .map((category) => category.id);
    return <InterestQuestion>[
      ...prioritized,
      ...pendingQuestions(otherCategoryIds),
    ].take(3).toList();
  }

  Future<PresenceEntryResult?> enterPresence({
    required String stationId,
    required String sessionId,
    required Set<String> categoryIds,
    required MatchingFrequency frequency,
    required bool includeInterests,
    required bool matchingEnabled,
    required int lastMatchAttemptMs,
  }) async {
    final result = await _callMatchingFunction('enterStationPresence', {
      'stationId': stationId,
      'sessionId': sessionId,
      'categoryIds': categoryIds
          .take(maxPresenceInterestCategories)
          .toList(growable: false),
      'frequency': frequency.name,
      'includeInterests': includeInterests,
      'matchingEnabled': matchingEnabled,
      'lastMatchAttemptMs': lastMatchAttemptMs,
    });
    final data = result.data is Map
        ? Map<String, dynamic>.from(result.data as Map)
        : const <String, dynamic>{};
    final presenceId = data['presenceId']?.toString();
    if (presenceId == null || presenceId.isEmpty) return null;
    final rawSummary = data['summary'];
    final summary = rawSummary is Map
        ? StationMatchingSnapshot.fromSummary(
            Map<String, dynamic>.from(rawSummary),
          )
        : const StationMatchingSnapshot(
            activeCount: 0,
            candidates: <StationPresenceCandidate>[],
            topCategoryIds: <String>[],
            topic: null,
          );
    return PresenceEntryResult(
      presenceId: presenceId,
      snapshot: summary,
      matchResult: MatchResult.fromData(data['matchResult']),
    );
  }

  Future<void> refreshPresence({
    required String stationId,
    required String presenceId,
    required String sessionId,
  }) async {
    await _callMatchingFunction('refreshStationPresence', {
      'stationId': stationId,
      'presenceId': presenceId,
      'sessionId': sessionId,
    });
  }

  Future<void> leavePresence({
    required String stationId,
    required String presenceId,
    required String sessionId,
  }) async {
    try {
      await _callMatchingFunction('leaveStationPresence', {
        'stationId': stationId,
        'presenceId': presenceId,
        'sessionId': sessionId,
      });
    } catch (_) {
      // 離站時 token 可能已失效；presence TTL 會負責最終清除，
      // 不讓 best-effort cleanup 變成 unhandled exception。
    }
  }

  Future<StationMatchingSnapshot> loadMatchingSnapshot(String stationId) async {
    final result = await _callMatchingFunction('getStationPresenceSummary', {
      'stationId': stationId,
    });
    final data = result.data is Map
        ? Map<String, dynamic>.from(result.data as Map)
        : const <String, dynamic>{};
    return StationMatchingSnapshot.fromSummary(data);
  }

  Stream<StationMatchingSnapshot> watchPublicMatchingSummary(String stationId) {
    return _firestore
        .collection('stations')
        .doc(stationId)
        .collection('matching')
        .doc('summary')
        .snapshots()
        .where((snapshot) => snapshot.exists && snapshot.data() != null)
        .map(
          (snapshot) => StationMatchingSnapshot.fromSummary(snapshot.data()!),
        );
  }

  Future<MatchResult> getMatchStatus({required String stationId}) async {
    final result = await _callMatchingFunction('getStationMatchStatus', {
      'stationId': stationId,
    });
    return MatchResult.fromData(result.data);
  }

  Stream<MatchResult?> watchMatchInbox({
    required String stationId,
    required String uid,
  }) {
    return FirebaseFirestore.instance
        .collection('stations')
        .doc(stationId)
        .collection('matching')
        .doc('inbox_$uid')
        .snapshots()
        .map((snapshot) {
          if (!snapshot.exists || snapshot.data() == null) return null;
          final data = <String, dynamic>{...snapshot.data()!};
          if (data['recordType'] != 'match_inbox') return null;
          final result = MatchResult.fromData(data);
          if (result.expiresAt != null &&
              !result.expiresAt!.isAfter(DateTime.now())) {
            return null;
          }
          return result;
        });
  }

  Future<MatchResult> requestMatch({
    required String stationId,
    required String presenceId,
    required MatchingFrequency frequency,
  }) async {
    final result = await _callMatchingFunction('requestStationMatch', {
      'stationId': stationId,
      'presenceId': presenceId,
      'frequency': frequency.name,
    });
    return MatchResult.fromData(result.data);
  }

  Future<MatchResult> respondToMatch({
    required String stationId,
    required String matchId,
    required bool accept,
  }) async {
    final result = await _callMatchingFunction('respondToStationMatch', {
      'stationId': stationId,
      'matchId': matchId,
      'accept': accept,
    });
    return MatchResult.fromData(result.data);
  }

  Future<Map<String, int>> publishOrVoteTopic({
    required String stationId,
    required StationTopic topic,
    required String option,
  }) async {
    final result = await _callMatchingFunction('voteStationTopic', {
      'stationId': stationId,
      'topicId': topic.topicId,
      'prompt': topic.prompt,
      'options': topic.options,
      'categoryIds': topic.categoryIds,
      'option': option,
    });
    final data = result.data is Map
        ? Map<String, dynamic>.from(result.data as Map)
        : const <String, dynamic>{};
    final counts = <String, int>{};
    final rawCounts = data['voteCounts'];
    if (rawCounts is Map) {
      for (final entry in rawCounts.entries) {
        if (entry.value is num) {
          counts[entry.key.toString()] = (entry.value as num).toInt();
        }
      }
    }
    return counts;
  }

  static StationTopic? buildLocalTopic(StationMatchingSnapshot snapshot) {
    if (snapshot.topic != null) return snapshot.topic;
    if (snapshot.topCategoryIds.isEmpty || snapshot.activeCount < 2)
      return null;
    final names = snapshot.topCategoryIds
        .take(3)
        .map(
          (id) => InterestBank.categories
              .firstWhere(
                (category) => category.id == id,
                orElse: () => InterestCategory(id, id),
              )
              .title,
        )
        .join('・');
    return StationTopic(
      topicId: 'local_${taipeiDateKey()}_${snapshot.topCategoryIds.first}',
      prompt: '今日站點話題：$names，你想先聊哪一種？',
      options: const <String>['分享喜歡的事', '交換一個冷知識'],
      voteCounts: const <String, int>{},
      categoryIds: snapshot.topCategoryIds,
      expiresAt: DateTime.now().add(const Duration(hours: 24)),
    );
  }

  static Set<String> currentCategories() {
    return InterestBank.categories.map((category) => category.id).toSet();
  }

  static String? currentUid() => AppData.stationUser?.uid;
}
