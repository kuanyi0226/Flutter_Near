// lib/pages/chat_room_page.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:cloud_firestore/cloud_firestore.dart'; // 🌟 新增 Firestore 引用
import 'package:near/widgets/station/coffee_shop_widget.dart';
import 'package:near/widgets/station/gathering_field_widget.dart';
import 'package:near/widgets/station/mail_sender_widget.dart';
import '../classes/station.dart';
import 'rv_page.dart';
import '../classes/chat_message.dart';
import '../classes/artifact.dart';
import '../services/achievement_service.dart';
import '../services/auth_service.dart';
import '../services/avatar_cache_manager.dart';
import '../services/badge_service.dart';
import '../services/contact_service.dart';
import '../services/station/chatroom_service.dart';
import '../services/station/radio_service.dart';
import '../services/location_service.dart';
import '../services/interest_service.dart';
import '../services/weather_service.dart';
import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../services/station/mascot_service.dart';
import '../widgets/station/mascot_widget.dart';
import '../widgets/station/mirage_note_widget.dart';
import '../widgets/station/pixel_canvas_widget.dart';
import '../widgets/report_dialog.dart';
import '../widgets/station/radio_widget.dart';
import '../widgets/station/station_house_widget.dart';
import '../materials/avatar_info.dart';
import '../materials/guardian_info.dart';
import '../materials/inventory_dictionary.dart';
import '../widgets/avatar_projection_widget.dart';
import '../widgets/station/station_law_widget.dart';
import '../widgets/station/info_center_widget.dart';
import '../regional_events/regional_event_page.dart';
import '../limited_time_events/core/limited_time_event_manager.dart';
import '../limited_time_events/core/limited_time_event_gate.dart';
import '../limited_time_events/core/limited_time_event_module.dart';
import '../limited_time_events/core/limited_time_event_reward.dart';
import '../limited_time_events/halloween/halloween_config.dart';
import '../limited_time_events/halloween/halloween_limited_time_event.dart';
import '../widgets/collectable/collectable_info_widget.dart';
import '../widgets/collectable/collectable_picker_widget.dart';
import '../widgets/collectable/feast_bubble_effect.dart';
import '../materials/collectable_catalog.dart';
import '../widgets/interest_widgets.dart';
import '../widgets/halloween_ghost_effect.dart';
import 'diary_page.dart';
import 'diary_writing_page.dart';
import 'drawer/inventory_page.dart';

enum StationViewMode {
  chat,
  canvas,
  mascot,
  mirage,
  house,
  radio,
  coffee,
  mail,
  gather,
  law,
  infoCenter,
  limitedTimeEvent,
}

/// 在新訊息加入反向列表時，於排版階段保留原訊息位置，避免下一幀才跳回。
double? _messageLayoutOffset(GlobalKey? key) {
  RenderObject? node = key?.currentContext?.findRenderObject();
  while (node != null && node.parentData is! SliverMultiBoxAdaptorParentData) {
    node = node.parent;
  }
  return (node?.parentData as SliverMultiBoxAdaptorParentData?)?.layoutOffset;
}

class ChatMessageScrollController extends ScrollController {
  bool preserveIncomingPosition = false;
  GlobalKey? anchorKey;
  double? anchorLayoutOffset;
  bool _fallbackApplied = false;
  double _appliedOffset = 0;

  void preserveAt(GlobalKey? key) {
    anchorKey = key;
    anchorLayoutOffset = _messageLayoutOffset(key);
    _fallbackApplied = false;
    _appliedOffset = 0;
    preserveIncomingPosition = true;
  }

  void clearPreservation() {
    preserveIncomingPosition = false;
    anchorKey = null;
    anchorLayoutOffset = null;
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _ChatMessageScrollPosition(
    controller: this,
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

class _ChatMessageScrollPosition extends ScrollPositionWithSingleContext {
  final ChatMessageScrollController controller;

  _ChatMessageScrollPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  @override
  bool correctForNewDimensions(
    ScrollMetrics oldPosition,
    ScrollMetrics newPosition,
  ) {
    if (controller.preserveIncomingPosition) {
      final currentOffset = _messageLayoutOffset(controller.anchorKey);
      final oldOffset = controller.anchorLayoutOffset;
      if (currentOffset != null && oldOffset != null) {
        final correction =
            currentOffset - oldOffset - controller._appliedOffset;
        if (correction.abs() > 0.5) {
          controller._appliedOffset += correction;
          correctPixels(
            (pixels + correction).clamp(
              newPosition.minScrollExtent,
              newPosition.maxScrollExtent,
            ),
          );
          return false;
        }
      } else if (!controller._fallbackApplied) {
        final addedExtent =
            newPosition.maxScrollExtent - oldPosition.maxScrollExtent;
        if (addedExtent > 0.5) {
          controller._fallbackApplied = true;
          correctPixels(
            (pixels + addedExtent).clamp(
              newPosition.minScrollExtent,
              newPosition.maxScrollExtent,
            ),
          );
          return false;
        }
      }
    }
    return super.correctForNewDimensions(oldPosition, newPosition);
  }
}

class ChatRoomPage extends StatefulWidget {
  final Station station;
  final bool isDimensionalConnection;
  final DateTime? dimensionalEndTime;

  const ChatRoomPage({
    super.key,
    required this.station,
    this.isDimensionalConnection = false,
    this.dimensionalEndTime,
  });

  @override
  State<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends State<ChatRoomPage>
    with WidgetsBindingObserver {
  final TextEditingController _textController = TextEditingController();
  final ChatMessageScrollController _scrollController =
      ChatMessageScrollController();
  final GlobalKey _messageViewportKey = GlobalKey();
  final Map<String, GlobalKey> _messageItemKeys = <String, GlobalKey>{};
  final GlobalKey _plusButtonKey = GlobalKey();
  final GlobalKey<ScaffoldMessengerState> _chatMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final Set<String> _claimingBlessingIds = <String>{};
  final Set<String> _cheeringFeastIds = <String>{};
  final Set<String> _respondingHalloweenMessageIds = <String>{};
  final Set<String> _respondedHalloweenMessageIds = <String>{};

  late ChatroomService _chatroomService;
  late final WeatherService _weatherService;
  StreamSubscription<List<ChatMessage>>? _messageSubscription;
  Timer? _deferredInitializationTimer;
  bool _deferredStationInitializationStarted = false;
  List<ChatMessage> _cachedMessages = const <ChatMessage>[];
  bool _messagesLoading = true;
  bool _initialMessagesSynced = false;
  bool _initialChatScrollTouched = false;
  Object? _messagesError;
  ChatRoomStationStatus? _stationStatus;
  final ValueNotifier<WeatherMessageData?> _stationWeather = ValueNotifier(
    null,
  );
  bool _weatherDialogVisible = false;
  bool _stationStatusLoaded = false;
  StreamSubscription<ChatRoomStationStatus>? _stationStatusSubscription;
  Timer? _weatherStatusExpiryTimer;
  late final RadioService _radioService;
  Future<Map<String, dynamic>>? _chatInventoryFuture;
  Map<String, dynamic> _chatInventory = <String, dynamic>{};
  Map<String, dynamic> _chatUserData = <String, dynamic>{};
  Timer? _feastTicker;

  final InterestService _interestService = InterestService();
  final ContactService _contactService = ContactService();
  StationMatchingSnapshot? _matchingSnapshot;
  Timer? _presenceRefreshTimer;
  Timer? _matchingTriggerTimer;
  StreamSubscription<StationMatchingSnapshot>? _matchingSummarySubscription;
  StreamSubscription<MatchResult?>? _matchInboxSubscription;
  String? _presenceId;
  String? _presenceSessionId;
  DateTime? _presenceEnteredAt;
  bool _interestEnabled = false;
  bool _matchingEnabled = false;
  bool _presenceLoadFailed = false;
  final Set<String> _shownMatchPromptIds = <String>{};
  final Set<String> _shownAcceptedMatchIds = <String>{};
  final Set<String> _seenTopicAnnouncementIds = <String>{};
  bool _interestInitializationInProgress = false;
  bool _matchAttemptedThisSession = false;
  bool _matchDialogVisible = false;
  MatchResult? _queuedMatchResult;
  Future<void>? _presenceLeaveFuture;
  bool _routeExitInProgress = false;
  bool _stationResourcesStopped = false;
  bool _isWikiEditorFlowActive = false;

  // UI State Control
  StationViewMode _currentView = StationViewMode.chat;
  String? _selectedLimitedTimeEventStationToolId;
  bool _isBottom = true;
  int _messageLimit = 20;
  bool _isLoadingMoreMessages = false;
  bool _hasMoreMessages = true;
  double? _messageScrollOffsetBeforeLoadMore;

  // Chat message sending & cooldown states
  bool _isSending = false;
  bool isCountdownActive = false;
  int countdownSeconds = 5;
  Timer? countdownTimer;

  // Location tracking states
  Timer? _locationCheckTimer;
  Timer? _outOfRangeTimer;
  bool _isOutOfRange = false;
  int _outOfRangeCountdown = 10;
  bool _isConfirmingOutOfRange = false;
  bool _isLocationCheckInProgress = false;
  bool _revalidateAfterCurrentLocation = false;
  bool _isAppActive = true;

  // Mascot tracking variables
  late MascotService _mascotService;
  StreamSubscription? _mascotSubscription;
  bool _hasMascotBuff = false;

  // 次元連結的倒數計時狀態
  int _dimensionalSecondsLeft = 0;
  Timer? _dimensionalTimer;

  late Route _currentRoute;
  bool _isRegionalEventFlowActive = false;

  String? _summonedAvatarId;
  Timer? _summonTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chatroomService = ChatroomService(stationId: widget.station.id);
    _weatherService = WeatherService();
    _radioService = RadioService();
    // 首批訊息優先。若網路沒有及時回應，最多保留三秒優先窗口，
    // 避免非必要初始化永久停住。
    _deferredInitializationTimer = Timer(
      const Duration(seconds: 3),
      _startDeferredStationInitialization,
    );
    _loadStream();

    if (widget.isDimensionalConnection && widget.dimensionalEndTime != null) {
      // 次元連結倒數屬於必要狀態，不等待訊息載入。
      _startDimensionalTimer();
    }
  }

  void _startDeferredStationInitialization() {
    if (_deferredStationInitializationStarted ||
        !mounted ||
        _routeExitInProgress) {
      return;
    }
    _deferredStationInitializationStarted = true;
    _deferredInitializationTimer?.cancel();
    _deferredInitializationTimer = null;

    // 讓訊息完成後的畫面先繪製，再啟動其餘站點功能。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _routeExitInProgress) return;
      _initializeDeferredStationResources();
    });
  }

  void _initializeDeferredStationResources() {
    _chatInventoryFuture = _loadChatInventory();
    _stationStatusSubscription = _chatroomService.streamChatRoomStatus().listen(
      (status) {
        if (!mounted) return;
        _stationWeather.value = status.weatherData;
        _weatherStatusExpiryTimer?.cancel();
        final checkedAt = status.weatherCheckedAt;
        if (status.isFreshRainingAt(DateTime.now()) && checkedAt != null) {
          final expiresAt = checkedAt.add(
            ChatRoomStationStatus.weatherFreshness,
          );
          final delay = expiresAt.difference(DateTime.now());
          if (delay > Duration.zero) {
            _weatherStatusExpiryTimer = Timer(delay, () {
              if (mounted) setState(() {});
            });
          }
        }
        setState(() {
          _stationStatus = status;
          _stationStatusLoaded = true;
        });
      },
      onError: (Object error, StackTrace stackTrace) {
        // 保留最後一次成功狀態；宴會與雨天資訊都不是聊天室必要功能。
      },
    );
    _feastTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _currentView == StationViewMode.chat) setState(() {});
    });

    // 等聊天室自己的 ScaffoldMessenger 掛載後再處理進站活動獎勵，
    // 避免 SnackBar 被上一頁 StationSelectionPage 的 messenger 接走。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_handleLimitedTimeEventStationVisit());
    });

    if (!widget.isDimensionalConnection) {
      _startLocationCheckTimer();
    }

    _mascotService = MascotService(stationId: widget.station.id);
    _mascotSubscription = _mascotService.streamMascot().listen((snapshot) {
      if (snapshot.exists && snapshot.data() != null) {
        final data = snapshot.data() as Map<String, dynamic>;

        final lastFeedDate = data['lastFeedDate'] ?? '';
        if (lastFeedDate == _mascotService.todayString) {
          int dailyCount = data['dailyFeeds'] ?? 0;
          if (mounted) {
            setState(() {
              _hasMascotBuff = dailyCount >= AppData.MascotFullLimit;
            });
          }
        } else {
          if (mounted) setState(() => _hasMascotBuff = false);
        }
      } else {
        if (mounted) setState(() => _hasMascotBuff = false);
      }
    });

    if (!widget.isDimensionalConnection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final stationEntryFuture = _initializeInterestPresence();
        unawaited(stationEntryFuture);
        unawaited(_triggerWeatherAfterStationTopic(stationEntryFuture));
      });
    }
  }

  Future<void> _triggerWeatherAfterStationTopic(
    Future<void> stationEntryFuture,
  ) async {
    // 人數與話題沿用原本的初始化 Future；天氣只等待它完成，不參與也不影響
    // 既有進站流程。沿用話題處理完成後再等 3 秒的天氣更新時機。
    await stationEntryFuture;
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!mounted || _routeExitInProgress) return;
    try {
      await _weatherService.triggerStationWeather(widget.station);
    } catch (_) {
      // 天氣情報是非必要進站功能；失敗時不影響聊天室、定位與配對流程。
    }
  }

  Future<void> _initializeInterestPresence() async {
    if (_interestInitializationInProgress || _presenceId != null) return;
    final uid = AppData.stationUser?.uid;
    if (uid == null || uid.isEmpty) return;
    _interestInitializationInProgress = true;
    try {
      _interestEnabled = await _interestService.getBoolSetting(
        uid,
        InterestService.surveyEnabledKey,
      );
      _matchingEnabled =
          _interestEnabled &&
          await _interestService.getBoolSetting(
            uid,
            InterestService.matchingEnabledKey,
          );

      final sessionId =
          '${DateTime.now().microsecondsSinceEpoch}_${widget.station.id}';
      final frequency = _matchingEnabled
          ? await _interestService.getMatchingFrequency(uid)
          : MatchingFrequency.high;
      final entry = await _interestService.enterPresence(
        stationId: widget.station.id,
        sessionId: sessionId,
        categoryIds: _interestEnabled
            ? await _interestService.getSelectedCategories(uid)
            : const <String>{},
        frequency: frequency,
        includeInterests: _interestEnabled,
        matchingEnabled: _matchingEnabled,
        lastMatchAttemptMs: await _interestService.getLastMatchAttemptMs(uid),
      );
      if (entry == null) return;
      if (_routeExitInProgress) {
        // 進站 callable 可能在離站流程開始後才回來；不可把新建的
        // presence 留在站內，直接用同一組 session 資訊補做清除。
        unawaited(
          _interestService.leavePresence(
            stationId: widget.station.id,
            presenceId: entry.presenceId,
            sessionId: sessionId,
          ),
        );
        return;
      }
      if (!mounted) return;
      _presenceLoadFailed = false;
      _presenceId = entry.presenceId;
      _presenceSessionId = sessionId;
      _presenceEnteredAt = DateTime.now();
      setState(() => _matchingSnapshot = entry.snapshot);
      _startInterestRefreshTimers();
      _startMatchingSummaryListener();
      if (_matchingEnabled) _startMatchInboxListener(uid);
      if (_matchingEnabled) _scheduleMatchingTrigger();
    } catch (_) {
      if (mounted) setState(() => _presenceLoadFailed = true);
      // 興趣服務失敗時不影響既有聊天室與定位流程。
    } finally {
      _interestInitializationInProgress = false;
    }
  }

  void _startMatchingSummaryListener() {
    _matchingSummarySubscription?.cancel();
    _matchingSummarySubscription = _interestService
        .watchPublicMatchingSummary(widget.station.id)
        .listen(
          (snapshot) {
            if (!mounted) return;
            setState(() {
              _matchingSnapshot = _preserveTopicVoteState(snapshot);
            });
          },
          onError: (Object error, StackTrace stackTrace) {
            // Rules 或網路短暫失敗時保留最後畫面，避免 snapshot stream
            // 變成 unhandled exception 影響聊天室。
            if (!mounted || _matchingSnapshot != null) return;
            setState(() => _presenceLoadFailed = true);
          },
        );
  }

  void _startMatchInboxListener(String uid) {
    _matchInboxSubscription?.cancel();
    _matchInboxSubscription = _interestService
        .watchMatchInbox(stationId: widget.station.id, uid: uid)
        .listen(
          (result) {
            if (!mounted || result == null) return;
            unawaited(_handleMatchResult(result));
          },
          onError: (Object error, StackTrace stackTrace) {
            // 保留聊天室運作；Rules 或網路恢復後 lifecycle resume 會重建 listener。
          },
        );
  }

  void _startInterestRefreshTimers() {
    _presenceRefreshTimer?.cancel();
    _presenceRefreshTimer = Timer.periodic(
      InterestService.presenceRefreshInterval,
      (_) => unawaited(_refreshPresence()),
    );
  }

  Future<void> _refreshPresence() async {
    final presenceId = _presenceId;
    final sessionId = _presenceSessionId;
    if (presenceId == null || sessionId == null || !_isAppActive) return;
    try {
      await _interestService.refreshPresence(
        stationId: widget.station.id,
        presenceId: presenceId,
        sessionId: sessionId,
      );
    } catch (_) {
      // TTL 會自然使失聯 presence 過期；不重試成高頻請求。
    }
  }

  void _scheduleMatchingTrigger() {
    _matchingTriggerTimer?.cancel();
    if (!_matchingEnabled || !_isAppActive || _matchAttemptedThisSession) {
      return;
    }
    final enteredAt = _presenceEnteredAt;
    if (enteredAt == null) return;
    const delay = Duration(seconds: 5);
    final elapsed = DateTime.now().difference(enteredAt);
    final remaining = elapsed >= delay ? Duration.zero : delay - elapsed;
    _matchingTriggerTimer = Timer(remaining, () {
      unawaited(_triggerMatchingOnce());
    });
  }

  Future<void> _triggerMatchingOnce() async {
    final presenceId = _presenceId;
    final uid = AppData.stationUser?.uid;
    if (presenceId == null ||
        uid == null ||
        !_matchingEnabled ||
        !_isAppActive) {
      return;
    }
    if (_matchAttemptedThisSession) return;
    // 先標記再 await，避免生命週期 callback 或快速返回造成重複 callable。
    _matchAttemptedThisSession = true;
    final surveyEnabled = await _interestService.getBoolSetting(
      uid,
      InterestService.surveyEnabledKey,
    );
    final matchingEnabled = await _interestService.getBoolSetting(
      uid,
      InterestService.matchingEnabledKey,
    );
    if (!surveyEnabled || !matchingEnabled || !mounted || !_isAppActive) {
      return;
    }
    final frequency = await _interestService.getMatchingFrequency(uid);
    if (!await _interestService.canAttemptMatch(uid, frequency)) return;
    // 在 callable 前落本地 cooldown，避免生命週期 callback 或多次返回頁面
    // 造成同一頻率的重複嘗試；Functions 仍會以 transaction 做最後防線。
    await _interestService.markMatchAttempt(uid);
    try {
      final result = await _interestService.requestMatch(
        stationId: widget.station.id,
        presenceId: presenceId,
        frequency: frequency,
      );
      if (!mounted) return;
      await _handleMatchResult(result);
    } catch (_) {
      // 進站只主動嘗試一次；網路失敗時不做高頻重試。
    }
  }

  StationMatchingSnapshot _preserveTopicVoteState(
    StationMatchingSnapshot next,
  ) {
    final previousTopic = _matchingSnapshot?.topic;
    final nextTopic = next.topic;
    if (previousTopic == null ||
        nextTopic == null ||
        previousTopic.topicId != nextTopic.topicId ||
        (!previousTopic.hasVoted && previousTopic.selectedOption == null)) {
      return next;
    }

    return StationMatchingSnapshot(
      activeCount: next.activeCount,
      candidates: next.candidates,
      topCategoryIds: next.topCategoryIds,
      topic: StationTopic(
        topicId: nextTopic.topicId,
        prompt: nextTopic.prompt,
        options: nextTopic.options,
        voteCounts: nextTopic.voteCounts,
        categoryIds: nextTopic.categoryIds,
        expiresAt: nextTopic.expiresAt,
        hasVoted: true,
        selectedOption:
            previousTopic.selectedOption ?? nextTopic.selectedOption,
      ),
    );
  }

  void _handleTopicVoted(
    String topicId,
    String option,
    Map<String, int> voteCounts,
  ) {
    final snapshot = _matchingSnapshot;
    final topic = snapshot?.topic;
    if (!mounted ||
        snapshot == null ||
        topic == null ||
        topic.topicId != topicId) {
      return;
    }
    setState(() {
      _matchingSnapshot = StationMatchingSnapshot(
        activeCount: snapshot.activeCount,
        candidates: snapshot.candidates,
        topCategoryIds: snapshot.topCategoryIds,
        topic: StationTopic(
          topicId: topic.topicId,
          prompt: topic.prompt,
          options: topic.options,
          voteCounts: voteCounts,
          categoryIds: topic.categoryIds,
          expiresAt: topic.expiresAt,
          hasVoted: true,
          selectedOption: option,
        ),
      );
    });
  }

  List<String> _matchCategoryLabels(List<String> categoryIds) {
    return categoryIds
        .map(
          (id) => InterestBank.categories
              .firstWhere(
                (category) => category.id == id,
                orElse: () => InterestCategory(id, id),
              )
              .title,
        )
        .toList(growable: false);
  }

  List<String> _matchTopicPrompts(List<String> questionIds) {
    return questionIds
        .take(3)
        .map((id) => InterestBank.questionById(id)?.prompt ?? '一個可以一起聊聊的興趣話題')
        .toList(growable: false);
  }

  List<String> _matchTopicPreviewLabels(MatchResult result) {
    final labels = <String>[];
    for (final preview in result.topicPreviews.take(3)) {
      final question = InterestBank.questionById(preview.questionId);
      if (question == null) continue;
      final option = question.options.firstWhere(
        (item) => item.id == preview.optionId,
        orElse: () => const InterestOption('', ''),
      );
      if (option.id.isEmpty) continue;
      labels.add('${question.prompt}\n對方選擇「${option.label}」');
    }
    return labels.isNotEmpty
        ? labels
        : _matchTopicPrompts(result.commonQuestionIds);
  }

  Future<void> _handleMatchResult(MatchResult result) async {
    if (!mounted ||
        _routeExitInProgress ||
        result.matchId == null ||
        result.status == 'none') {
      return;
    }

    final matchId = result.matchId!;
    if (result.status == 'rejected') {
      // 對方先拒絕時，不主動關閉本端尚未作答的匹配框；本端仍可自行選擇。
      return;
    }
    if (result.status == 'accepted') {
      if (result.cardData.isEmpty) return;
      if (_shownAcceptedMatchIds.contains(matchId)) return;
      _shownAcceptedMatchIds.add(matchId);
      final uid = AppData.stationUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        try {
          await _contactService.upsertMatchedContact(
            ownerUid: uid,
            cardData: result.cardData,
          );
        } catch (_) {
          _chatMessengerKey.currentState?.showSnackBar(
            const SnackBar(content: Text('已交換呼號，但通訊錄暫時無法更新')),
          );
        }
        try {
          if (await _interestService.hasSeenResonanceCard(uid, matchId)) {
            return;
          }
          await _interestService.markResonanceCardSeen(uid, matchId);
        } catch (_) {
          // SQLite 暫時失敗時仍顯示本次卡片；記憶體集合可避免同頁重複。
        }
      }
      if (mounted && !_routeExitInProgress) {
        await _showResonanceExchangePrompt(result.cardData);
      }
      return;
    }
    if (result.status != 'pending' || _shownMatchPromptIds.contains(matchId)) {
      return;
    }
    if (_matchDialogVisible) {
      _queuedMatchResult = result;
      return;
    }
    _shownMatchPromptIds.add(matchId);
    _matchDialogVisible = true;
    final uid = AppData.stationUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      await _interestService.markMatchAttempt(uid);
    }
    if (!mounted || _routeExitInProgress) return;

    final sharedCategories = _matchCategoryLabels(result.sharedCategoryIds);
    final commonTopics = _matchTopicPreviewLabels(result);
    bool? accepted;
    Timer? matchExpiryTimer;
    BuildContext? matchDialogContext;
    try {
      accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          matchDialogContext = dialogContext;
          final expiresAt = result.expiresAt;
          if (expiresAt != null && matchExpiryTimer == null) {
            final remaining = expiresAt.difference(DateTime.now());
            matchExpiryTimer = Timer(
              remaining > Duration.zero ? remaining : Duration.zero,
              () {
                final activeDialogContext = matchDialogContext;
                if (!_matchDialogVisible ||
                    activeDialogContext == null ||
                    !activeDialogContext.mounted) {
                  return;
                }
                Navigator.of(activeDialogContext).pop();
              },
            );
          }
          return AlertDialog(
            backgroundColor: AppColors.cardBackground,
            title: const Text(
              '遇見了頻率相近的人',
              style: TextStyle(color: AppColors.titleText),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '雙方都同意交換呼號後，才會顯示對方資料。',
                    style: TextStyle(color: AppColors.bodyText),
                  ),
                  if (sharedCategories.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text(
                      '共同興趣',
                      style: TextStyle(
                        color: AppColors.titleText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: sharedCategories
                          .map(
                            (label) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.backgroundDark,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppColors.primaryBlue.withOpacity(.55),
                                ),
                              ),
                              child: Text(
                                label,
                                style: const TextStyle(
                                  color: AppColors.bodyText,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ],
                  if (commonTopics.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text(
                      '對方回答過的話題',
                      style: TextStyle(
                        color: AppColors.titleText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...commonTopics.map(
                      (prompt) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          '・$prompt',
                          style: const TextStyle(color: AppColors.bodyText),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('先不用'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('同意交換'),
              ),
            ],
          );
        },
      );
      if (!mounted || accepted == null) return;
      // showDialog 已經在這裡關閉；後續回應結果不可再 pop root route，
      // 否則按「先不用」會連聊天室一起退出到站點選擇頁。
      _matchDialogVisible = false;
      try {
        final response = await _interestService.respondToMatch(
          stationId: widget.station.id,
          matchId: matchId,
          accept: accepted,
        );
        if (mounted && !_routeExitInProgress) {
          if (accepted && response.status == 'pending') {
            _chatMessengerKey.currentState?.showSnackBar(
              const SnackBar(content: Text('等待對方回應')),
            );
          }
          await _handleMatchResult(response);
        }
      } catch (_) {
        _shownMatchPromptIds.remove(matchId);
        if (mounted) {
          _chatMessengerKey.currentState?.showSnackBar(
            const SnackBar(content: Text('交換回應暫時送不出去，請稍後再試')),
          );
        }
      }
    } finally {
      matchExpiryTimer?.cancel();
      _matchDialogVisible = false;
      final queued = _queuedMatchResult;
      _queuedMatchResult = null;
      if (mounted && queued != null) {
        unawaited(_handleMatchResult(queued));
      }
    }
  }

  void _showResonanceCard(Map<String, dynamic> cardData) {
    if (cardData.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ResonanceCard(data: cardData, messenger: messenger),
      ),
    );
  }

  Future<void> _showResonanceExchangePrompt(
    Map<String, dynamic> cardData,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('呼號交換完成'),
          content: const Text('雙方都同意交換呼號，可以到荒野通訊局透過呼號寄信給對方。'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('查看對方興趣小卡'),
            ),
          ],
        ),
      ),
    );
    if (mounted && !_routeExitInProgress) _showResonanceCard(cardData);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 捕捉當前頁面路由
    _currentRoute = ModalRoute.of(context)!;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppActive = state == AppLifecycleState.resumed;
    if (_routeExitInProgress) return;

    if (_isAppActive) {
      if (!widget.isDimensionalConnection) {
        if (_isLocationCheckInProgress) {
          _revalidateAfterCurrentLocation = true;
        }
        _startLocationCheckTimer();
      }
      if (_presenceId != null) {
        _startMatchingSummaryListener();
        final uid = AppData.stationUser?.uid;
        if (_matchingEnabled && uid != null && uid.isNotEmpty) {
          _startMatchInboxListener(uid);
        }
        _startInterestRefreshTimers();
        _scheduleMatchingTrigger();
        unawaited(_refreshPresence());
      }
    } else {
      _revalidateAfterCurrentLocation = false;
      _locationCheckTimer?.cancel();
      _locationCheckTimer = null;
      _presenceRefreshTimer?.cancel();
      _presenceRefreshTimer = null;
      _matchingSummarySubscription?.cancel();
      _matchingSummarySubscription = null;
      _matchInboxSubscription?.cancel();
      _matchInboxSubscription = null;
      _matchingTriggerTimer?.cancel();
      _matchingTriggerTimer = null;
      _clearOutOfRangeState();
    }
  }

  Future<void> _leaveInterestPresenceOnce() {
    final existing = _presenceLeaveFuture;
    if (existing != null) return existing;
    final presenceId = _presenceId;
    final sessionId = _presenceSessionId;
    _presenceId = null;
    _presenceSessionId = null;
    _presenceRefreshTimer?.cancel();
    _presenceRefreshTimer = null;
    if (presenceId == null || sessionId == null) {
      return _presenceLeaveFuture = Future<void>.value();
    }
    return _presenceLeaveFuture = _interestService.leavePresence(
      stationId: widget.station.id,
      presenceId: presenceId,
      sessionId: sessionId,
    );
  }

  void _stopStationResources() {
    if (_stationResourcesStopped) return;
    _stationResourcesStopped = true;
    _isAppActive = false;
    _revalidateAfterCurrentLocation = false;
    _locationCheckTimer?.cancel();
    _locationCheckTimer = null;
    _outOfRangeTimer?.cancel();
    _outOfRangeTimer = null;
    _presenceRefreshTimer?.cancel();
    _presenceRefreshTimer = null;
    _matchingTriggerTimer?.cancel();
    _matchingTriggerTimer = null;
    _matchingSummarySubscription?.cancel();
    _matchingSummarySubscription = null;
    _matchInboxSubscription?.cancel();
    _matchInboxSubscription = null;
    countdownTimer?.cancel();
    countdownTimer = null;
    _dimensionalTimer?.cancel();
    _dimensionalTimer = null;
    _summonTimer?.cancel();
    _summonTimer = null;
    _feastTicker?.cancel();
    _feastTicker = null;
    _weatherStatusExpiryTimer?.cancel();
    _weatherStatusExpiryTimer = null;
    _deferredInitializationTimer?.cancel();
    _deferredInitializationTimer = null;
    unawaited(_stationStatusSubscription?.cancel());
    _stationStatusSubscription = null;
    unawaited(_messageSubscription?.cancel());
    _messageSubscription = null;
    unawaited(_mascotSubscription?.cancel());
    _mascotSubscription = null;
    unawaited(_radioService.disposeStudioAudio());
  }

  Future<void> _leaveAndPop([Object? result]) async {
    if (_routeExitInProgress) return;
    _routeExitInProgress = true;
    _stopStationResources();
    if (mounted) setState(() {});
    final presenceLeaveFuture = _leaveInterestPresenceOnce();
    if (Navigator.canPop(context)) Navigator.of(context).pop(result);
    await presenceLeaveFuture;
  }

  Future<void> _leaveAndRemoveChatRoute() async {
    if (_routeExitInProgress) return;
    final navigator = Navigator.of(context);
    final chatRoute = _currentRoute;
    _routeExitInProgress = true;
    _stopStationResources();
    if (mounted) setState(() {});
    final presenceLeaveFuture = _leaveInterestPresenceOnce();
    if (navigator.mounted && chatRoute.isActive) {
      navigator.removeRoute(chatRoute);
    }
    await presenceLeaveFuture;
  }

  void _handleWikiEditorVisibilityChanged(bool isVisible) {
    if (!mounted) return;
    _isWikiEditorFlowActive = isVisible;
  }

  // 安全退出方法
  void _exitSafely() {
    if (!mounted) return;
    if (_isWikiEditorFlowActive) {
      // Wiki 編輯頁位於聊天室 route 上方；直接移除下層聊天室，
      // 保留使用者尚未送出的 Wiki 內容與目前鍵盤／捲動狀態。
      unawaited(_leaveAndRemoveChatRoute());
      return;
    }
    // 先關閉 ChatRoomPage 上方的 Dialog / BottomSheet，再由同一條離站流程退出。
    Navigator.of(context).popUntil((route) => route == _currentRoute);
    unawaited(_leaveAndPop());
  }

  GlobalKey? _visibleMessageAnchor() {
    final viewport = _messageViewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.attached) return null;
    final viewportTop = viewport.localToGlobal(Offset.zero).dy;
    final viewportBottom = viewportTop + viewport.size.height;
    for (final message in _cachedMessages) {
      final key = _messageItemKeys[message.messageId];
      final box = key?.currentContext?.findRenderObject();
      if (key == null || box is! RenderBox || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top < viewportBottom && top + box.size.height > viewportTop) {
        return key;
      }
    }
    return null;
  }

  void _loadStream({bool isLoadingMore = false}) {
    final previousSubscription = _messageSubscription;
    _messageSubscription = null;
    if (previousSubscription != null) {
      unawaited(previousSubscription.cancel());
    }
    if (!isLoadingMore) {
      _messagesLoading = true;
      _messagesError = null;
    }
    // 快取與雲端可能先後送出進站訊息；首次同步完成前都維持在底部。
    var snapshotFromCache = false;
    _messageSubscription = _chatroomService
        .readMessages(
          _messageLimit,
          onSnapshot: isLoadingMore
              ? null
              : (isFromCache) => snapshotFromCache = isFromCache,
        )
        .listen(
          (messages) {
            if (!mounted) return;
            final isInitialSnapshot = !isLoadingMore && !_initialMessagesSynced;
            final hadMessages = _cachedMessages.isNotEmpty;
            final previousIds = _cachedMessages
                .map((message) => message.messageId)
                .toSet();
            final newMessages = hadMessages && !isLoadingMore
                ? messages
                      .where(
                        (message) => !previousIds.contains(message.messageId),
                      )
                      .toList(growable: false)
                : const <ChatMessage>[];
            final ownUid = AppData.stationUser?.uid;
            final sentByMe =
                ownUid != null &&
                newMessages.any((message) => message.senderId == ownUid);
            final alignInitialBottom =
                isInitialSnapshot && !_initialChatScrollTouched && !sentByMe;
            final preserveIncoming =
                !alignInitialBottom &&
                !sentByMe &&
                !isLoadingMore &&
                newMessages.isNotEmpty &&
                _scrollController.hasClients;
            final anchor = preserveIncoming ? _visibleMessageAnchor() : null;
            final currentIds = messages
                .map((message) => message.messageId)
                .toSet();
            _messageItemKeys.removeWhere((id, _) => !currentIds.contains(id));
            for (final message in messages) {
              _messageItemKeys.putIfAbsent(message.messageId, GlobalKey.new);
            }
            if (alignInitialBottom) {
              _scrollController.clearPreservation();
            } else if (preserveIncoming) {
              _scrollController.preserveAt(anchor);
            } else if (sentByMe || isLoadingMore) {
              _scrollController.clearPreservation();
            }
            _seenTopicAnnouncementIds.addAll(
              messages
                  .where(_isStationTopicAnnouncement)
                  .map((message) => message.messageId),
            );
            setState(() {
              _cachedMessages = messages;
              _messagesLoading = false;
              _isLoadingMoreMessages = false;
              _hasMoreMessages = messages.length >= _messageLimit;
              _messagesError = null;
            });
            if (isInitialSnapshot) {
              _startDeferredStationInitialization();
            }
            if (isInitialSnapshot && !snapshotFromCache) {
              _initialMessagesSynced = true;
            }

            if (alignInitialBottom && messages.isNotEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted ||
                    _initialChatScrollTouched ||
                    !_scrollController.hasClients) {
                  return;
                }
                if (_scrollController.position.pixels > 0.5) {
                  _scrollController.jumpTo(0);
                }
              });
            } else if (sentByMe) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !_scrollController.hasClients) return;
                final position = _scrollController.position;
                if (position.pixels > 0) {
                  _scrollController.animateTo(
                    0,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                  );
                }
              });
            } else if (isLoadingMore) {
              // reverse list 載入舊訊息時，保留載入前的 offset。
              // 不能直接跳到新的 maxScrollExtent，否則目前看到的訊息
              // 會瞬間往下移，使用者也會被直接帶到新增訊息的最上方。
              final offsetBeforeLoadMore = _messageScrollOffsetBeforeLoadMore;
              _messageScrollOffsetBeforeLoadMore = null;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !_scrollController.hasClients) return;
                final position = _scrollController.position;
                if (offsetBeforeLoadMore == null) return;
                final targetOffset = offsetBeforeLoadMore.clamp(
                  0.0,
                  position.maxScrollExtent,
                );
                if ((position.pixels - targetOffset).abs() > 0.5) {
                  _scrollController.jumpTo(targetOffset);
                }
              });
            } else if (preserveIncoming) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _scrollController.clearPreservation();
                if (!mounted || !_scrollController.hasClients) return;
                final isAtBottom = _scrollController.position.pixels <= 1;
                if (_isBottom != isAtBottom) {
                  setState(() => _isBottom = isAtBottom);
                }
              });
            }
            // 話題與投票數由公開摘要 listener 即時提供；聊天室訊息仍沿用
            // 既有 message stream，不另外呼叫 matching summary。
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!mounted) return;
            setState(() {
              _messagesLoading = false;
              _isLoadingMoreMessages = false;
              _messagesError = error;
            });
            if (!isLoadingMore) {
              _startDeferredStationInitialization();
            }
          },
        );
  }

  bool _isStationTopicAnnouncement(ChatMessage message) {
    return message.senderId == 'system_mascot' &&
        message.senderTitle == '站點燈塔' &&
        message.senderImgUrl ==
            'https://firebasestorage.googleapis.com/v0/b/near-6dcb3.firebasestorage.app/o/resources%2Fmascot.png?alt=media&token=0fa7238f-53c9-42da-a1ec-ee05ada99182' &&
        message.text.startsWith('大家來聊聊這個話題吧！');
  }

  Future<Map<String, dynamic>> _loadChatInventory() async {
    final uid = AppData.stationUser?.uid;
    if (uid == null || uid.isEmpty) return <String, dynamic>{};
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    _chatUserData = snapshot.data() ?? <String, dynamic>{};
    final inventory = Map<String, dynamic>.from(
      _chatUserData['inventory'] as Map? ?? const <String, dynamic>{},
    );
    _chatInventory = inventory;
    if (mounted) setState(() {});
    return inventory;
  }

  Future<Map<String, dynamic>> _getChatInventoryOnce() {
    return _chatInventoryFuture ??= _loadChatInventory();
  }

  void _updateCachedInventory(String key, int nextCount) {
    if (nextCount <= 0) {
      _chatInventory.remove(key);
    } else {
      _chatInventory[key] = nextCount;
    }
  }

  void _invalidateChatInventoryCache() {
    _chatInventoryFuture = Future<Map<String, dynamic>>.value(_chatInventory);
  }

  Future<void> _handleLimitedTimeEventStationVisit() async {
    // 次元連結不是實際抵達站點，不計入站點走訪與活動進站掉落。
    if (widget.isDimensionalConnection) return;

    final userId = AppData.stationUser?.uid ?? '';
    if (userId.isEmpty) return;

    final rewards = await LimitedTimeEventManager.instance.handleStationVisit(
      userId: userId,
      stationId: widget.station.id,
    );

    if (!mounted || rewards.isEmpty) return;
    _showChatMessage('獲得活動素材：${rewards.displayText}');
  }

  void _loadMoreMessages() {
    if (_isLoadingMoreMessages || !_hasMoreMessages) return;
    if (_scrollController.hasClients) {
      _messageScrollOffsetBeforeLoadMore = _scrollController.position.pixels;
    }
    _isLoadingMoreMessages = true;
    _messageLimit += 20;
    _loadStream(isLoadingMore: true);
  }

  void _startDimensionalTimer() {
    _dimensionalTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final now = DateTime.now();
      if (now.isAfter(widget.dimensionalEndTime!)) {
        timer.cancel();
        _forceExitDimensional();
      } else {
        setState(() {
          _dimensionalSecondsLeft = widget.dimensionalEndTime!
              .difference(now)
              .inSeconds;
        });
      }
    });
  }

  void _forceExitDimensional() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground, // 💡 統一改用質感深色卡片背景
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.0),
        ), // 💡 採用圓潤 20.0 圓角
        title: const Text(
          '連結中斷',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: const Text(
          '今日的次元連結時間 (${AppData.DimTime}分鐘) 已耗盡，靈魂即將歸位。',
          style: TextStyle(color: AppColors.bodyText),
        ),
        actions: [
          TextButton(
            onPressed: () {
              _exitSafely();
            },
            child: const Text(
              '確認',
              style: TextStyle(
                color: AppColors.accentPink, // 💡 使用代表溫馨情感的暖橘粉色
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _startLocationCheckTimer() {
    if (!_isAppActive || widget.isDimensionalConnection) return;
    if (_locationCheckTimer?.isActive ?? false) return;

    unawaited(_checkUserLocation());
    _locationCheckTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      unawaited(_checkUserLocation());
    });
  }

  Future<void> _checkUserLocation({bool confirmOutOfRange = false}) async {
    if (_isLocationCheckInProgress ||
        !_isAppActive ||
        widget.isDimensionalConnection ||
        (_isRegionalEventFlowActive || _isDiaryFlowActive)) {
      return;
    }

    _isLocationCheckInProgress = true;
    try {
      final pos = await LocationService.getCurrentPosition();
      if (!mounted ||
          !_isAppActive ||
          widget.isDimensionalConnection ||
          (_isRegionalEventFlowActive || _isDiaryFlowActive)) {
        return;
      }

      if (pos == null) {
        // 無法取得第二筆定位時不把「未知」誤判成離站，稍後再次確認。
        if (confirmOutOfRange && _isOutOfRange) {
          _startOutOfRangeConfirmation();
        }
        return;
      }

      final distance = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        widget.station.lat,
        widget.station.lon,
      );
      final isOutside = distance > widget.station.radius;

      if (!isOutside) {
        _clearOutOfRangeState();
        return;
      }

      if (confirmOutOfRange && _isOutOfRange) {
        _exitSafely();
        return;
      }

      if (!_isOutOfRange) {
        _startOutOfRangeConfirmation();
      }
    } finally {
      _isLocationCheckInProgress = false;
      if (_revalidateAfterCurrentLocation &&
          mounted &&
          _isAppActive &&
          !widget.isDimensionalConnection &&
          !(_isRegionalEventFlowActive || _isDiaryFlowActive)) {
        _revalidateAfterCurrentLocation = false;
        unawaited(_checkUserLocation());
      }
    }
  }

  void _startOutOfRangeConfirmation() {
    if (!mounted ||
        !_isAppActive ||
        _isRegionalEventFlowActive ||
        _isDiaryFlowActive) {
      return;
    }

    _outOfRangeTimer?.cancel();
    setState(() {
      _isOutOfRange = true;
      _isConfirmingOutOfRange = false;
      _outOfRangeCountdown = 10;
    });

    _outOfRangeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted ||
          !_isAppActive ||
          (_isRegionalEventFlowActive || _isDiaryFlowActive)) {
        timer.cancel();
        return;
      }

      if (_outOfRangeCountdown > 1) {
        setState(() => _outOfRangeCountdown--);
        return;
      }

      timer.cancel();
      setState(() {
        _outOfRangeCountdown = 0;
        _isConfirmingOutOfRange = true;
      });
      unawaited(_checkUserLocation(confirmOutOfRange: true));
    });
  }

  void _clearOutOfRangeState() {
    _outOfRangeTimer?.cancel();
    _outOfRangeTimer = null;

    final hadVisibleState = _isOutOfRange || _isConfirmingOutOfRange;
    _isOutOfRange = false;
    _isConfirmingOutOfRange = false;
    _outOfRangeCountdown = 10;

    if (hadVisibleState && mounted) {
      setState(() {});
    }
  }

  void _startCountdown() {
    setState(() {
      isCountdownActive = true;
      countdownSeconds = 5;
    });

    countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        countdownSeconds--;
      });

      if (countdownSeconds <= 0) {
        timer.cancel();
        setState(() {
          isCountdownActive = false;
        });
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    if (isCountdownActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please wait $countdownSeconds seconds.'),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() {
      _isSending = true;
    });
    _textController.clear();
    FocusScope.of(context).unfocus();
    _startCountdown();

    try {
      final user = AppData.stationUser!;

      // 聊天室進入時已啟動一次 inventory/user data 讀取；等待同一個
      // Future，避免每次發送一般訊息時再次讀取 users/{uid}。
      await _getChatInventoryOnce();
      final currentTitle = _selectedTitle(_chatUserData);
      final currentAvatar = _selectedAvatar(_chatUserData);
      final currentBadge = _selectedBadge(_chatUserData);

      await _chatroomService.createMessage(
        senderId: user.uid,
        text: text,
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
        senderTitle: currentTitle,
        senderAvatar: currentAvatar,
        senderBadge: currentBadge,
      );

      await LimitedTimeEventManager.instance.recordSocialAction(
        action: LimitedTimeEventSocialAction.chatMessage,
        userId: user.uid,
        stationId: widget.station.id,
      );

      AchievementService.trackProgress(achievementId: 'chat_count', count: 1);
    } catch (e) {
      debugPrint("Error sending message: $e");
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to send message.')));
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  Future<void> _showPlusMenu() async {
    final buttonContext = _plusButtonKey.currentContext;
    if (buttonContext == null) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final rect = topLeft & box.size;

    final action = await showMenu<String>(
      context: context,
      color: AppColors.cardBackground,
      elevation: 10,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      // 將單一功能選單固定在整個輸入列上方，並與「+」保留間距。
      // showMenu 會以 position 的垂直中心定位，所以使用按鈕上方的虛擬錨點。
      position: RelativeRect.fromRect(
        Rect.fromLTWH(
          rect.left,
          (rect.top - 78).clamp(8.0, overlay.size.height),
          rect.width,
          1,
        ),
        Offset.zero & overlay.size,
      ),
      items: [
        if (LimitedTimeEventManager.instance.allows(
          '2026_halloween',
          LimitedTimeEventAccess.activeFeature,
        ))
          const PopupMenuItem<String>(
            value: 'halloween_trick_or_treat',
            child: Row(
              children: [
                Icon(Icons.nightlight_round, color: Color(0xFFE5B16F)),
                SizedBox(width: 10),
                Text('不給糖就搗蛋', style: TextStyle(color: AppColors.titleText)),
              ],
            ),
          ),
        PopupMenuItem<String>(
          value: 'diary_share',
          child: Row(
            children: [
              Icon(Icons.auto_stories_outlined, color: AppColors.primaryBlue),
              SizedBox(width: 10),
              Text('分享旅行日記', style: TextStyle(color: AppColors.titleText)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'rv_invitation',
          child: Row(
            children: [
              Icon(
                Icons.airport_shuttle_outlined,
                color: AppColors.primaryBlue,
              ),
              SizedBox(width: 10),
              Text('發送房車邀請', style: TextStyle(color: AppColors.titleText)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'guardian_blessing',
          child: Row(
            children: [
              Icon(Icons.redeem_rounded, color: Color(0xFFD7B56D)),
              SizedBox(width: 10),
              Text('發送守護神祝福', style: TextStyle(color: AppColors.titleText)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'collectable',
          child: Row(
            children: [
              Icon(
                Icons.collections_bookmark_rounded,
                color: Color(0xFF79D4CF),
              ),
              SizedBox(width: 10),
              Text('收藏品', style: TextStyle(color: AppColors.titleText)),
            ],
          ),
        ),
      ],
    );
    if (action == 'halloween_trick_or_treat' && mounted) {
      await _sendHalloweenTrickOrTreat();
    } else if (action == 'diary_share' && mounted) {
      await _sendDiaryShare();
    } else if (action == 'rv_invitation' && mounted) {
      await _sendRVInvitation();
    } else if (action == 'guardian_blessing' && mounted) {
      await _openGuardianBlessingComposer();
    } else if (action == 'collectable' && mounted) {
      await _openCollectableComposer();
    }
  }

  HalloweenLimitedTimeEvent? get _halloweenEvent {
    final module = LimitedTimeEventManager.instance.getById('2026_halloween');
    return module is HalloweenLimitedTimeEvent ? module : null;
  }

  Future<void> _sendHalloweenTrickOrTreat() async {
    final event = _halloweenEvent;
    final userId = AppData.stationUser?.uid;
    if (event == null ||
        userId == null ||
        !LimitedTimeEventManager.instance.allows(
          event.limitedTimeEventConfig.id,
          LimitedTimeEventAccess.activeFeature,
        ) ||
        _isSending) {
      return;
    }
    if (isCountdownActive) {
      _showChatMessage('請稍候 $countdownSeconds 秒再發送訊息。');
      return;
    }
    try {
      if (await event.service.hasSentTrickOrTreatMessage(
        userId: userId,
        stationId: widget.station.id,
      )) {
        if (mounted) _showChatMessage('今天已經在這個站點發送過不給糖就搗蛋了。');
        return;
      }
    } catch (error) {
      if (mounted) {
        _showChatMessage(error.toString().replaceFirst('Exception: ', ''));
      }
      return;
    }
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: const Text(
          '「不給糖就搗蛋」',
          style: TextStyle(color: AppColors.titleText),
        ),
        content: const Text(
          '其他旅人可以選擇「給糖」或「搗蛋」，可以從其他玩家手上獲得糖果，或是任由他們惡搞聊天室～',
          style: TextStyle(color: AppColors.bodyText, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('發送'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isSending = true);
    _startCountdown();
    try {
      await event.service.createTrickOrTreatMessage(
        userId: userId,
        stationId: widget.station.id,
      );
    } catch (error) {
      if (mounted) {
        _showChatMessage(error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _respondToHalloweenMessage(
    ChatMessage message,
    String response,
  ) async {
    final event = _halloweenEvent;
    if (event == null ||
        _respondingHalloweenMessageIds.contains(message.messageId)) {
      return;
    }
    setState(() => _respondingHalloweenMessageIds.add(message.messageId));
    try {
      final result = await event.service.respond(
        stationId: widget.station.id,
        messageId: message.messageId,
        response: response,
      );
      if (!mounted) return;
      setState(() => _respondedHalloweenMessageIds.add(message.messageId));
      if (response == 'give') {
        _updateCachedInventory(
          HalloweenConfig.redCandyId,
          (result['redCandy'] as num?)?.toInt() ?? 0,
        );
        _showChatMessage('已送出 1 顆紅色糖果。');
      } else {
        _showChatMessage('萬聖幽靈正在惡搞這個聊天室');
      }
    } catch (error) {
      if (mounted) {
        _showChatMessage(error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(
          () => _respondingHalloweenMessageIds.remove(message.messageId),
        );
      }
    }
  }

  Future<void> _sendDiaryShare() async {
    final user = AppData.stationUser;
    if (user == null || _isSending) return;
    if (isCountdownActive) {
      _showChatMessage('請稍候 $countdownSeconds 秒再發送訊息。');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: const Text(
          '分享旅行日記？',
          style: TextStyle(color: AppColors.titleText),
        ),
        content: const Text(
          '任何人都能透過本站聊天室查看你的日記，確認分享你的旅行日記到聊天室？',
          style: TextStyle(color: AppColors.bodyText, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('確認分享'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSending = true);
    _startCountdown();
    try {
      await _getChatInventoryOnce();
      await _chatroomService.createMessage(
        senderId: user.uid,
        text: '來看看我的旅行日記吧！',
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
        senderTitle: _selectedTitle(_chatUserData),
        senderAvatar: _selectedAvatar(_chatUserData),
        senderBadge: _selectedBadge(_chatUserData),
        messageType: ChatMessage.diaryShareType,
      );
    } catch (_) {
      if (mounted) _showChatMessage('分享旅行日記失敗，請稍後再試。');
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _sendRVInvitation() async {
    final user = AppData.stationUser;
    if (user == null || _isSending) return;
    if (isCountdownActive) {
      _showChatMessage('請稍候 $countdownSeconds 秒再發送訊息。');
      return;
    }

    var selectedInvitation = '';
    final invitation = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: const Text(
            '發送房車邀請？',
            style: TextStyle(color: AppColors.titleText),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '任何人都能透過本站聊天室進入你的房車。',
                  style: TextStyle(color: AppColors.bodyText, height: 1.5),
                ),
                const SizedBox(height: 16),
                InputDecorator(
                  decoration: const InputDecoration(
                    labelText: '邀請函內容',
                    labelStyle: TextStyle(color: AppColors.bodyText),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white24),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: AppColors.primaryBlue),
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedInvitation,
                      isExpanded: true,
                      dropdownColor: AppColors.cardBackground,
                      style: const TextStyle(color: AppColors.titleText),
                      items: <String>['', ...ChatMessage.rvInvitationOptions]
                          .map((value) {
                            return DropdownMenuItem<String>(
                              value: value,
                              child: Text(
                                value.isEmpty ? '無' : value,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          })
                          .toList(growable: false),
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() => selectedInvitation = value);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, selectedInvitation),
              child: const Text('確認發送'),
            ),
          ],
        ),
      ),
    );
    if (invitation == null || !mounted) return;

    setState(() => _isSending = true);
    _startCountdown();
    try {
      await _getChatInventoryOnce();
      await _chatroomService.createMessage(
        senderId: user.uid,
        text: '歡迎參觀我的房車',
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
        senderTitle: _selectedTitle(_chatUserData),
        senderAvatar: _selectedAvatar(_chatUserData),
        senderBadge: _selectedBadge(_chatUserData),
        messageType: ChatMessage.rvInvitationType,
        rvInvitationText: invitation.isEmpty ? null : invitation,
      );
    } catch (_) {
      if (mounted) _showChatMessage('發送房車邀請失敗，請稍後再試。');
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _openGuardianBlessingComposer() async {
    final user = AppData.stationUser;
    if (user == null) return;

    try {
      final inventory = await _getChatInventoryOnce();
      final options = <_BlessingGiftOption>[];
      for (final guardian in GuardianDictionary.all) {
        final itemId = '[item]guardian_token_${guardian.id}';
        final count = (inventory[itemId] as num?)?.toInt() ?? 0;
        if (count > 0) {
          options.add(
            _BlessingGiftOption(
              guardian: guardian,
              token: InventoryDictionary.get(itemId),
              count: count,
            ),
          );
        }
      }
      if (!mounted) return;
      if (options.isEmpty) {
        _showChatMessage('目前沒有可送出的守護神信物。');
        return;
      }

      final selection = await showDialog<_BlessingSelection>(
        context: context,
        builder: (_) => _GuardianBlessingComposerDialog(options: options),
      );
      if (selection == null || !mounted) return;
      await _sendGuardianBlessing(selection);
    } catch (error) {
      if (!mounted) return;
      _showChatMessage('載入信物失敗：$error');
    }
  }

  Future<void> _openCollectableComposer() async {
    final user = AppData.stationUser;
    if (user == null || _isSending) return;
    try {
      final inventory = await _getChatInventoryOnce();
      final collectables = inventory.entries
          .where(
            (entry) =>
                entry.key.startsWith(CollectableRef.inventoryPrefix) &&
                entry.value is num &&
                (entry.value as num).toInt() > 0,
          )
          .map((entry) => MapEntry(entry.key, (entry.value as num).toInt()))
          .toList(growable: false);
      if (!mounted) return;
      if (collectables.isEmpty) {
        _showChatMessage('目前沒有可展示的收藏品。');
        return;
      }

      final refs = collectables
          .map((entry) => CollectableRef.parse(entry.key))
          .where((ref) => ref.isArtifactBacked)
          .map((ref) => ref.artifactId!)
          .toSet();
      final byId = await _radioService.getArtifacts(refs);
      final artifacts = <String, CraftedArtifact>{};
      for (final entry in collectables) {
        final ref = CollectableRef.parse(entry.key);
        final artifact = ref.artifactId == null ? null : byId[ref.artifactId];
        if (artifact != null) artifacts[entry.key] = artifact;
      }
      final sortedCollectables = InventoryPage.sortCollectables(
        collectables,
        inventoryKeyOf: (entry) => entry.key,
        chineseNameOf: (entry) => artifacts[entry.key]?.name ?? entry.key,
      );
      if (!mounted) return;
      final result = await showDialog<CollectablePickerResult>(
        context: context,
        builder: (_) => CollectablePickerDialog(
          collectables: sortedCollectables,
          artifacts: artifacts,
        ),
      );
      if (result == null || !mounted) return;
      if (result.action == CollectablePickerAction.share) {
        await _sendCollectable(result.inventoryKey, result.artifact);
      } else {
        await _startFeast(result.inventoryKey);
      }
    } catch (error) {
      if (mounted) _showChatMessage('載入收藏品失敗：$error');
    }
  }

  Future<void> _sendCollectable(
    String inventoryKey,
    CraftedArtifact? selectedArtifact,
  ) async {
    final user = AppData.stationUser;
    if (user == null || _isSending) return;
    final artifact = selectedArtifact;
    if (artifact == null) {
      _showChatMessage('這件收藏品的資訊尚未載入完成。');
      return;
    }
    setState(() => _isSending = true);
    try {
      await _chatroomService.createCollectableMessage(
        senderId: user.uid,
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
        senderTitle: _selectedTitle(_chatUserData),
        senderAvatar: _selectedAvatar(_chatUserData),
        senderBadge: _selectedBadge(_chatUserData),
        collectableKey: inventoryKey,
        artifact: artifact,
      );
    } catch (error) {
      if (mounted)
        _showChatMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _startFeast(String inventoryKey) async {
    final user = AppData.stationUser;
    if (user == null || _isSending) return;
    final ref = CollectableRef.parse(inventoryKey);
    if (ref.craftType != 'brew') return;
    setState(() => _isSending = true);
    try {
      final artifact = await _chatroomService.createFeast(
        senderId: user.uid,
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
        senderTitle: _selectedTitle(_chatUserData),
        senderAvatar: _selectedAvatar(_chatUserData),
        senderBadge: _selectedBadge(_chatUserData),
        collectableKey: inventoryKey,
      );
      final current = (_chatInventory[inventoryKey] as num?)?.toInt() ?? 0;
      _updateCachedInventory(inventoryKey, current - 1);
      _invalidateChatInventoryCache();
      try {
        await _radioService.removeArtifactCache(artifact.id);
      } catch (cacheError) {
        // Firestore transaction 已成功；本地 cache 清理失敗不回滾記憶體 inventory。
        debugPrint(
          '[ChatRoom] remove local artifact cache failed: $cacheError',
        );
      }
    } catch (error) {
      if (mounted)
        _showChatMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  String? _selectedTitle(Map<String, dynamic>? data) {
    final titles = data?['titles'] as List? ?? const <dynamic>[];
    for (final value in titles) {
      final text = value.toString();
      if (text.startsWith('[selected]'))
        return text.replaceFirst('[selected]', '');
    }
    return null;
  }

  String? _selectedAvatar(Map<String, dynamic>? data) {
    final avatars = data?['avatars'] as List? ?? const <dynamic>[];
    for (final value in avatars) {
      final text = value.toString();
      if (text.startsWith('[selected]'))
        return text.replaceFirst('[selected]', '');
    }
    return null;
  }

  String? _selectedBadge(Map<String, dynamic>? data) {
    return BadgeService.selectedBadgeId(data);
  }

  Future<void> _sendGuardianBlessing(_BlessingSelection selection) async {
    if (_isSending) return;
    final user = AppData.stationUser;
    if (user == null) return;

    setState(() => _isSending = true);

    try {
      // 守護神祝福也是聊天室訊息，因此一併保存發送當下裝備的稱號與英靈。
      await _chatroomService.createGuardianBlessing(
        senderId: user.uid,
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
        senderTitle: _selectedTitle(_chatUserData),
        senderAvatar: _selectedAvatar(_chatUserData),
        senderBadge: _selectedBadge(_chatUserData),
        guardianId: selection.guardian.id,
        tokenItemId: selection.token.id,
        blessingText: selection.blessingText,
      );

      final current =
          (_chatInventory[selection.token.id] as num?)?.toInt() ?? 0;
      _updateCachedInventory(selection.token.id, current - 1);
      _invalidateChatInventoryCache();

      if (!mounted) return;
    } catch (error) {
      if (!mounted) return;
      _showChatMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _claimGuardianBlessing(ChatMessage message) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null || message.messageId.isEmpty) return;
    if (message.senderId == uid) {
      _showChatMessage('不能收下自己送出的祝福。');
      return;
    }
    if (message.isClaimedBy(uid)) return;
    if (message.isClaimed) {
      _showChatMessage('這份祝福已被其他過客收下。');
      return;
    }
    if (_claimingBlessingIds.contains(message.messageId)) return;
    setState(() => _claimingBlessingIds.add(message.messageId));
    try {
      await _chatroomService.claimGuardianBlessing(
        messageId: message.messageId,
        receiverId: uid,
      );
      if (!mounted) return;
      await _showClaimedBlessingDialog(message);
    } catch (error) {
      if (!mounted) return;
      _showChatMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) {
        setState(() => _claimingBlessingIds.remove(message.messageId));
      }
    }
  }

  Future<void> _showClaimedBlessingDialog(ChatMessage message) async {
    if (!mounted) return;

    final guardianId = message.guardianId ?? '';
    GuardianInfo? guardian;
    try {
      guardian = guardianId.isEmpty ? null : GuardianDictionary.get(guardianId);
    } catch (_) {
      guardian = null;
    }

    final token = InventoryDictionary.get(
      message.tokenItemId ?? '[item]guardian_token_$guardianId',
    );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0x66D7B56D)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 82,
                height: 82,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.backgroundDark,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0x66D7B56D)),
                ),
                child: token.imagePath.isEmpty
                    ? const Icon(
                        Icons.redeem_rounded,
                        color: Color(0xFFD7B56D),
                        size: 42,
                      )
                    : Image.asset(
                        token.imagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.redeem_rounded,
                          color: Color(0xFFD7B56D),
                          size: 42,
                        ),
                      ),
              ),
              const SizedBox(height: 16),
              Text(
                '收到${guardian?.nameZh ?? '守護神'}的祝福',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFD7B56D),
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message.blessingText ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 15,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('收下這份心意'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showChatMessage(String message) {
    final normalizedMessage = message.trim();
    if (!mounted || normalizedMessage.isEmpty) return;

    void showOnChatRoom() {
      if (!mounted) return;

      final messenger = _chatMessengerKey.currentState;
      if (messenger == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          showOnChatRoom();
        });
        return;
      }

      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 88),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            backgroundColor: AppColors.cardBackground,
            elevation: 8,
            duration: const Duration(seconds: 2),
            dismissDirection: DismissDirection.down,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: AppColors.primaryBlue.withOpacity(0.28)),
            ),
            content: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.primaryBlue,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    normalizedMessage,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.titleText,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
    }

    showOnChatRoom();
  }

  void _showToolList() {
    final limitedTimeEventTools =
        LimitedTimeEventManager.instance.stationToolModules;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.cardBackground, // 💡 改用深色卡片背景
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20.0),
        ), // 💡 統一 20.0 圓角
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 8.0, bottom: 16.0),
                  child: Text(
                    '站點功能',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.titleText, // 💡 採用標題珍珠白
                    ),
                  ),
                ),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 4,
                  childAspectRatio:
                      ((MediaQuery.sizeOf(context).width - 32) / 4 / 80).clamp(
                        0.1,
                        1.0,
                      ),
                  mainAxisSpacing: 12,
                  children: [
                    _buildToolItem(
                      icon: Icons.chat_bubble_rounded,
                      label: '聊天室',
                      mode: StationViewMode.chat,
                      isActive: _currentView == StationViewMode.chat,
                    ),
                    _buildToolItem(
                      icon: Icons.dashboard_rounded,
                      label: '資訊中心',
                      mode: StationViewMode.infoCenter,
                      isActive: _currentView == StationViewMode.infoCenter,
                    ),
                    _buildToolItem(
                      icon: Icons.auto_awesome,
                      label: '光精靈',
                      mode: StationViewMode.mascot,
                      isActive: _currentView == StationViewMode.mascot,
                    ),
                    _buildToolItem(
                      icon: Icons.account_balance_rounded,
                      label: '共識殿堂',
                      mode: StationViewMode.law,
                      isActive: _currentView == StationViewMode.law,
                      toggleToChatWhenActive: true,
                    ),
                    _buildToolItem(
                      icon: Icons.palette_rounded,
                      label: '圖騰',
                      mode: StationViewMode.canvas,
                      isActive: _currentView == StationViewMode.canvas,
                    ),
                    _buildToolItem(
                      icon: Icons.waves_rounded,
                      label: '幻象字條',
                      mode: StationViewMode.mirage,
                      isActive: _currentView == StationViewMode.mirage,
                    ),
                    _buildToolItem(
                      icon: Icons.castle_rounded,
                      label: AppData.house_name,
                      mode: StationViewMode.house,
                      isActive: _currentView == StationViewMode.house,
                    ),
                    _buildToolItem(
                      icon: Icons.radio,
                      label: '電台',
                      mode: StationViewMode.radio,
                      isActive: _currentView == StationViewMode.radio,
                    ),
                    _buildToolItem(
                      icon: Icons.coffee,
                      label: '咖啡廳',
                      mode: StationViewMode.coffee,
                      isActive: _currentView == StationViewMode.coffee,
                    ),
                    _buildToolItem(
                      icon: Icons.mail,
                      label: '荒野通訊局',
                      mode: StationViewMode.mail,
                      isActive: _currentView == StationViewMode.mail,
                    ),
                    _buildToolItem(
                      icon: Icons.grain,
                      label: '採集場',
                      mode: StationViewMode.gather,
                      isActive: _currentView == StationViewMode.gather,
                    ),
                    ...limitedTimeEventTools.map(
                      _buildLimitedTimeEventToolItem,
                    ),
                    _buildRouteToolItem(
                      icon: Icons.crisis_alert_rounded,
                      label: '區域事件',
                      onTap: () async {
                        if (widget.isDimensionalConnection || _isOutOfRange) {
                          Navigator.pop(context);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            _showChatMessage('需要實際位於站點範圍內，才能進入區域事件。');
                          });
                          return;
                        }
                        Navigator.pop(context);
                        _outOfRangeTimer?.cancel();
                        if (mounted) {
                          setState(() {
                            _isRegionalEventFlowActive = true;
                            _isOutOfRange = false;
                            _isConfirmingOutOfRange = false;
                            _outOfRangeCountdown = 0;
                          });
                        }
                        try {
                          await Navigator.of(this.context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  RegionalEventPage(station: widget.station),
                            ),
                          );
                        } finally {
                          if (mounted) {
                            setState(() => _isRegionalEventFlowActive = false);
                            unawaited(_checkUserLocation());
                          }
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildToolItem({
    required IconData icon,
    required String label,
    required StationViewMode mode,
    bool isActive = false,
    bool isLocked = false,
    bool toggleToChatWhenActive = false,
  }) {
    Color activeColor = AppColors.primaryBlue;

    return GestureDetector(
      onTap: isLocked
          ? () => ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Coming soon!')))
          : () {
              setState(() {
                _currentView = toggleToChatWhenActive && _currentView == mode
                    ? StationViewMode.chat
                    : mode;
              });
              Navigator.pop(context);
            },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isActive
                  ? activeColor
                  : (isLocked
                        ? Colors.grey.shade800
                        : AppColors.backgroundDark), // 💡 非啟用時改用深色背景
              shape: BoxShape.circle,
              border: isActive
                  ? null
                  : Border.all(color: Colors.white10, width: 0.5),
            ),
            child: Icon(
              icon,
              color: isActive
                  ? AppColors
                        .backgroundDark // 💡 啟用時改為高對比深色反白
                  : (isLocked ? Colors.grey : activeColor),
              size: 24,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              color: isLocked
                  ? Colors.grey
                  : AppColors.titleText, // 💡 文字改用標題珍珠白
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLimitedTimeEventToolItem(LimitedTimeEventModule module) {
    final isActive =
        _currentView == StationViewMode.limitedTimeEvent &&
        _selectedLimitedTimeEventStationToolId ==
            module.limitedTimeEventConfig.id;
    final activeColor = AppColors.primaryBlue;

    return LimitedTimeEventGate(
      eventId: module.limitedTimeEventConfig.id,
      access: LimitedTimeEventAccess.activeOrGraceUi,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedLimitedTimeEventStationToolId =
                module.limitedTimeEventConfig.id;
            _currentView = StationViewMode.limitedTimeEvent;
          });
          Navigator.pop(context);
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isActive ? activeColor : AppColors.backgroundDark,
                shape: BoxShape.circle,
                border: isActive
                    ? null
                    : Border.all(color: Colors.white10, width: 0.5),
              ),
              child: Icon(
                module.stationToolIcon,
                color: isActive ? AppColors.backgroundDark : activeColor,
                size: 24,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              module.stationToolLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                color: AppColors.titleText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRouteToolItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.backgroundDark,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0x665DCBC5), width: 0.8),
            ),
            child: Icon(icon, color: Color(0xFF79D4CF), size: 24),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.titleText),
          ),
        ],
      ),
    );
  }

  bool _isDiaryFlowActive = false;

  Future<void> _openDiaryCamera() async {
    if (_isDiaryFlowActive || _routeExitInProgress) return;
    if (widget.isDimensionalConnection) {
      _showChatMessage('必須在站點內才能寫旅行日記。');
      return;
    }
    final uid = AppData.stationUser?.uid ?? '';
    if (!_stationStatusLoaded || uid.isEmpty) {
      _showChatMessage('正在讀取站點狀態，請稍後再試。');
      return;
    }
    if (_stationStatus?.hasWrittenDiaryToday(uid, DateTime.now()) == true) {
      _showChatMessage('今天已經在這座站點拍照寫過日記了。');
      return;
    }
    setState(() => _isDiaryFlowActive = true);
    try {
      final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => DiaryWritingPage(station: widget.station),
        ),
      );
      if (mounted && saved == true) _showChatMessage('旅行日記已儲存，可從選單的旅行日記查看。');
    } finally {
      if (mounted) {
        setState(() => _isDiaryFlowActive = false);
        unawaited(_checkUserLocation());
      }
    }
  }

  bool _canReportMessage(ChatMessage message, bool isMe) {
    final isLightSpiritMessage =
        message.senderId == 'system_mascot' || message.isWeather;
    return !isMe &&
        !isLightSpiritMessage &&
        !message.isFeast &&
        !message.isGuardianBlessing;
  }

  Future<void> _blockMessageSender(ChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: const Text(
            '封鎖這位使用者？',
            style: TextStyle(color: AppColors.titleText),
          ),
          content: const Text(
            '封鎖後將不再顯示對方的聊天室訊息與幻象字條，也不會再與對方配對。',
            style: TextStyle(color: AppColors.bodyText, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('確認封鎖'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    try {
      await AuthService.blockUser(message.senderId);
      if (!mounted) return;
      setState(() {
        _cachedMessages = _cachedMessages
            .where((item) => item.senderId != message.senderId)
            .toList(growable: false);
      });
      _chatMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('已封鎖此使用者')),
      );
    } catch (_) {
      if (!mounted) return;
      _chatMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('目前無法封鎖，請稍後再試')),
      );
    }
  }

  // 長按訊息時跳出的小工具清單
  void _showMessageMenu(ChatMessage message, bool isMe) {
    final messenger = ScaffoldMessenger.of(context);
    final chatRoomContext = context;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBackground, // 💡 改用深色卡片背景
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20.0),
        ), // 💡 統一圓角
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 功能 1：複製訊息 (所有人都可用)
              ListTile(
                leading: const Icon(
                  Icons.copy_rounded,
                  color: AppColors.primaryBlue,
                ),
                title: const Text(
                  '複製訊息',
                  style: TextStyle(color: AppColors.titleText), // 💡 採用標題珍珠白
                ),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: message.text));
                  Navigator.pop(context); // 關閉面板
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('訊息已複製'),
                      backgroundColor: AppColors.primaryBlue,
                    ),
                  );
                },
              ),

              // 功能 2：檢舉訊息 (只能檢舉別人的)
              if (_canReportMessage(message, isMe))
                ListTile(
                  leading: const Icon(
                    Icons.report_rounded,
                    color: AppColors.accentPink, // 💡 改用代表警戒的輔助色
                  ),
                  title: const Text(
                    '檢舉此訊息',
                    style: TextStyle(
                      color: AppColors.accentPink,
                    ), // 💡 採用溫馨與警戒兼具的粉色
                  ),
                  onTap: () {
                    Navigator.pop(context); // 先關閉面板
                    // 呼叫原有的檢舉視窗
                    ReportDialog.show(
                      context: chatRoomContext,
                      reportedUserId: message.senderId,
                      stationId: widget.station.id,
                      contentType: 'chat_message',
                      contentId: '',
                      contentSummary: message.text,
                      onSubmitted: () => _showChatMessage('已檢舉，我們會儘速審核內容'),
                    );
                  },
                ),
              if (_canReportMessage(message, isMe))
                ListTile(
                  leading: const Icon(
                    Icons.block_rounded,
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    '封鎖此使用者',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    unawaited(_blockMessageSender(message));
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _summonAvatar(String avatarId) {
    _summonTimer?.cancel(); // 如果已經有召喚的，先重置時間
    setState(() {
      _summonedAvatarId = avatarId;
    });
    // 3 秒後消失
    _summonTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _summonedAvatarId = null);
    });
  }

  @override
  void dispose() {
    _routeExitInProgress = true;
    unawaited(_leaveInterestPresenceOnce());
    _stopStationResources();
    _stationWeather.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String mmss =
        '${(_dimensionalSecondsLeft ~/ 60).toString().padLeft(2, '0')}:${(_dimensionalSecondsLeft % 60).toString().padLeft(2, '0')}';
    final activeCount = _matchingSnapshot?.activeCount;
    final isFreshRaining =
        activeCount != null &&
        _stationStatus?.isFreshRainingAt(DateTime.now()) == true;
    final presenceLabel = activeCount == null
        ? (_presenceLoadFailed ? '目前人數暫時無法取得' : '目前人數讀取中')
        : isFreshRaining
        ? '目前有 $activeCount 人在此躲雨'
        : '目前 $activeCount 人';

    return ScaffoldMessenger(
      key: _chatMessengerKey,
      child: Scaffold(
        backgroundColor: AppColors.backgroundDark, // 💡 套用高質感深色背景
        appBar: AppBar(
          leading: Navigator.canPop(context)
              ? BackButton(
                  onPressed: _routeExitInProgress
                      ? null
                      : () => unawaited(_leaveAndPop()),
                )
              : null,
          backgroundColor: AppColors.backgroundDark, // 💡 套用符合規範的深色背景
          elevation: 0,
          title: SizedBox(
            width: (MediaQuery.sizeOf(context).width * 0.48).clamp(
              150.0,
              220.0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 21,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      widget.station.nameZh,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.left,
                      style: const TextStyle(
                        fontSize: 16,
                        color: AppColors.titleText,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                if (widget.isDimensionalConnection)
                  SizedBox(
                    width: double.infinity,
                    height: 17,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '次元連結中... 剩餘 $mmss',
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.left,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.accentPink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    height: 21,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        presenceLabel,
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.left,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFFB7F3D1),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          centerTitle: false,
          actions: [
            _buildStationWeatherButton(),
            IconButton(
              tooltip: '拍攝旅行日記',
              icon: const Icon(
                Icons.camera_alt_outlined,
                color: AppColors.primaryBlue,
              ),
              onPressed: _routeExitInProgress || _isDiaryFlowActive
                  ? null
                  : _openDiaryCamera,
            ),
            IconButton(
              icon: const Icon(
                Icons.apps_rounded,
                color: AppColors.primaryBlue,
              ),
              onPressed: _routeExitInProgress ? null : _showToolList,
            ),
          ],
        ),
        body: Stack(
          children: [
            // 聊天室主體
            GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: Column(
                children: [
                  if (_isOutOfRange && !widget.isDimensionalConnection)
                    Container(
                      width: double.infinity,
                      color: AppColors.accentPink, // 💡 改用符合溫馨感點綴警示色
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 16,
                      ),
                      child: Text(
                        _isConfirmingOutOfRange
                            ? '正在重新確認是否仍在站點範圍內'
                            : '偵測到可能已離開站點，將於 $_outOfRangeCountdown 秒後再次確認',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.titleText, // 💡 高對比反白
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  Expanded(child: _buildMainContent()),
                  if (_currentView == StationViewMode.chat) _buildInputArea(),
                ],
              ),
            ),

            // 英靈投影的覆蓋層 (全螢幕，忽略點擊以免擋住下面)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  // AnimatedSwitcher 來接管出現與消失的動畫
                  child: AnimatedSwitcher(
                    duration: const Duration(
                      milliseconds: 600,
                    ), // 動畫持續時間 (0.6秒)
                    switchInCurve: Curves.easeOutCubic, // 出現時帶有呼吸感的緩動
                    switchOutCurve: Curves.easeIn, // 消失時平滑淡出
                    // 當 _summonedAvatarId 有值時顯示英靈，沒有值時顯示透明的 SizedBox
                    child: _summonedAvatarId != null
                        ? AvatarProjectionWidget(
                            // AnimatedSwitcher 必須認得 Key，才知道要播切換動畫！
                            key: ValueKey(_summonedAvatarId),
                            imagePath: AvatarDictionary.get(
                              _summonedAvatarId!,
                            ).imagePath,
                            themeColor: AvatarDictionary.get(
                              _summonedAvatarId!,
                            ).color,
                            width: MediaQuery.of(context).size.width * 0.9,
                            height: MediaQuery.of(context).size.height * 0.7,
                            showSparks: true,
                          )
                        : const SizedBox.shrink(key: ValueKey('empty')),
                  ),
                ),
              ),
            ),

            if (_routeExitInProgress)
              Positioned.fill(
                child: AbsorbPointer(
                  child: ColoredBox(
                    color: Colors.black54,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.cardBackground,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(
                              color: AppColors.primaryBlue,
                            ),
                            SizedBox(height: 14),
                            Text(
                              '正在準備離開站點…',
                              style: TextStyle(
                                color: AppColors.titleText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        floatingActionButton: Visibility(
          visible: !_isBottom && _currentView == StationViewMode.chat,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 70),
            child: FloatingActionButton.small(
              backgroundColor: AppColors.primaryBlue,
              elevation: 4,
              onPressed: () {
                _scrollController.animateTo(
                  0.0,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              },
              child: const Icon(Icons.arrow_downward, color: Colors.white),
            ),
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      ),
    );
  }

  Widget _buildMainContent() {
    switch (_currentView) {
      case StationViewMode.mascot:
        return Center(child: MascotWidget(stationId: widget.station.id));
      case StationViewMode.canvas:
        return PixelCanvasWidget(
          stationId: widget.station.id,
          hasMascotBuff: _hasMascotBuff,
        );
      case StationViewMode.mirage:
        return MirageNoteWidget(stationId: widget.station.id);
      case StationViewMode.house:
        return StationHouseWidget(
          stationId: widget.station.id,
          stationNameZh: widget.station.nameZh,
          stationNameEn: widget.station.nameEn,
        );
      case StationViewMode.radio:
        return RadioWidget(stationId: widget.station.id);
      case StationViewMode.coffee:
        return CoffeeShopWidget(stationId: widget.station.id);
      case StationViewMode.mail:
        return MailSenderWidget(
          stationId: widget.station.id,
          stationNameZh: widget.station.nameZh,
          stationNameEn: widget.station.nameEn,
        );
      case StationViewMode.gather:
        return GatheringFieldWidget(stationId: widget.station.id);
      case StationViewMode.limitedTimeEvent:
        final limitedTimeEventId = _selectedLimitedTimeEventStationToolId;
        final module = limitedTimeEventId == null
            ? null
            : LimitedTimeEventManager.instance.getById(limitedTimeEventId);
        if (module == null ||
            !module.exposesStationTool ||
            !LimitedTimeEventManager.instance.allows(
              module.limitedTimeEventConfig.id,
              LimitedTimeEventAccess.activeOrGraceUi,
            )) {
          return const Center(
            child: Text(
              '這個限時活動目前沒有可用的站點功能。',
              style: TextStyle(color: AppColors.bodyText),
            ),
          );
        }
        return module.buildStationToolWidget(
          context: context,
          stationId: widget.station.id,
          stationNameZh: widget.station.nameZh,
          stationNameEn: widget.station.nameEn,
        );
      case StationViewMode.law:
        return StationLawWidget(stationId: widget.station.id);
      case StationViewMode.infoCenter:
        return InfoCenterWidget(
          stationId: widget.station.id,
          senderTitle: _selectedTitle(_chatUserData),
          senderAvatar: _selectedAvatar(_chatUserData),
          senderBadge: _selectedBadge(_chatUserData),
          onWikiEditorVisibilityChanged: _handleWikiEditorVisibilityChanged,
        );
      case StationViewMode.chat:
      default:
        return Builder(
          builder: (context) {
            final feastStatus = _stationStatus?.feast;
            final feast = feastStatus?.isActive == true ? feastStatus : null;
            if (_messagesError != null) {
              return const Center(
                child: Text(
                  'Something went wrong!',
                  style: TextStyle(color: AppColors.bodyText),
                ),
              );
            }

            final isLoadingMessages = _messagesLoading;
            final halloweenActive = LimitedTimeEventManager.instance.allows(
              '2026_halloween',
              LimitedTimeEventAccess.activeFeature,
            );
            final messages = _cachedMessages
                .where(
                  (message) =>
                      !message.isHalloweenTrickOrTreat || halloweenActive,
                )
                .toList(growable: false);
            final messageIndexByKey = <Key, int>{
              for (var i = 0; i < messages.length; i++)
                _messageItemKeys.putIfAbsent(
                  messages[i].messageId,
                  GlobalKey.new,
                ): i,
            };
            final topic = _matchingSnapshot == null
                ? null
                : InterestService.buildLocalTopic(_matchingSnapshot!);
            return Stack(
              children: [
                Column(
                  children: [
                    if (feast != null) _buildFeastBanner(feast),
                    if (topic != null)
                      StationTopicBanner(
                        stationId: widget.station.id,
                        topic: topic,
                        service: _interestService,
                        onVoted: (option, voteCounts) => _handleTopicVoted(
                          topic.topicId,
                          option,
                          voteCounts,
                        ),
                      ),
                    Expanded(
                      child: isLoadingMessages
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: AppColors.primaryBlue,
                              ),
                            )
                          : messages.isEmpty
                          ? const Center(
                              child: Text(
                                "打聲招呼吧！",
                                style: TextStyle(color: AppColors.bodyText),
                              ),
                            )
                          : NotificationListener<ScrollNotification>(
                              onNotification:
                                  (ScrollNotification notification) {
                                    if (!_initialMessagesSynced &&
                                        notification
                                            is ScrollStartNotification &&
                                        notification.dragDetails != null) {
                                      _initialChatScrollTouched = true;
                                    }
                                    final metrics = notification.metrics;
                                    final isAtBottom = metrics.pixels <= 1.0;
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                          if (mounted &&
                                              _isBottom != isAtBottom) {
                                            setState(() {
                                              _isBottom = isAtBottom;
                                            });
                                          }
                                        });

                                    if (notification is ScrollEndNotification &&
                                        metrics.pixels >=
                                            metrics.maxScrollExtent - 50) {
                                      _loadMoreMessages();
                                    }
                                    return false;
                                  },
                              child: ListView.builder(
                                key: _messageViewportKey,
                                controller: _scrollController,
                                reverse: true,
                                findChildIndexCallback: (key) =>
                                    messageIndexByKey[key],
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                itemCount: messages.length,
                                itemBuilder: (context, index) {
                                  final message = messages[index];
                                  return KeyedSubtree(
                                    key: _messageItemKeys[message.messageId],
                                    child: _buildMessageBubble(
                                      message,
                                      activeFeast: feast,
                                    ),
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                ),
                if (feast != null)
                  Positioned.fill(
                    child: TickerMode(
                      enabled: _isAppActive,
                      child: FeastBubbleEffect(
                        cheerCount: feast.cheerCount,
                        bubbleColor:
                            CollectableCatalog.colorFromHex(
                              feast.brewColorHex,
                            ) ??
                            const Color(0xFF8E4A55),
                      ),
                    ),
                  ),
                if (halloweenActive &&
                    _stationStatus?.isHalloweenEffectActive == true)
                  Positioned.fill(
                    child: TickerMode(
                      enabled: _isAppActive,
                      child: const HalloweenGhostEffect(),
                    ),
                  ),
              ],
            );
          },
        );
    }
  }

  Widget _buildFeastBanner(ChatRoomFeastStatus feast) {
    final remaining = feast.endTime.difference(DateTime.now());
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds % 60;
    final color =
        CollectableCatalog.colorFromHex(feast.brewColorHex) ??
        const Color(0xFF8E4A55);
    final uid = AppData.stationUser?.uid;
    final isPending = _cheeringFeastIds.contains(feast.messageId);
    final hasCheered = feast.isCheeredBy(uid) || isPending;
    final displayedCheerCount =
        feast.cheerCount + (isPending && !feast.isCheeredBy(uid) ? 1 : 0);
    return Semantics(
      label: hasCheered ? '星釀宴會歡愉度 $displayedCheerCount' : '為星釀宴會乾杯',
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: color.withOpacity(.18),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withOpacity(.65)),
          boxShadow: [BoxShadow(color: color.withOpacity(.16), blurRadius: 12)],
        ),
        child: Row(
          children: [
            Icon(Icons.local_bar_rounded, color: color, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${feast.senderName}正在舉行星釀宴會',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
            Text(
              '$minutes:${seconds.toString().padLeft(2, '0')}',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w900,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(width: 8),
            if (hasCheered)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.celebration_rounded, color: color, size: 17),
                  const SizedBox(width: 3),
                  Text(
                    '$displayedCheerCount',
                    style: TextStyle(color: color, fontWeight: FontWeight.w900),
                  ),
                ],
              )
            else
              FilledButton.icon(
                onPressed: () => _cheerFeastById(feast.messageId),
                icon: const Icon(Icons.local_bar_rounded, size: 16),
                label: const Text('乾杯'),
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageFrame({
    required ChatMessage message,
    required bool isMe,
    required String timeString,
    required Widget bubble,
  }) {
    if (isMe) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(alignment: Alignment.centerRight, child: bubble),
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: Text(
                timeString,
                style: const TextStyle(fontSize: 10, color: AppColors.bodyText),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: _buildSenderAvatar(message),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSenderHeader(message),
                Align(alignment: Alignment.centerLeft, child: bubble),
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 6),
                  child: Text(
                    timeString,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.bodyText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSenderHeader(ChatMessage message) {
    final badgeId = BadgeService.badgeIdFromValue(message.senderBadge);
    final identity = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * .68,
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 3,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * .34,
            ),
            child: Text(
              message.senderName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.titleText,
              ),
            ),
          ),
          if (message.senderTitle != null && message.senderTitle!.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withOpacity(.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.primaryBlue.withOpacity(.45),
                ),
              ),
              child: Text(
                message.senderTitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
          if (badgeId != null) _buildSenderBadge(badgeId),
        ],
      ),
    );
    return Padding(padding: const EdgeInsets.only(bottom: 6), child: identity);
  }

  Widget _buildSenderAvatar(ChatMessage message) {
    return GestureDetector(
      onTap: message.senderAvatar == null || message.senderAvatar!.isEmpty
          ? null
          : () => _summonAvatar(message.senderAvatar!),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withOpacity(.2),
              shape: BoxShape.circle,
            ),
            child: ClipOval(
              child:
                  message.senderImgUrl != null &&
                      message.senderImgUrl!.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: message.senderImgUrl!,
                      cacheManager: NearAvatarCacheManager.instance,
                      fit: BoxFit.cover,
                      width: 36,
                      height: 36,
                      fadeInDuration: const Duration(milliseconds: 150),
                      placeholder: (_, _) => const Center(
                        child: SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            color: AppColors.primaryBlue,
                            strokeWidth: 1.5,
                          ),
                        ),
                      ),
                      errorWidget: (_, _, _) => const Icon(
                        Icons.person,
                        size: 22,
                        color: AppColors.primaryBlue,
                      ),
                    )
                  : const Icon(
                      Icons.person,
                      size: 22,
                      color: AppColors.primaryBlue,
                    ),
            ),
          ),
          if (message.senderAvatar != null && message.senderAvatar!.isNotEmpty)
            Positioned(
              bottom: -2,
              left: -2,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: const Color(0xFF161816),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AvatarDictionary.get(
                      message.senderAvatar!,
                    ).color.withOpacity(.8),
                    width: .5,
                  ),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 10,
                  color: AvatarDictionary.get(message.senderAvatar!).color,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSenderBadge(String badgeId) {
    return SizedBox(
      width: 30,
      height: 30,
      child: FutureBuilder<String?>(
        future: BadgeService.imageUrl(badgeId),
        builder: (context, snapshot) {
          final imageUrl = snapshot.data;
          if (imageUrl == null || imageUrl.isEmpty) {
            return const Icon(
              Icons.military_tech_rounded,
              color: Color(0xFFE5C477),
              size: 27,
            );
          }
          return CachedNetworkImage(
            imageUrl: imageUrl,
            cacheManager: BadgeImageCacheManager.instance,
            fit: BoxFit.contain,
            placeholder: (_, _) => const Icon(
              Icons.military_tech_rounded,
              color: Color(0xFFE5C477),
              size: 27,
            ),
            errorWidget: (_, _, _) => const Icon(
              Icons.military_tech_rounded,
              color: Color(0xFFE5C477),
              size: 27,
            ),
          );
        },
      ),
    );
  }

  Widget _buildMessageBubble(
    ChatMessage message, {
    ChatRoomFeastStatus? activeFeast,
  }) {
    final isMe = message.senderId == AppData.stationUser?.uid;
    final timeString =
        '${message.sentTime.hour.toString().padLeft(2, '0')}:${message.sentTime.minute.toString().padLeft(2, '0')}';

    // 各種特殊訊息只提供自己的泡泡內容，外層排列統一由共用框架處理。
    if (message.isWeather) {
      return _buildWeatherMessage(message, isMe: isMe, timeString: timeString);
    }
    if (message.isGuardianBlessing) {
      return _buildGuardianBlessingMessage(
        message,
        isMe: isMe,
        timeString: timeString,
      );
    }
    if (message.isCollectable) {
      return _buildCollectableMessage(
        message,
        isMe: isMe,
        timeString: timeString,
      );
    }
    if (message.isFeast) {
      return _buildFeastMessage(
        message,
        activeFeast: activeFeast,
        isMe: isMe,
        timeString: timeString,
      );
    }
    if (message.isDiaryShare) {
      return _buildDiaryShareMessage(
        message,
        isMe: isMe,
        timeString: timeString,
      );
    }
    if (message.isRVInvitation) {
      return _buildRVInvitationMessage(
        message,
        isMe: isMe,
        timeString: timeString,
      );
    }
    if (message.isHalloweenTrickOrTreat) {
      return _buildHalloweenTrickOrTreatMessage(
        message,
        isMe: isMe,
        timeString: timeString,
      );
    }

    final messageText = Text(
      message.text,
      style: TextStyle(
        color: isMe ? Colors.white : AppColors.titleText,
        fontSize: 15,
        height: 1.3,
      ),
    );

    return _buildMessageFrame(
      message: message,
      isMe: isMe,
      timeString: timeString,
      bubble: GestureDetector(
        onLongPress: () {
          HapticFeedback.heavyImpact();
          _showMessageMenu(message, isMe);
        },
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.7,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isMe ? AppColors.primaryBlue : AppColors.otherChatBubble,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(isMe ? 16.0 : 4.0),
              topRight: Radius.circular(isMe ? 4.0 : 16.0),
              bottomLeft: const Radius.circular(16.0),
              bottomRight: const Radius.circular(16.0),
            ),
            boxShadow: _hasMascotBuff
                ? [
                    BoxShadow(
                      color: Colors.purpleAccent.withOpacity(0.8),
                      blurRadius: 10,
                      offset: Offset.zero,
                      spreadRadius: 1,
                    ),
                    BoxShadow(
                      color: Colors.cyanAccent.withOpacity(0.6),
                      blurRadius: 16,
                      offset: Offset.zero,
                      spreadRadius: 2,
                    ),
                  ]
                : [],
          ),
          child: messageText,
        ),
      ),
    );
  }

  Widget _buildHalloweenTrickOrTreatMessage(
    ChatMessage message, {
    required bool isMe,
    required String timeString,
  }) {
    final currentUid = AppData.stationUser?.uid;
    final hasResponded =
        message.hasHalloweenResponseFor(currentUid) ||
        _respondedHalloweenMessageIds.contains(message.messageId);
    final canRespond =
        !isMe &&
        !hasResponded &&
        currentUid != null &&
        currentUid.isNotEmpty &&
        !_respondingHalloweenMessageIds.contains(message.messageId);
    return _buildMessageFrame(
      message: message,
      isMe: isMe,
      timeString: timeString,
      bubble: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .78,
        ),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: <Color>[Color(0xFF513125), Color(0xFF28242F)],
          ),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(isMe ? 18 : 4),
            topRight: Radius.circular(isMe ? 4 : 18),
            bottomLeft: const Radius.circular(18),
            bottomRight: const Radius.circular(18),
          ),
          border: Border.all(
            color: const Color(0xFFD49558).withValues(alpha: .65),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.nightlight_round, color: Color(0xFFE5B16F)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '不給糖就搗蛋',
                    style: TextStyle(
                      color: AppColors.titleText,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            if (hasResponded)
              const Text(
                '你已經與該旅人互動過了',
                style: TextStyle(color: AppColors.bodyText),
              )
            else if (isMe)
              Text(
                _halloweenResponseSummary(message),
                style: TextStyle(color: AppColors.bodyText),
              )
            else
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: canRespond
                          ? () => _respondToHalloweenMessage(message, 'give')
                          : null,
                      icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                      label: const Text('給糖'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: canRespond
                          ? () => _respondToHalloweenMessage(message, 'trick')
                          : null,
                      icon: const Text('👻', style: TextStyle(fontSize: 18)),
                      label: const Text('搗蛋'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _halloweenResponseSummary(ChatMessage message) {
    var candyCount = 0;
    var trickCount = 0;
    for (final response in message.halloweenResponses.values) {
      if (response == 'give') {
        candyCount++;
      } else if (response == 'trick') {
        trickCount++;
      }
    }
    if (candyCount == 0 && trickCount == 0) {
      return '等待其他旅人回應。';
    }
    final summary = <String>[];
    if (candyCount > 0) {
      summary.add('收到 $candyCount 顆糖');
    }
    if (trickCount > 0) {
      summary.add('有 $trickCount 人搗蛋');
    }
    return summary.join('，');
  }

  Widget _buildDiaryShareMessage(
    ChatMessage message, {
    required bool isMe,
    required String timeString,
  }) {
    return _buildMessageFrame(
      message: message,
      isMe: isMe,
      timeString: timeString,
      bubble: GestureDetector(
        onLongPress: () {
          HapticFeedback.heavyImpact();
          _showMessageMenu(message, isMe);
        },
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .74,
          ),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isMe ? AppColors.primaryBlue : AppColors.otherChatBubble,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(isMe ? 18 : 4),
              topRight: Radius.circular(isMe ? 4 : 18),
              bottomLeft: const Radius.circular(18),
              bottomRight: const Radius.circular(18),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.backgroundDark.withOpacity(.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.auto_stories_outlined,
                  size: 30,
                  color: isMe ? Colors.white : AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message.text,
                      style: TextStyle(
                        color: isMe ? Colors.white : AppColors.titleText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: message.senderId.isEmpty
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => DiaryPage(
                                  userId: message.senderId,
                                  userName: message.senderName,
                                ),
                              ),
                            ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                      ),
                      child: const Text('查看'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRVInvitationMessage(
    ChatMessage message, {
    required bool isMe,
    required String timeString,
  }) {
    return _buildMessageFrame(
      message: message,
      isMe: isMe,
      timeString: timeString,
      bubble: GestureDetector(
        onLongPress: () {
          HapticFeedback.heavyImpact();
          _showMessageMenu(message, isMe);
        },
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .74,
          ),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isMe ? AppColors.primaryBlue : AppColors.otherChatBubble,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(isMe ? 18 : 4),
              topRight: Radius.circular(isMe ? 4 : 18),
              bottomLeft: const Radius.circular(18),
              bottomRight: const Radius.circular(18),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.backgroundDark.withValues(alpha: .55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.airport_shuttle_outlined,
                  size: 30,
                  color: isMe ? Colors.white : AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '歡迎參觀我的房車',
                      style: TextStyle(
                        color: isMe ? Colors.white : AppColors.titleText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (message.rvInvitationText case final invitation?) ...[
                      const SizedBox(height: 4),
                      Text(
                        invitation,
                        style: TextStyle(
                          color: isMe
                              ? Colors.white.withValues(alpha: .78)
                              : AppColors.bodyText,
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: message.senderId.isEmpty
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => RVPage(
                                  uid: message.senderId,
                                  ownerName: message.senderName,
                                ),
                              ),
                            ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                      ),
                      child: const Text('參觀'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStationWeatherButton() {
    final weather = _stationStatus?.weatherData;
    return IconButton(
      tooltip: weather == null ? '天氣情報尚未取得' : '站外天氣情報',
      onPressed: _routeExitInProgress || weather == null
          ? null
          : _showStationWeather,
      icon: SizedBox(
        width: 32,
        height: 36,
        child: Column(
          children: [
            _WeatherConditionIcon(
              condition: weather?.currentCondition ?? 'unknown',
              isDaytime: weather?.isDaytime ?? true,
              size: 20,
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  weather?.currentTemperatureC == null
                      ? '--°C'
                      : '${weather!.currentTemperatureC!.round()}°C',
                  style: const TextStyle(
                    color: AppColors.primaryBlue,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showStationWeather() async {
    if (!mounted || _weatherDialogVisible || _stationWeather.value == null) {
      return;
    }
    _weatherDialogVisible = true;
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(dialogContext).height * .8,
            ),
            child: SingleChildScrollView(
              child: ValueListenableBuilder<WeatherMessageData?>(
                valueListenable: _stationWeather,
                builder: (_, weather, _) => weather == null
                    ? const SizedBox.shrink()
                    : _buildWeatherCard(
                        weather,
                        updatedAt: _stationStatus?.weatherCheckedAt,
                      ),
              ),
            ),
          ),
        ),
      );
    } finally {
      _weatherDialogVisible = false;
    }
  }

  Widget _buildWeatherMessage(
    ChatMessage message, {
    required bool isMe,
    required String timeString,
  }) {
    return _buildMessageFrame(
      message: message,
      isMe: isMe,
      timeString: timeString,
      bubble: GestureDetector(
        onLongPress: () {
          HapticFeedback.heavyImpact();
          _showMessageMenu(message, isMe);
        },
        child: _buildWeatherCard(message.weatherData!),
      ),
    );
  }

  Widget _buildWeatherCard(WeatherMessageData weather, {DateTime? updatedAt}) {
    final updatedTime = updatedAt?.toUtc().add(const Duration(hours: 8));
    final temperatureText = weather.currentTemperatureC == null
        ? '--°C'
        : '${weather.currentTemperatureC!.round()}°C';
    final description = weather.currentDescription.trim().isNotEmpty
        ? weather.currentDescription.trim()
        : _weatherConditionLabel(weather.currentCondition);
    final gradientColors = weather.isDaytime
        ? const <Color>[Color(0xFF69B9EE), Color(0xFF397FC2)]
        : const <Color>[Color(0xFF2A3964), Color(0xFF111A38)];

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * .8,
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: gradientColors,
        ),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(22),
          topRight: Radius.circular(22),
          bottomLeft: Radius.circular(22),
          bottomRight: Radius.circular(22),
        ),
        border: Border.all(color: Colors.white24, width: .8),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x38000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '[目前站外天氣情報]',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: .2,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  temperatureText,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    height: 1,
                    fontWeight: FontWeight.w300,
                    letterSpacing: -1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 104),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _WeatherConditionIcon(
                      condition: weather.currentCondition,
                      isDaytime: weather.isDaytime,
                      size: 32,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (weather.hourly.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Divider(height: 1, color: Colors.white30),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: weather.hourly
                  .map(
                    (forecast) =>
                        Expanded(child: _buildHourlyWeather(forecast)),
                  )
                  .toList(growable: false),
            ),
          ],
          if (weather.insights.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Divider(height: 1, color: Colors.white30),
            ),
            ...weather.insights.map(
              (insight) => Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _weatherCategoryEmoji(insight.category),
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        insight.text,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (updatedTime != null) ...[
            const SizedBox(height: 4),
            Text(
              '資料更新時間：${DateFormat('yyyy-MM-dd HH:mm', 'en_US').format(updatedTime)}',
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 9,
                height: 1.2,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHourlyWeather(WeatherHourlyForecast forecast) {
    final taipeiTime = forecast.at.toUtc().add(const Duration(hours: 8));
    final timeText = '${taipeiTime.hour.toString().padLeft(2, '0')}:00';
    final probability = forecast.rainProbability;
    final showRainProbability =
        probability != null &&
        (_isRainCondition(forecast.condition) || probability >= 30);
    final temperatureText = forecast.temperatureC == null
        ? '--°'
        : '${forecast.temperatureC!.round()}°';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          timeText,
          maxLines: 1,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        _WeatherConditionIcon(
          condition: forecast.condition,
          isDaytime: forecast.isDaytime,
          size: 27,
        ),
        SizedBox(
          height: 12,
          child: showRainProbability
              ? Text(
                  '${probability.round()}%',
                  style: const TextStyle(
                    color: Color(0xFF58D8FF),
                    fontSize: 9.5,
                    height: 1.2,
                    fontWeight: FontWeight.w900,
                  ),
                )
              : null,
        ),
        Text(
          temperatureText,
          maxLines: 1,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  bool _isRainCondition(String condition) =>
      condition == 'rain' || condition == 'thunderstorm';

  String _weatherConditionLabel(String condition) {
    switch (condition) {
      case 'clear':
        return '晴朗';
      case 'partlyCloudy':
        return '晴時多雲';
      case 'cloudy':
        return '多雲';
      case 'overcast':
        return '陰天';
      case 'rain':
        return '有雨';
      case 'thunderstorm':
        return '雷雨';
      case 'fog':
        return '有霧';
      case 'snow':
        return '降雪';
      case 'hail':
        return '冰雹';
      default:
        return '天氣資訊';
    }
  }

  String _weatherCategoryEmoji(String category) {
    switch (category) {
      case 'temperature':
        return '🌡️';
      case 'precipitation':
        return '🌧️';
      case 'sky':
        return '☁️';
      case 'humidity':
        return '💧';
      case 'wind':
        return '🌬️';
      case 'uv':
        return '☀️';
      case 'stargazing':
        return '✨';
      case 'solar':
        return '🌅';
      case 'visibility':
        return '🌫️';
      default:
        return '•';
    }
  }

  CraftedArtifact? _artifactFromMessage(ChatMessage message) {
    final data = message.collectableData;
    return data == null ? null : CraftedArtifact.fromMap(data);
  }

  Future<void> _openCollectableInfo(ChatMessage message) async {
    final key = message.collectableKey;
    if (key == null || key.isEmpty || !mounted) return;
    await showCollectableInfoDialog(
      context: context,
      collectableId: key,
      radioService: _radioService,
      fallbackArtifact: _artifactFromMessage(message),
    );
  }

  Widget _buildCollectableMessage(
    ChatMessage message, {
    required bool isMe,
    required String timeString,
  }) {
    final key = message.collectableKey ?? '';
    final artifact = _artifactFromMessage(message);
    final imagePath = CollectableCatalog.imagePathForKey(key);
    return _buildMessageFrame(
      message: message,
      isMe: isMe,
      timeString: timeString,
      bubble: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .78,
        ),
        padding: const EdgeInsets.fromLTRB(10, 10, 5, 10),
        decoration: BoxDecoration(
          color: isMe ? AppColors.primaryBlue : AppColors.otherChatBubble,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(isMe ? 18 : 4),
            topRight: Radius.circular(isMe ? 4 : 18),
            bottomLeft: const Radius.circular(18),
            bottomRight: const Radius.circular(18),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: AppColors.backgroundDark.withOpacity(.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: imagePath.isEmpty
                  ? Icon(
                      CollectableCatalog.iconForKey(key),
                      color: AppColors.primaryBlue,
                    )
                  : Image.asset(
                      imagePath,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Icon(
                        CollectableCatalog.iconForKey(key),
                        color: AppColors.primaryBlue,
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.text,
                    style: TextStyle(
                      color: isMe ? Colors.white : AppColors.titleText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (artifact != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      artifact.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isMe ? Colors.white70 : AppColors.bodyText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: '收藏品資訊',
              onPressed: () => _openCollectableInfo(message),
              icon: Icon(
                Icons.info_outline_rounded,
                color: isMe ? Colors.white : AppColors.primaryBlue,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeastMessage(
    ChatMessage message, {
    ChatRoomFeastStatus? activeFeast,
    required bool isMe,
    required String timeString,
  }) {
    final artifact = _artifactFromMessage(message);
    final color =
        CollectableCatalog.colorFromArtifact(artifact) ??
        const Color(0xFF8E4A55);
    final uid = AppData.stationUser?.uid;
    final isActive = activeFeast?.messageId == message.messageId;
    final cheerCount = isActive ? activeFeast!.cheerCount : message.cheerCount;
    final cheered = isActive
        ? activeFeast!.isCheeredBy(uid) ||
              _cheeringFeastIds.contains(message.messageId)
        : true;
    return _buildMessageFrame(
      message: message,
      isMe: isMe,
      timeString: timeString,
      bubble: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .82,
        ),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color.withOpacity(.82), color.withOpacity(.46)],
          ),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(isMe ? 19 : 4),
            topRight: Radius.circular(isMe ? 4 : 19),
            bottomLeft: const Radius.circular(19),
            bottomRight: const Radius.circular(19),
          ),
          border: Border.all(color: color.withOpacity(.9)),
          boxShadow: [BoxShadow(color: color.withOpacity(.24), blurRadius: 12)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 60,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Image.asset(
                    CollectableCatalog.brewImagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.wine_bar_rounded, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.text,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (artifact != null)
                        Text(
                          artifact.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _openCollectableInfo(message),
                  tooltip: '佳釀資訊',
                  icon: const Icon(
                    Icons.info_outline_rounded,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.celebration_rounded,
                  color: Colors.white.withOpacity(.85),
                  size: 18,
                ),
                const SizedBox(width: 5),
                Text(
                  '歡愉度 $cheerCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                if (isActive)
                  FilledButton.icon(
                    onPressed: cheered ? null : () => _cheerFeast(message),
                    icon: Icon(
                      cheered ? Icons.check_rounded : Icons.local_bar_rounded,
                      size: 17,
                    ),
                    label: Text(cheered ? '已乾杯' : '乾杯'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: color,
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                else
                  const Text(
                    '宴會已結束',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cheerFeast(ChatMessage message) =>
      _cheerFeastById(message.messageId);

  Future<void> _cheerFeastById(String messageId) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null ||
        messageId.isEmpty ||
        _cheeringFeastIds.contains(messageId))
      return;
    setState(() => _cheeringFeastIds.add(messageId));
    try {
      await _chatroomService.cheerFeast(messageId: messageId, userId: uid);
    } catch (error) {
      if (mounted)
        _showChatMessage(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _cheeringFeastIds.remove(messageId));
    }
  }

  Widget _buildGuardianBlessingMessage(
    ChatMessage message, {
    required bool isMe,
    required String timeString,
  }) {
    final uid = AppData.stationUser?.uid;
    final claimed = message.isClaimedBy(uid);
    final claimedByOther = message.isClaimed && !claimed;
    final claiming = _claimingBlessingIds.contains(message.messageId);
    final guardianId = message.guardianId ?? '';

    GuardianInfo? guardian;
    try {
      guardian = guardianId.isEmpty ? null : GuardianDictionary.get(guardianId);
    } catch (_) {
      guardian = null;
    }

    final token = InventoryDictionary.get(
      message.tokenItemId ?? '[item]guardian_token_$guardianId',
    );
    final revealText = isMe || claimed;

    return _buildMessageFrame(
      message: message,
      isMe: isMe,
      timeString: timeString,
      bubble: GestureDetector(
        onLongPress: () {
          HapticFeedback.heavyImpact();
          _showMessageMenu(message, isMe);
        },
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * .72,
          ),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(isMe ? 18 : 4),
              topRight: Radius.circular(isMe ? 4 : 18),
              bottomLeft: const Radius.circular(18),
              bottomRight: const Radius.circular(18),
            ),
            border: Border.all(color: const Color(0x99D7B56D)),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF8E5A2C), Color(0xFF59452F)],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0x55201816),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: token.imagePath.isEmpty
                          ? const Icon(
                              Icons.redeem_rounded,
                              color: Color(0xFFFFDA82),
                            )
                          : Image.asset(
                              token.imagePath,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.redeem_rounded,
                                color: Color(0xFFFFDA82),
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '守護神${guardian?.nameZh ?? ''}的祝福',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            revealText
                                ? (message.blessingText ?? '')
                                : '收下祝福後，才能聽見守護神留下的話。',
                            style: TextStyle(
                              color: revealText
                                  ? const Color(0xFFFFF0C5)
                                  : Colors.white70,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xDDE7DED0),
                  borderRadius: BorderRadius.only(
                    bottomLeft: const Radius.circular(18),
                    bottomRight: const Radius.circular(18),
                  ),
                ),
                child: isMe
                    ? Text(
                        message.isClaimed ? '這份祝福已被其他過客收下' : '等待其他過客收下這份祝福',
                        style: const TextStyle(
                          color: Color(0xFF6E6255),
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : claimed
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: Color(0xFF46796F),
                          ),
                          SizedBox(width: 7),
                          Text(
                            '此祝福已被領取',
                            style: TextStyle(
                              color: Color(0xFF46796F),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      )
                    : claimedByOther
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_rounded,
                            size: 18,
                            color: Color(0xFF776B5F),
                          ),
                          SizedBox(width: 7),
                          Text(
                            '已被其他過客收下',
                            style: TextStyle(
                              color: Color(0xFF776B5F),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      )
                    : SizedBox(
                        height: 34,
                        child: FilledButton.icon(
                          onPressed: claiming
                              ? null
                              : () => _claimGuardianBlessing(message),
                          icon: claiming
                              ? const SizedBox.square(
                                  dimension: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.volunteer_activism_rounded,
                                  size: 18,
                                ),
                          label: const Text('收下祝福'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF4F746E),
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputArea() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: AppColors.cardBackground, // 💡 輸入列底盤採用 cardBackground 材質
        border: Border(
          top: BorderSide(color: Colors.white10, width: 0.5), // 💡 細微的頂部科技感邊界線
        ),
      ),
      child: SafeArea(
        child: Row(
          children: [
            IconButton(
              key: _plusButtonKey,
              onPressed: _isSending ? null : _showPlusMenu,
              tooltip: '更多功能',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.backgroundDark,
                foregroundColor: AppColors.primaryBlue,
                side: const BorderSide(color: Colors.white10),
              ),
              icon: const Icon(Icons.add_rounded),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors
                      .backgroundDark, // 💡 輸入欄位採用更暗的 backgroundDark 作為深色對比
                  borderRadius: BorderRadius.circular(24.0),
                ),
                child: TextField(
                  controller: _textController,
                  style: const TextStyle(
                    color: AppColors.titleText,
                  ), // 💡 文字輸入採珍珠白
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                  maxLines: null,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: isCountdownActive
                        ? 'Wait ${countdownSeconds}s...'
                        : '輸入訊息...',
                    hintStyle: const TextStyle(color: AppColors.bodyText),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _sendMessage,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (isCountdownActive || _isSending)
                      ? Colors
                            .grey
                            .shade800 // 💡 禁用時改用暗灰色
                      : AppColors.primaryBlue, // 💡 代表主要行動的科技藍
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.send_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeatherConditionIcon extends StatelessWidget {
  final String condition;
  final bool isDaytime;
  final double size;

  const _WeatherConditionIcon({
    required this.condition,
    required this.isDaytime,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    switch (condition) {
      case 'clear':
        return Icon(
          isDaytime ? Icons.wb_sunny_rounded : Icons.nightlight_round,
          color: isDaytime ? const Color(0xFFFFE45C) : Colors.white,
          size: size,
        );
      case 'partlyCloudy':
        return SizedBox.square(
          dimension: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: 0,
                right: 0,
                child: Icon(
                  isDaytime ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                  color: isDaytime ? const Color(0xFFFFE45C) : Colors.white,
                  size: size * .62,
                ),
              ),
              Positioned(
                left: 0,
                bottom: 0,
                child: Icon(
                  Icons.cloud_rounded,
                  color: const Color(0xFFF4F8FF),
                  size: size * .78,
                ),
              ),
            ],
          ),
        );
      case 'cloudy':
        return SizedBox.square(
          dimension: size,
          child: Stack(
            children: [
              Positioned(
                top: size * .05,
                right: 0,
                child: Icon(
                  Icons.cloud_rounded,
                  color: const Color(0xFFCBD9EA),
                  size: size * .68,
                ),
              ),
              Positioned(
                left: 0,
                bottom: 0,
                child: Icon(
                  Icons.cloud_rounded,
                  color: Colors.white,
                  size: size * .78,
                ),
              ),
            ],
          ),
        );
      case 'overcast':
        return Icon(
          Icons.cloud_rounded,
          color: const Color(0xFFD3DEEB),
          size: size,
        );
      case 'rain':
        return _buildRainIcon(thunder: false);
      case 'thunderstorm':
        return _buildRainIcon(thunder: true);
      case 'fog':
        return Icon(Icons.blur_on_rounded, color: Colors.white70, size: size);
      case 'snow':
        return Icon(Icons.ac_unit_rounded, color: Colors.white, size: size);
      case 'hail':
        return Icon(Icons.grain_rounded, color: Colors.white, size: size);
      default:
        return Icon(
          Icons.cloud_queue_rounded,
          color: Colors.white70,
          size: size,
        );
    }
  }

  Widget _buildRainIcon({required bool thunder}) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            child: Icon(
              Icons.cloud_rounded,
              color: const Color(0xFFF4F8FF),
              size: size * .78,
            ),
          ),
          if (thunder)
            Positioned(
              top: size * .32,
              child: Icon(
                Icons.bolt_rounded,
                color: const Color(0xFFFFDF55),
                size: size * .48,
              ),
            )
          else
            Positioned(
              bottom: 0,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List<Widget>.generate(
                  3,
                  (_) => Padding(
                    padding: EdgeInsets.symmetric(horizontal: size * .035),
                    child: Icon(
                      Icons.water_drop_rounded,
                      color: const Color(0xFF58D8FF),
                      size: size * .22,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BlessingGiftOption {
  final GuardianInfo guardian;
  final InventoryItemDef token;
  final int count;

  const _BlessingGiftOption({
    required this.guardian,
    required this.token,
    required this.count,
  });
}

class _BlessingSelection {
  final GuardianInfo guardian;
  final InventoryItemDef token;
  final String blessingText;

  const _BlessingSelection({
    required this.guardian,
    required this.token,
    required this.blessingText,
  });
}

class _GuardianBlessingComposerDialog extends StatefulWidget {
  final List<_BlessingGiftOption> options;

  const _GuardianBlessingComposerDialog({required this.options});

  @override
  State<_GuardianBlessingComposerDialog> createState() =>
      _GuardianBlessingComposerDialogState();
}

class _GuardianBlessingComposerDialogState
    extends State<_GuardianBlessingComposerDialog> {
  late _BlessingGiftOption _selected;
  late String _selectedLine;

  @override
  void initState() {
    super.initState();
    _selected = widget.options.first;
    _selectedLine = _selected.guardian.voiceLines.first;
  }

  void _selectGift(_BlessingGiftOption option) {
    setState(() {
      _selected = option;
      _selectedLine = option.guardian.voiceLines.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final dialogHeight = (screenHeight * .78).clamp(500.0, 650.0);

    return Dialog(
      backgroundColor: AppColors.cardBackground,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 520,
        height: dialogHeight,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '發送守護神祝福',
                style: TextStyle(
                  color: AppColors.titleText,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '選擇一件守護神信物與要傳達的祝福。',
                style: TextStyle(color: AppColors.bodyText, height: 1.4),
              ),
              const SizedBox(height: 16),
              const Text(
                '可送出的禮物',
                style: TextStyle(
                  color: Color(0xFFD7B56D),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 102,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.options.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, index) {
                    final option = widget.options[index];
                    final active = identical(option, _selected);
                    return InkWell(
                      onTap: () => _selectGift(option),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 106,
                        padding: const EdgeInsets.fromLTRB(7, 7, 7, 6),
                        decoration: BoxDecoration(
                          color: AppColors.backgroundDark,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: active
                                ? const Color(0xFFD7B56D)
                                : Colors.white10,
                            width: active ? 2 : 1,
                          ),
                        ),
                        child: Stack(
                          children: [
                            Column(
                              children: [
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Image.asset(
                                      option.token.imagePath,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) =>
                                          const Icon(Icons.redeem_rounded),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                SizedBox(
                                  width: 88,
                                  height: 16,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.center,
                                    child: Text(
                                      option.token.nameZh,
                                      maxLines: 1,
                                      softWrap: false,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: AppColors.titleText,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Positioned(
                              top: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xE6D7B56D),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '×${option.count}',
                                  style: const TextStyle(
                                    color: Color(0xFF171512),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '選擇來自守護神的聲音',
                style: TextStyle(
                  color: Color(0xFFD7B56D),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.backgroundDark,
                      border: Border.all(color: Colors.white10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Scrollbar(
                      thumbVisibility: true,
                      child: ListView.separated(
                        clipBehavior: Clip.hardEdge,
                        padding: const EdgeInsets.all(8),
                        itemCount: _selected.guardian.voiceLines.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final line = _selected.guardian.voiceLines[index];
                          final active = line == _selectedLine;
                          return Material(
                            color: Colors.transparent,
                            clipBehavior: Clip.antiAlias,
                            borderRadius: BorderRadius.circular(12),
                            child: RadioListTile<String>(
                              value: line,
                              groupValue: _selectedLine,
                              onChanged: (value) =>
                                  setState(() => _selectedLine = value ?? line),
                              activeColor: const Color(0xFFD7B56D),
                              tileColor: const Color(0xFF15141A),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: active
                                      ? const Color(0x66D7B56D)
                                      : Colors.white10,
                                ),
                              ),
                              title: Text(
                                line,
                                style: const TextStyle(
                                  color: AppColors.titleText,
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop(
                        context,
                        _BlessingSelection(
                          guardian: _selected.guardian,
                          token: _selected.token,
                          blessingText: _selectedLine,
                        ),
                      ),
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: const Text('送出祝福'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
