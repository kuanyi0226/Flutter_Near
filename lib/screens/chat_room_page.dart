// lib/pages/chat_room_page.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../classes/station.dart';
import '../classes/chat_message.dart';
import '../services/chatroom_service.dart';
import '../services/location_service.dart';
import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../services/mascot_service.dart';
import '../widgets/mascot_widget.dart';
import '../widgets/mirage_note_widget.dart';
import '../widgets/pixel_canvas_widget.dart';
import '../widgets/report_dialog.dart'; // Make sure to import the canvas widget

// Enum to manage different features/views inside the station
enum StationViewMode { chat, canvas, mascot, mirage }

class ChatRoomPage extends StatefulWidget {
  final Station station;

  const ChatRoomPage({super.key, required this.station});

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
  bool _hasMascotBuff = false; // True if daily feeds >= AppData.MascotFullLimit

  @override
  void initState() {
    super.initState();
    _chatroomService = ChatroomService(stationId: widget.station.id);
    _loadStream();
    _startLocationCheckTimer();

    _mascotService = MascotService(stationId: widget.station.id);
    // Updated listener for single unified document
    _mascotSubscription = _mascotService.streamMascot().listen((snapshot) {
      if (snapshot.exists && snapshot.data() != null) {
        final data = snapshot.data() as Map<String, dynamic>;

        // --- Lazy Reset Logic for the Buff ---
        final lastFeedDate = data['lastFeedDate'] ?? '';
        if (lastFeedDate == _mascotService.todayString) {
          int dailyCount = data['dailyFeeds'] ?? 0;
          if (mounted) {
            setState(() {
              _hasMascotBuff = dailyCount >= AppData.MascotFullLimit;
            });
          }
        } else {
          // Yesterday's buff has expired
          if (mounted) setState(() => _hasMascotBuff = false);
        }
      } else {
        if (mounted) setState(() => _hasMascotBuff = false);
      }
    });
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

  void _startLocationCheckTimer() {
    _locationCheckTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      _checkUserLocation();
    });
  }

  Future<void> _checkUserLocation() async {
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
            if (Navigator.canPop(context)) {
              Navigator.of(context).pop();
            }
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
      await _chatroomService.createMessage(
        senderId: user.uid,
        text: text,
        senderName: user.userName,
        senderImgUrl: user.imgUrl,
      );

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

  /// Displays the expandable bottom sheet containing all station features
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
    return GestureDetector(
      onTap: isLocked
          ? () => ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Coming soon!')))
          : () {
              setState(() => _currentView = mode);
              Navigator.pop(context); // Close the BottomSheet
            },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isActive
                  ? AppColors.primaryBlue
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
                  : (isLocked ? Colors.grey : AppColors.primaryBlue),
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

  @override
  void dispose() {
    _scrollController.dispose();
    _textController.dispose();
    countdownTimer?.cancel();
    _locationCheckTimer?.cancel();
    _outOfRangeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(widget.station.nameZh, style: const TextStyle(fontSize: 16)),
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
            onPressed: _showToolList, // Open the tool list menu
          ),
        ],
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            if (_isOutOfRange)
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

            // Dynamic Content Switcher
            Expanded(child: _buildMainContent()),

            // Render text input field only when in chat view mode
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

  /// Builds the main feature view based on selected view mode
  Widget _buildMainContent() {
    switch (_currentView) {
      case StationViewMode.mascot:
        // Render the Mascot Widget
        return Center(child: MascotWidget(stationId: widget.station.id));
      case StationViewMode.canvas:
        // Pass the buff status to halve the cooldown if active
        return PixelCanvasWidget(
          stationId: widget.station.id,
          hasMascotBuff: _hasMascotBuff,
        );
      case StationViewMode.mirage:
        return MirageNoteWidget(stationId: widget.station.id);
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
              child: Text(
                message.senderName,
                style: const TextStyle(fontSize: 12, color: AppColors.textBody),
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
                  backgroundColor: AppColors.primaryBlue.withOpacity(0.2),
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
                // 如果是自己發的訊息 (isMe)，長按無效 (回傳 null)
                onLongPress: isMe
                    ? null
                    : () {
                        // 加入強烈震動回饋，讓使用者知道觸發了隱藏功能
                        HapticFeedback.heavyImpact();

                        // 一行程式碼呼叫我們寫好的共用檢舉視窗！
                        ReportDialog.show(
                          context: context,
                          reportedUserId: message.senderId,
                          stationId: widget.station.id,
                          contentType: 'chat_message', // 標記為聊天訊息
                          contentId: '', // 傳入訊息的 ID
                          contentSummary: message.text, // 傳入文字快照當鐵證
                        );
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
            color: Colors.black.withOpacity(0.05),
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
