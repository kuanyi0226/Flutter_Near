// lib/pages/chat_room_page.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // 🌟 新增 Firestore 引用
import 'package:near/widgets/station/coffee_shop_widget.dart';
import 'package:near/widgets/station/gathering_field_widget.dart';
import 'package:near/widgets/station/mail_sender_widget.dart';
import 'package:near/widgets/station/radio_widget.dart';
import '../classes/station.dart';
import '../classes/chat_message.dart';
import '../services/achievement_service.dart';
import '../services/avatar_cache_manager.dart';
import '../services/station/chatroom_service.dart';
import '../services/location_service.dart';
import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../services/station/mascot_service.dart';
import '../widgets/station/mascot_widget.dart';
import '../widgets/station/mirage_note_widget.dart';
import '../widgets/station/pixel_canvas_widget.dart';
import '../widgets/report_dialog.dart';
import '../widgets/station/station_house_widget.dart';
import '../materials/avatar_info.dart';
import '../widgets/avatar_projection_widget.dart';
import '../widgets/station/station_law_widget.dart';
import '../widgets/station/info_center_widget.dart';
import '../regional_events/regional_event_page.dart';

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

class _ChatRoomPageState extends State<ChatRoomPage> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late ChatroomService _chatroomService;
  late Stream<List<ChatMessage>> _firebaseStream;

  // UI State Control
  StationViewMode _currentView = StationViewMode.chat;
  bool _isBottom = true;
  int _messageLimit = 20;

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

  // Mascot tracking variables
  late MascotService _mascotService;
  StreamSubscription? _mascotSubscription;
  bool _hasMascotBuff = false;

  // 次元連結的倒數計時狀態
  int _dimensionalSecondsLeft = 0;
  Timer? _dimensionalTimer;

  late Route _currentRoute;

  String? _summonedAvatarId;
  Timer? _summonTimer;

  @override
  void initState() {
    super.initState();
    _chatroomService = ChatroomService(stationId: widget.station.id);
    _loadStream();

    if (widget.isDimensionalConnection && widget.dimensionalEndTime != null) {
      _startDimensionalTimer();
    } else {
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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 捕捉當前頁面路由
    _currentRoute = ModalRoute.of(context)!;
  }

  // 安全退出方法
  void _exitSafely() {
    if (mounted) {
      // 第一步：一直 pop，直到目前的頁面變回 ChatRoomPage 為止 (這會強制關閉所有 Dialog 與 BottomSheet)
      Navigator.of(context).popUntil((route) => route == _currentRoute);
      // 第二步：退出 ChatRoomPage 自己，回到 MyHousesPage 或主畫面
      if (Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
    }
  }

  void _loadStream() {
    _firebaseStream = _chatroomService.readMessages(_messageLimit);
  }

  void _loadMoreMessages() {
    setState(() {
      _messageLimit += 20;
      _loadStream();
    });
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
    _locationCheckTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      _checkUserLocation();
    });
  }

  Future<void> _checkUserLocation() async {
    if (widget.isDimensionalConnection) return;

    Position? pos = await LocationService.getCurrentPosition();
    if (pos == null) return;

    double distance = Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      widget.station.lat,
      widget.station.lon,
    );

    if (distance > widget.station.radius) {
      if (!_isOutOfRange) {
        setState(() {
          _isOutOfRange = true;
          _outOfRangeCountdown = 10;
        });

        _outOfRangeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (!mounted) {
            timer.cancel();
            return;
          }
          setState(() {
            _outOfRangeCountdown--;
          });

          if (_outOfRangeCountdown <= 0) {
            timer.cancel();
            _exitSafely();
          }
        });
      }
    } else {
      if (_isOutOfRange) {
        _outOfRangeTimer?.cancel();
        if (mounted) {
          setState(() {
            _isOutOfRange = false;
          });
        }
      }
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

      String? currentTitle;
      String? currentAvatar; // 🌟 準備存放英靈 ID

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data()!;
        if (data.containsKey('titles')) {
          List<String> titles = List<String>.from(data['titles']);
          for (String t in titles) {
            if (t.startsWith('[selected]')) {
              currentTitle = t.replaceFirst('[selected]', '');
              break;
            }
          }
        }
        // 利用同一次讀取，順便解析是否裝備了英靈
        if (data.containsKey('avatars')) {
          List<String> avatars = List<String>.from(data['avatars']);
          for (String a in avatars) {
            if (a.startsWith('[selected]')) {
              currentAvatar = a.replaceFirst('[selected]', '');
              break;
            }
          }
        }
      }

      await _chatroomService.createMessage(
        senderId: user.uid,
        text: text,
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
        senderTitle: currentTitle,
        senderAvatar: currentAvatar,
      );

      AchievementService.trackProgress(achievementId: 'chat_count', count: 1);

      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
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

  void _showToolList() {
    showModalBottomSheet(
      context: context,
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
                      label: '收音機',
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
                    _buildRouteToolItem(
                      icon: Icons.crisis_alert_rounded,
                      label: '區域事件',
                      onTap: () {
                        if (widget.isDimensionalConnection || _isOutOfRange) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                              content: Text('區域事件需要實際抵達目前站點才能回應。'),
                            ),
                          );
                          return;
                        }
                        Navigator.pop(context);
                        Navigator.of(this.context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                RegionalEventPage(station: widget.station),
                          ),
                        );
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
  }) {
    Color activeColor = AppColors.primaryBlue;

    return GestureDetector(
      onTap: isLocked
          ? () => ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Coming soon!')))
          : () {
              setState(() => _currentView = mode);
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

  // 長按訊息時跳出的小工具清單
  void _showMessageMenu(ChatMessage message, bool isMe) {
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
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('訊息已複製'),
                      backgroundColor: AppColors.primaryBlue,
                    ),
                  );
                },
              ),

              // 功能 2：檢舉訊息 (只能檢舉別人的)
              if (!isMe)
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
                      context: context,
                      reportedUserId: message.senderId,
                      stationId: widget.station.id,
                      contentType: 'chat_message',
                      contentId: '',
                      contentSummary: message.text,
                    );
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
    _scrollController.dispose();
    _textController.dispose();
    countdownTimer?.cancel();
    _locationCheckTimer?.cancel();
    _outOfRangeTimer?.cancel();
    _dimensionalTimer?.cancel();
    _summonTimer?.cancel();
    _mascotSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String mmss =
        '${(_dimensionalSecondsLeft ~/ 60).toString().padLeft(2, '0')}:${(_dimensionalSecondsLeft % 60).toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 套用高質感深色背景
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark, // 💡 套用符合規範的深色背景
        elevation: 0,
        title: Column(
          children: [
            Text(
              widget.station.nameZh,
              style: const TextStyle(
                fontSize: 16,
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ), // 💡 採用標題白
            ),
            if (widget.isDimensionalConnection)
              Text(
                '次元連結中... 剩餘 $mmss',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.accentPink, // 💡 改用代表溫馨感的暖色調點綴
                  fontWeight: FontWeight.bold,
                ),
              )
            else
              Text(
                widget.station.nameEn,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.bodyText, // 💡 改用內文灰色
                  fontWeight: FontWeight.normal,
                ),
              ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.account_balance_rounded,
              color: AppColors.primaryBlue,
            ),
            onPressed: () => setState(() {
              if (_currentView == StationViewMode.law)
                _currentView = StationViewMode.chat;
              else
                _currentView = StationViewMode.law;
            }),
          ),
          IconButton(
            icon: const Icon(Icons.apps_rounded, color: AppColors.primaryBlue),
            onPressed: _showToolList,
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
                      '已離開站點範圍，將於 $_outOfRangeCountdown 秒後退出聊天室',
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
                  duration: const Duration(milliseconds: 600), // 動畫持續時間 (0.6秒)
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
        return MailSenderWidget(stationId: widget.station.id);
      case StationViewMode.gather:
        return GatheringFieldWidget(stationId: widget.station.id);
      case StationViewMode.law:
        return StationLawWidget(stationId: widget.station.id);
      case StationViewMode.infoCenter:
        return InfoCenterWidget(stationId: widget.station.id);
      case StationViewMode.chat:
      default:
        return StreamBuilder<List<ChatMessage>>(
          stream: _firebaseStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Text(
                  'Something went wrong!',
                  style: TextStyle(color: AppColors.bodyText),
                ),
              );
            } else if (snapshot.hasData) {
              final messages = snapshot.data!;

              if (messages.isEmpty) {
                return const Center(
                  child: Text(
                    "打聲招呼吧！",
                    style: TextStyle(color: AppColors.bodyText),
                  ),
                );
              }

              return NotificationListener<ScrollNotification>(
                onNotification: (ScrollNotification notification) {
                  final metrics = notification.metrics;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() {
                        _isBottom = metrics.pixels <= 200;
                      });
                    }
                  });

                  if (notification is ScrollEndNotification &&
                      metrics.pixels >= metrics.maxScrollExtent - 50) {
                    _loadMoreMessages();
                  }
                  return false;
                },
                child: ListView.builder(
                  controller: _scrollController,
                  reverse: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    return _buildMessageBubble(messages[index]);
                  },
                ),
              );
            } else {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primaryBlue),
              );
            }
          },
        );
    }
  }

  Widget _buildMessageBubble(ChatMessage message) {
    bool isMe = message.senderId == AppData.stationUser?.uid;
    String timeString =
        '${message.sentTime.hour.toString().padLeft(2, '0')}:${message.sentTime.minute.toString().padLeft(2, '0')}';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!isMe)
            Padding(
              padding: const EdgeInsets.only(left: 12.0, bottom: 4.0),
              // 🌟 將名稱與稱號包裝在一起
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.senderName,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.bodyText, // 💡 改用內文灰色
                    ),
                  ),
                  // 🌟 如果使用者有稱號，則顯示標籤
                  if (message.senderTitle != null &&
                      message.senderTitle!.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: AppColors.primaryBlue.withOpacity(0.5),
                        ),
                      ),
                      child: Text(
                        message.senderTitle!,
                        style: const TextStyle(
                          fontSize: 9, // 稍微縮小字體以配合聊天室比例
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                ],
              ),
            ),

          Row(
            mainAxisAlignment: isMe
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isMe) ...[
                // 🌟 加入手勢偵測
                GestureDetector(
                  onTap: () {
                    if (message.senderAvatar != null &&
                        message.senderAvatar!.isNotEmpty) {
                      _summonAvatar(message.senderAvatar!);
                    }
                  },
                  // 🌟 使用 Stack 來疊加小神靈 Icon
                  child: Stack(
                    clipBehavior: Clip.none, // 允許小徽章稍微突出邊界，更有立體感
                    children: [
                      // 1. 原本的圓形大頭貼
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withOpacity(0.2),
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
                                  width: 32,
                                  height: 32,
                                  fadeInDuration: const Duration(
                                    milliseconds: 150,
                                  ),
                                  placeholder: (_, __) => const Center(
                                    child: SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        color: AppColors.primaryBlue,
                                        strokeWidth: 1.5,
                                      ),
                                    ),
                                  ),
                                  errorWidget: (_, __, ___) => const Icon(
                                    Icons.person,
                                    size: 20,
                                    color: AppColors.primaryBlue,
                                  ),
                                )
                              : const Icon(
                                  Icons.person,
                                  size: 20,
                                  color: AppColors.primaryBlue,
                                ),
                        ),
                      ),

                      // 2. 判斷是否有英靈，有的話在左下角加上小神靈 icon
                      if (message.senderAvatar != null &&
                          message.senderAvatar!.isNotEmpty)
                        Positioned(
                          bottom: -2,
                          left: -2,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF161816), // 給一個深色底色，讓圖示跳出來
                              shape: BoxShape.circle,
                              border: Border.all(
                                // 讀取英靈字典中的專屬顏色作為邊框與圖示顏色
                                color: AvatarDictionary.get(
                                  message.senderAvatar!,
                                ).color.withOpacity(0.8),
                                width: 0.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AvatarDictionary.get(
                                    message.senderAvatar!,
                                  ).color.withOpacity(0.5),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 10,
                              color: AvatarDictionary.get(
                                message.senderAvatar!,
                              ).color,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
              ],
              GestureDetector(
                onLongPress: () {
                  HapticFeedback.heavyImpact();
                  _showMessageMenu(message, isMe);
                },
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.7,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isMe
                        ? AppColors
                              .primaryBlue // 💡 發送者泡泡：科技藍
                        : AppColors.otherChatBubble, // 💡 其他人泡泡：柔和暗灰藍
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16.0),
                      topRight: const Radius.circular(16.0),
                      bottomLeft: Radius.circular(isMe ? 16.0 : 4.0),
                      bottomRight: Radius.circular(isMe ? 4.0 : 16.0),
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
                  child: Text(
                    message.text,
                    style: TextStyle(
                      color: isMe
                          ? Colors.white
                          : AppColors.titleText, // 💡 文字對比優雅
                      fontSize: 15,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            ],
          ),

          Padding(
            padding: EdgeInsets.only(
              top: 4,
              left: isMe ? 0 : 40,
              right: isMe ? 8 : 0,
            ),
            child: Text(
              timeString,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.bodyText,
              ), // 💡 採用內文灰
            ),
          ),
        ],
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
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendMessage(),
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
