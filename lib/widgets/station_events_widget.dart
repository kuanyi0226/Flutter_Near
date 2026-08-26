// lib/widgets/station_events_widget.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../services/station/info_center_service.dart';
import '../services/station/chatroom_service.dart'; // 🌟 引入聊天室服務
import '../materials/app_colors.dart';
import '../materials/app_data.dart';

class StationEventsWidget extends StatefulWidget {
  final String stationId;
  final String? senderTitle;
  final String? senderAvatar;
  final String? senderBadge;

  const StationEventsWidget({
    super.key,
    required this.stationId,
    this.senderTitle,
    this.senderAvatar,
    this.senderBadge,
  });

  @override
  State<StationEventsWidget> createState() => _StationEventsWidgetState();
}

class _StationEventsWidgetState extends State<StationEventsWidget> {
  late InfoCenterService _service;
  DateTime _currentMonth = DateTime(DateTime.now().year, DateTime.now().month);

  final Color _darkBg = const Color(0xFF1E1E1E);
  final Color _gridLineColor = const Color(0xFF333333);

  @override
  void initState() {
    super.initState();
    _service = InfoCenterService(stationId: widget.stationId);
  }

  void _changeMonth(int offset) {
    setState(() {
      _currentMonth = DateTime(
        _currentMonth.year,
        _currentMonth.month + offset,
      );
    });
  }

  Widget _buildTextField(
    TextEditingController controller,
    String hint, {
    bool isNumber = false,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: hint,
        labelStyle: const TextStyle(color: Colors.white54),
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.white24),
        ),
        focusedBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: AppColors.primaryBlue),
        ),
      ),
    );
  }

  void _showCreateEventDialog() {
    final titleC = TextEditingController();
    final locationC = TextEditingController();
    final peopleC = TextEditingController();
    final notesC = TextEditingController();
    DateTime selectedTime = DateTime.now().add(const Duration(hours: 2));
    bool promoteInChat = true; // 🌟 新增：是否於聊天室宣傳 (預設開啟)

    final presetTitles = ['一起吃飯', '一起運動', '讀書會'];

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: _darkBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '發起站點活動',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 預設選項按鈕
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: presetTitles
                          .map(
                            (t) => InkWell(
                              onTap: () {
                                setDialogState(() => titleC.text = t);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryBlue.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppColors.primaryBlue,
                                  ),
                                ),
                                child: Text(
                                  t,
                                  style: const TextStyle(
                                    color: AppColors.primaryBlue,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),

                    _buildTextField(titleC, '活動名稱 (必填)'),
                    const SizedBox(height: 12),

                    // 時間選擇
                    InkWell(
                      onTap: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: selectedTime,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 90),
                          ),
                        );
                        if (date != null) {
                          final time = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(selectedTime),
                          );
                          if (time != null) {
                            setDialogState(() {
                              selectedTime = DateTime(
                                date.year,
                                date.month,
                                date.day,
                                time.hour,
                                time.minute,
                              );
                            });
                          }
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white24),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.access_time,
                              color: Colors.white54,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              DateFormat(
                                'yyyy-MM-dd HH:mm',
                              ).format(selectedTime),
                              style: const TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    _buildTextField(locationC, '集合地點'),
                    const SizedBox(height: 12),
                    // 🌟 修改提示文字，讓玩家知道不填代表不限
                    _buildTextField(
                      peopleC,
                      '需求人數 (包含自己，空白為不限)',
                      isNumber: true,
                    ),
                    const SizedBox(height: 12),
                    _buildTextField(notesC, '備註', maxLines: 3),
                    const SizedBox(height: 16),

                    // 🌟 新增：聊天室宣傳 Checkbox
                    Row(
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: promoteInChat,
                            onChanged: (val) {
                              setDialogState(
                                () => promoteInChat = val ?? false,
                              );
                            },
                            activeColor: AppColors.primaryBlue,
                            side: const BorderSide(color: Colors.white54),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          '同時於聊天室宣傳此活動',
                          style: TextStyle(color: Colors.white, fontSize: 13),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                        ),
                        onPressed: () async {
                          if (titleC.text.isEmpty) return;

                          // 🌟 如果空白或無法轉換，預設為 0 (代表不限)
                          int reqPeople = int.tryParse(peopleC.text) ?? 0;

                          Navigator.pop(ctx);
                          await _service.createEvent(
                            title: titleC.text,
                            time: selectedTime,
                            location: locationC.text,
                            requiredPeople: reqPeople,
                            proposerId: AppData.stationUser!.uid,
                            proposerName: AppData.stationUser!.userName,
                            notes: notesC.text,
                          );

                          // 🌟 若有勾選宣傳，自動在聊天室發送公告 (無 Emoji)
                          if (promoteInChat && AppData.stationUser != null) {
                            final chatService = ChatroomService(
                              stationId: widget.stationId,
                            );
                            final timeStr = DateFormat(
                              'MM/dd HH:mm',
                            ).format(selectedTime);
                            final msg =
                                '【活動招募】我剛在資訊中心發起了「${titleC.text}」！\n時間：$timeStr\n集合地點：${locationC.text}\n歡迎大家一起來參加，請至資訊中心查看詳細內容與報名。';

                            await chatService.createMessage(
                              senderId: AppData.stationUser!.uid,
                              text: msg,
                              senderName: AppData.stationUser!.userName,
                              senderImgUrl: AppData.stationUser!.imgUrl,
                              senderTitle: widget.senderTitle,
                              senderAvatar: widget.senderAvatar,
                              senderBadge: widget.senderBadge,
                            );
                          }
                        },
                        child: const Text(
                          '發布活動',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // 🌟 新增：點擊日曆格子後彈出的當日活動清單
  void _showDailyEventsDialog(
    DateTime date,
    List<Map<String, dynamic>> dailyEvents,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: _darkBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${DateFormat('yyyy / MM / dd').format(date)} 活動列表',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.5,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const BouncingScrollPhysics(),
                    itemCount: dailyEvents.length,
                    separatorBuilder: (_, __) =>
                        const Divider(color: Colors.white12),
                    itemBuilder: (context, i) {
                      final e = dailyEvents[i];
                      final eTime = (e['time'] as Timestamp).toDate();
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          e['title'],
                          style: const TextStyle(
                            color: AppColors.primaryBlue,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Text(
                            '時間: ${DateFormat('HH:mm').format(eTime)}\n發起人: ${e['proposerName']}',
                            style: const TextStyle(
                              color: Colors.white54,
                              height: 1.4,
                            ),
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: Colors.white38,
                        ),
                        onTap: () {
                          Navigator.pop(ctx);
                          _showEventDetail(e);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showEventDetail(Map<String, dynamic> event) {
    final DateTime time = (event['time'] as Timestamp).toDate();
    final List<dynamic> participants = event['participants'] ?? [];

    // 判斷是否為發起人
    final String currentUserId = AppData.stationUser?.uid ?? '';
    final bool isProposer = event['proposerId'] == currentUserId;

    final bool hasJoined = participants.contains(currentUserId);

    // 需求人數 (0 為不限)
    final int req = event['requiredPeople'] ?? 0;
    final bool isUnlimited = (req == 0);
    final bool isFull = !isUnlimited && participants.length >= req;
    final String reqStr = isUnlimited ? '不限' : req.toString();

    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: _darkBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event['title'],
                  style: const TextStyle(
                    color: AppColors.primaryBlue,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                _detailRow('發起人', event['proposerName']),
                _detailRow('時間', DateFormat('yyyy-MM-dd HH:mm').format(time)),
                _detailRow('地點', event['location']),
                _detailRow('人數', '${participants.length} / $reqStr'),
                if (event['notes'].toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    '備註:',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  Text(
                    event['notes'],
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
                const SizedBox(height: 24),

                // 🌟 底端按鈕邏輯修改
                if (isProposer)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.accentPink),
                      ),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _service.deleteEvent(event['id']);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('活動已取消')),
                          );
                        }
                      },
                      child: const Text(
                        '取消此活動',
                        style: TextStyle(
                          color: AppColors.accentPink,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                else if (!hasJoined && !isFull)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                      ),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _service.joinEvent(event['id'], currentUserId);
                      },
                      child: const Text(
                        '參加活動',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                else
                  Center(
                    child: Text(
                      hasJoined ? '您已參加此活動' : '人數已滿',
                      style: TextStyle(
                        color: hasJoined
                            ? AppColors.primaryBlue
                            : AppColors.accentPink,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 60,
            child: Text(label, style: const TextStyle(color: Colors.white54)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          color: Colors.black, // 最底層背景
          child: Column(
            children: [
              // 月份切換列
              Container(
                color: _darkBg,
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left, color: Colors.white),
                      onPressed: () => _changeMonth(-1),
                    ),
                    Text(
                      DateFormat('yyyy 年 MM 月').format(_currentMonth),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.chevron_right,
                        color: Colors.white,
                      ),
                      onPressed: () => _changeMonth(1),
                    ),
                  ],
                ),
              ),

              // 星期標頭
              Container(
                color: _darkBg,
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: const [
                    Text('S', style: TextStyle(color: Colors.white54)),
                    Text('M', style: TextStyle(color: Colors.white54)),
                    Text('T', style: TextStyle(color: Colors.white54)),
                    Text('W', style: TextStyle(color: Colors.white54)),
                    Text('T', style: TextStyle(color: Colors.white54)),
                    Text('F', style: TextStyle(color: Colors.white54)),
                    Text('S', style: TextStyle(color: Colors.white54)),
                  ],
                ),
              ),

              // 日曆網格與資料流
              Expanded(
                child: StreamBuilder<DocumentSnapshot>(
                  stream: _service.streamEvents(),
                  builder: (context, snapshot) {
                    Map<String, dynamic> eventsMap = {};
                    if (snapshot.hasData && snapshot.data!.exists) {
                      final data =
                          snapshot.data!.data() as Map<String, dynamic>? ?? {};
                      eventsMap = data['events'] as Map<String, dynamic>? ?? {};
                    }

                    // 計算當月天數與偏移
                    int daysInMonth = DateTime(
                      _currentMonth.year,
                      _currentMonth.month + 1,
                      0,
                    ).day;
                    int firstWeekday = DateTime(
                      _currentMonth.year,
                      _currentMonth.month,
                      1,
                    ).weekday;
                    int offset = firstWeekday == 7 ? 0 : firstWeekday;

                    final now = DateTime.now();

                    return GridView.builder(
                      padding: EdgeInsets.zero,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 7,
                            childAspectRatio: 0.6, // 拉長格子比例符合設計圖
                          ),
                      itemCount: 42, // 固定 6 週
                      itemBuilder: (context, index) {
                        int day = index - offset + 1;
                        bool isValidDay = day > 0 && day <= daysInMonth;

                        // 🌟 判斷是否為今日
                        bool isToday =
                            _currentMonth.year == now.year &&
                            _currentMonth.month == now.month &&
                            day == now.day;

                        List<Map<String, dynamic>> dailyEvents = [];
                        if (isValidDay) {
                          eventsMap.forEach((key, val) {
                            final e = Map<String, dynamic>.from(val);
                            final DateTime eTime = (e['time'] as Timestamp)
                                .toDate();
                            if (eTime.year == _currentMonth.year &&
                                eTime.month == _currentMonth.month &&
                                eTime.day == day) {
                              dailyEvents.add(e);
                            }
                          });
                          // 依照時間排序
                          dailyEvents.sort(
                            (a, b) => (a['time'] as Timestamp).compareTo(
                              b['time'] as Timestamp,
                            ),
                          );
                        }

                        return GestureDetector(
                          // 🌟 整格點擊事件：如果有效且有活動，則彈出日列表
                          onTap: (!isValidDay || dailyEvents.isEmpty)
                              ? null
                              : () {
                                  _showDailyEventsDialog(
                                    DateTime(
                                      _currentMonth.year,
                                      _currentMonth.month,
                                      day,
                                    ),
                                    dailyEvents,
                                  );
                                },
                          child: Container(
                            decoration: BoxDecoration(
                              color: _darkBg,
                              border: Border(
                                right: BorderSide(
                                  color: _gridLineColor,
                                  width: 0.5,
                                ),
                                bottom: BorderSide(
                                  color: _gridLineColor,
                                  width: 0.5,
                                ),
                              ),
                            ),
                            child: !isValidDay
                                ? const SizedBox()
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // 🌟 今日日期 Highlight
                                      Container(
                                        margin: const EdgeInsets.only(
                                          left: 4,
                                          top: 4,
                                        ),
                                        width: 24,
                                        height: 24,
                                        alignment: Alignment.center,
                                        decoration: isToday
                                            ? const BoxDecoration(
                                                color: AppColors.primaryBlue,
                                                shape: BoxShape.circle,
                                              )
                                            : null,
                                        child: Text(
                                          day.toString(),
                                          style: TextStyle(
                                            color: isToday
                                                ? Colors.white
                                                : Colors.white.withOpacity(0.8),
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      // 若該日活動太多，ListView 自然會把超出的裁切，點擊格子本身即可看全部
                                      Expanded(
                                        child: ListView.builder(
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          itemCount: dailyEvents.length,
                                          itemBuilder: (ctx, i) {
                                            final e = dailyEvents[i];
                                            return Container(
                                              margin: const EdgeInsets.only(
                                                bottom: 2,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 4,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: AppColors.primaryBlue
                                                    .withOpacity(0.8),
                                                borderRadius:
                                                    const BorderRadius.only(
                                                      topRight: Radius.circular(
                                                        4,
                                                      ),
                                                      bottomRight:
                                                          Radius.circular(4),
                                                    ),
                                              ),
                                              child: Text(
                                                e['title'],
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Positioned(
          bottom: 50,
          right: 24,
          child: FloatingActionButton(
            backgroundColor: AppColors.primaryBlue,
            onPressed: _showCreateEventDialog,
            child: const Icon(Icons.add, color: Colors.white, size: 28),
          ),
        ),
      ],
    );
  }
}
