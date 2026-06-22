// lib/pages/chat_room_page.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // 🌟 新增 Firestore 引用
import 'package:near/widgets/coffee_shop_widget.dart';
import 'package:near/widgets/gathering_field_widget.dart';
import 'package:near/widgets/mail_sender_widget.dart';
import 'package:near/widgets/radio_widget.dart';
import '../classes/station.dart';
import '../classes/chat_message.dart';
import '../services/achievement_service.dart';
import '../services/chatroom_service.dart';
import '../services/location_service.dart';
import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../services/mascot_service.dart';
import '../widgets/mascot_widget.dart';
import '../widgets/mirage_note_widget.dart';
import '../widgets/pixel_canvas_widget.dart';
import '../widgets/report_dialog.dart';
import '../widgets/station_house_widget.dart';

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
        title: const Text('連結中斷'),
        content: const Text('今日的次元連結時間 (${AppData.DimTime}分鐘) 已耗盡，靈魂即將歸位。'),
        actions: [
          TextButton(
            onPressed: () {
              _exitSafely();
            },
            child: const Text(
              '確認',
              style: TextStyle(
                color: Colors.purpleAccent,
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

      // 🌟 動態去 Firestore 抓取目前選定的稱號
      String? currentTitle;
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (userDoc.exists && userDoc.data()!.containsKey('titles')) {
        List<String> titles = List<String>.from(userDoc.data()!['titles']);
        for (String t in titles) {
          if (t.startsWith('[selected]')) {
            currentTitle = t.replaceFirst('[selected]', '');
            break;
          }
        }
      }

      await _chatroomService.createMessage(
        senderId: user.uid,
        text: text,
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
        senderTitle: currentTitle, // 🌟 將稱號傳入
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
                      color: AppColors.textTitle,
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
                      label: '自助咖啡廳',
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
    Color activeColor = (mode == StationViewMode.house)
        ? Colors.purpleAccent
        : AppColors.primaryBlue;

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
                        ? Colors.grey.shade100
                        : AppColors.backgroundIvory),
              shape: BoxShape.circle,
              border: isActive
                  ? null
                  : Border.all(color: Colors.grey.shade300, width: 0.5),
            ),
            child: Icon(
              icon,
              color: isActive
                  ? Colors.white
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
              color: isLocked ? Colors.grey : AppColors.textTitle,
            ),
          ),
        ],
      ),
    );
  }

  // 🌟 新增：長按訊息時跳出的小工具清單
  void _showMessageMenu(ChatMessage message, bool isMe) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
                title: const Text('複製訊息'),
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
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    '檢舉此訊息',
                    style: TextStyle(color: Colors.redAccent),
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

  @override
  void dispose() {
    _scrollController.dispose();
    _textController.dispose();
    countdownTimer?.cancel();
    _locationCheckTimer?.cancel();
    _outOfRangeTimer?.cancel();
    _dimensionalTimer?.cancel();
    _mascotSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String mmss =
        '${(_dimensionalSecondsLeft ~/ 60).toString().padLeft(2, '0')}:${(_dimensionalSecondsLeft % 60).toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(widget.station.nameZh, style: const TextStyle(fontSize: 16)),
            if (widget.isDimensionalConnection)
              Text(
                '次元連結中... 剩餘 $mmss',
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.purpleAccent,
                  fontWeight: FontWeight.bold,
                ),
              )
            else
              Text(
                widget.station.nameEn,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textBody,
                  fontWeight: FontWeight.normal,
                ),
              ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.apps_rounded, color: AppColors.primaryBlue),
            onPressed: _showToolList,
          ),
        ],
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            if (_isOutOfRange && !widget.isDimensionalConnection)
              Container(
                width: double.infinity,
                color: AppColors.accentPink,
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 16,
                ),
                child: Text(
                  '已離開站點範圍，將於 $_outOfRangeCountdown 秒後退出聊天室',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

            Expanded(child: _buildMainContent()),

            if (_currentView == StationViewMode.chat) _buildInputArea(),
          ],
        ),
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
        return MailSenderWidget();
      case StationViewMode.gather:
        return GatheringFieldWidget(stationId: widget.station.id);
      case StationViewMode.chat:
      default:
        return StreamBuilder<List<ChatMessage>>(
          stream: _firebaseStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('Something went wrong!'));
            } else if (snapshot.hasData) {
              final messages = snapshot.data!;

              if (messages.isEmpty) {
                return const Center(
                  child: Text(
                    "打聲招呼吧！",
                    style: TextStyle(color: AppColors.textBody),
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
                      color: AppColors.textBody,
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
                        color: AppColors.primaryBlue.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: AppColors.primaryBlue.withValues(alpha: 0.5),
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
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.2),
                  backgroundImage: message.senderImgUrl != null
                      ? NetworkImage(message.senderImgUrl!)
                      : null,
                  child: message.senderImgUrl == null
                      ? const Icon(
                          Icons.person,
                          size: 20,
                          color: AppColors.primaryBlue,
                        )
                      : null,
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
                        ? AppColors.primaryBlue
                        : AppColors.otherChatBubble,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(isMe ? 16 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 16),
                    ),
                    boxShadow: _hasMascotBuff
                        ? [
                            BoxShadow(
                              color: Colors.purpleAccent.withValues(alpha: 0.8),
                              blurRadius: 10,
                              offset: Offset.zero,
                              spreadRadius: 1,
                            ),
                            BoxShadow(
                              color: Colors.cyanAccent.withValues(alpha: 0.6),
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
                      color: isMe ? Colors.white : AppColors.textTitle,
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
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputArea() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.backgroundIvory,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: _textController,
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                  maxLines: null,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendMessage(),
                  decoration: InputDecoration(
                    hintText: isCountdownActive
                        ? 'Wait ${countdownSeconds}s...'
                        : '輸入訊息...',
                    hintStyle: const TextStyle(color: Colors.grey),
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
                      ? Colors.grey
                      : AppColors.primaryBlue,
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
