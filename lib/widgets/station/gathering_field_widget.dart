// lib/widgets/gathering_field_widget.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../materials/app_data.dart';
import '../../services/achievement_service.dart';
import '../../services/station/gathering_service.dart';
import '../../classes/station_user.dart';

class GatheringFieldWidget extends StatefulWidget {
  final String stationId;

  const GatheringFieldWidget({super.key, required this.stationId});

  @override
  State<GatheringFieldWidget> createState() => _GatheringFieldWidgetState();
}

class _GatheringFieldWidgetState extends State<GatheringFieldWidget> {
  Timer? _dailyRefreshTimer;

  @override
  void initState() {
    super.initState();
    // Refresh the UI periodically to handle daily energy reset
    _dailyRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _dailyRefreshTimer?.cancel();
    super.dispose();
  }

  // Get current energy and reset it if a new day has started
  int _getCurrentEnergy() {
    final user = AppData.stationUser;
    if (user == null) return 0;

    String today = DateFormat('yyyyMMdd').format(DateTime.now());
    String lastUpdated = user.energy['lastUpdated'] ?? '';

    if (lastUpdated != today) {
      AppData.stationUser = StationUser(
        uid: user.uid,
        userName: user.userName,
        imgUrl: user.imgUrl,
        coin: user.coin,
        notification: user.notification,
        energy: {'current': 100, 'lastUpdated': today},
      );
      return 100;
    }
    return user.energy['current'] ?? 100;
  }

  // Helper method to determine if a slot is truly empty or has expired
  bool _isSlotAvailable(Map<String, dynamic> slotData) {
    final state = slotData['state'] ?? 'empty';
    if (state == 'empty') return true;

    final Timestamp? startTs = slotData['startTime'];
    final int qty = slotData['qty'] ?? 0;
    if (startTs == null) return true;

    final startTime = startTs.toDate();
    final finishTime = startTime.add(
      Duration(hours: qty * GatheringService.hoursPerUnit),
    );
    final expireTime = finishTime.add(
      const Duration(hours: GatheringService.expireHours),
    );

    // If current time is past the expiration time, treat it as an empty slot
    if (DateTime.now().isAfter(expireTime)) {
      return true;
    }
    return false;
  }

  void _showPurchaseDialog(BuildContext context, int slotIndex) {
    int currentEnergy = _getCurrentEnergy();
    int maxQty = (currentEnergy ~/ GatheringService.energyPerUnit).clamp(0, 20);
    int selectedQty = maxQty > 0 ? 1 : 0;
    bool isDeploying = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            int energyRequired = selectedQty * GatheringService.energyPerUnit;
            int timeRequired = selectedQty * GatheringService.hoursPerUnit;

            return Dialog(
              backgroundColor: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF161816),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.amber.withOpacity(0.5),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.8),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.engineering_rounded,
                      color: Colors.amber,
                      size: 48,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '放置採集器',
                      style: TextStyle(
                        color: Colors.amber,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(color: Colors.white24, thickness: 2),
                    const SizedBox(height: 12),
                    const Text(
                      '租用費: 15 枚站緣幣',
                      style: TextStyle(
                        color: Colors.white70,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (maxQty == 0)
                      const Text(
                        '警告：精力耗盡，請等待明日重置',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                        ),
                        textAlign: TextAlign.center,
                      )
                    else ...[
                      Text(
                        '開採目標: $selectedQty 單位 微光源砂',
                        style: const TextStyle(
                          color: Colors.cyanAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Slider(
                        value: selectedQty.toDouble(),
                        min: 1,
                        max: maxQty.toDouble(),
                        divisions: maxQty > 1 ? maxQty - 1 : 1,
                        activeColor: Colors.amber,
                        inactiveColor: Colors.white12,
                        onChanged: isDeploying
                            ? null
                            : (val) => setDialogState(
                                () => selectedQty = val.toInt(),
                              ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '消耗精力: $energyRequired / $currentEnergy',
                              style: const TextStyle(
                                color: Colors.redAccent,
                                fontFamily: 'monospace',
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '預計耗時: $timeRequired 小時',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          border: Border.all(
                            color: Colors.redAccent.withOpacity(0.5),
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.redAccent,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '注意：完成後必須在 24 小時內採收，否則物資將會消散！',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        if (!isDeploying)
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text(
                              '取消',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                        if (maxQty > 0)
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.amber,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: isDeploying
                                ? null
                                : () async {
                                    setDialogState(() => isDeploying = true);
                                    try {
                                      await GatheringService.startGathering(
                                        stationId: widget.stationId,
                                        slotIndex: slotIndex,
                                        quantity: selectedQty,
                                      );
                                      if (mounted) {
                                        Navigator.pop(ctx);
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              '採集器放置成功！',
                                              style: TextStyle(
                                                fontFamily: 'monospace',
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        setDialogState(
                                          () => isDeploying = false,
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              e.toString().replaceAll(
                                                'Exception: ',
                                                '',
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                            child: isDeploying
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 3,
                                    ),
                                  )
                                : const Text(
                                    '放置',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                          ),
                      ],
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

  void _handleSlotTap(
    BuildContext context,
    int index,
    Map<String, dynamic> slotData,
  ) async {
    final ownerId = slotData['ownerId'];
    final currentUserId = AppData.stationUser?.uid;

    // Check if slot is available (empty or expired)
    if (_isSlotAvailable(slotData)) {
      _showPurchaseDialog(context, index);
    } else {
      // Slot is occupied and active
      if (ownerId != null && ownerId != currentUserId) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '警告：存取被拒。這不是你的設備。',
              style: TextStyle(fontFamily: 'monospace'),
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      // Try to harvest
      try {
        await GatheringService.harvestSlot(
          stationId: widget.stationId,
          slotIndex: index,
          slotData: slotData,
        );

        final int gatheredQty = slotData['qty'] ?? 1;
        AchievementService.trackProgress(
          achievementId: 'gather_lumen_sand_count',
          count: gatheredQty,
        );

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '回收完畢！$gatheredQty 個微光源砂已儲存至背包。',
              style: TextStyle(fontFamily: 'monospace'),
            ),
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = AppData.stationUser?.uid ?? '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1113),
        border: const Border(
          top: BorderSide(color: Color(0xFF333A40), width: 3),
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black, blurRadius: 10, offset: Offset(0, -5)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(userId)
                .snapshots(),
            builder: (context, userSnap) {
              int currentEnergy = 100;

              if (userSnap.hasData && userSnap.data!.exists) {
                final userData = userSnap.data!.data() as Map<String, dynamic>;
                String today = DateFormat('yyyyMMdd').format(DateTime.now());
                Map<String, dynamic>? energyData = userData['energy'];
                String lastUpdated = energyData?['lastUpdated'] ?? '';

                if (lastUpdated != today) {
                  currentEnergy = 100;
                  AppData.stationUser = StationUser(
                    uid: userData['uid'] ?? '',
                    userName: userData['userName'] ?? '匿名用戶',
                    imgUrl: userData['imgUrl'],
                    coin: userData['coin'] ?? 0,
                    notification: userData['notification'] ?? {'mail': false},
                    energy: {'current': 100, 'lastUpdated': today},
                  );
                } else {
                  currentEnergy = energyData?['current'] ?? 100;
                  AppData.stationUser = StationUser.fromJson(userData);
                }
              } else {
                currentEnergy = _getCurrentEnergy();
              }

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.battery_charging_full_rounded,
                      color: Colors.amber,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '精力',
                          style: TextStyle(
                            color: Colors.white54,
                            fontSize: 10,
                            fontFamily: 'monospace',
                          ),
                        ),
                        Text(
                          '$currentEnergy / 100',
                          style: const TextStyle(
                            color: Colors.amber,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 24),

          StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('stations')
                .doc(widget.stationId)
                .collection('gatherings')
                .doc('shared_field')
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const SizedBox(
                  height: 200,
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.amber),
                  ),
                );
              }

              final data = snapshot.data!.data() as Map<String, dynamic>? ?? {};
              final slotsData = data['slots'] as Map<String, dynamic>? ?? {};

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 0.65,
                ),
                itemCount: 8,
                itemBuilder: (context, index) {
                  final slot =
                      slotsData[index.toString()] ?? {'state': 'empty'};
                  return GestureDetector(
                    onTap: () => _handleSlotTap(context, index, slot),
                    child: _SlotUI(slotData: slot, currentUserId: userId),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SlotUI extends StatefulWidget {
  final Map<String, dynamic> slotData;
  final String currentUserId;

  const _SlotUI({required this.slotData, required this.currentUserId});

  @override
  State<_SlotUI> createState() => _SlotUIState();
}

class _SlotUIState extends State<_SlotUI> with TickerProviderStateMixin {
  Timer? _timer;
  late AnimationController _spinController;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() {});
    });

    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _spinController.dispose();
    super.dispose();
  }

  String _formatDuration(Duration duration) {
    if (duration.isNegative) return "00:00:00";
    String twoDigits(int n) => n.toString().padLeft(2, "0");
    String twoDigitMinutes = twoDigits(duration.inMinutes.remainder(60));
    String twoDigitSeconds = twoDigits(duration.inSeconds.remainder(60));
    return "${twoDigits(duration.inHours)}:$twoDigitMinutes:$twoDigitSeconds";
  }

  bool _isSlotAvailable() {
    final state = widget.slotData['state'] ?? 'empty';
    if (state == 'empty') return true;

    final Timestamp? startTs = widget.slotData['startTime'];
    final int qty = widget.slotData['qty'] ?? 0;
    if (startTs == null) return true;

    final startTime = startTs.toDate();
    final finishTime = startTime.add(
      Duration(hours: qty * GatheringService.hoursPerUnit),
    );
    final expireTime = finishTime.add(
      const Duration(hours: GatheringService.expireHours),
    );

    if (DateTime.now().isAfter(expireTime)) return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final ownerId = widget.slotData['ownerId'];
    final bool isOwner = (ownerId == widget.currentUserId);
    final bool isAvailable = _isSlotAvailable();

    if (isAvailable) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1A1C1E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Colors.black87,
              blurRadius: 8,
              offset: Offset(2, 4),
            ),
          ],
        ),
        child: const Center(
          child: Icon(Icons.add_rounded, color: Colors.white24, size: 56),
        ),
      );
    }

    final Timestamp? startTs = widget.slotData['startTime'];
    final int qty = widget.slotData['qty'] ?? 0;
    if (startTs == null) return const SizedBox.shrink();

    final startTime = startTs.toDate();
    final finishTime = startTime.add(
      Duration(hours: qty * GatheringService.hoursPerUnit),
    );
    final now = DateTime.now();

    Widget machineVisual;
    String timeText = "";
    String statusLabel = "";
    Color themeColor;
    Color bgColor;

    if (!isOwner) {
      themeColor = Colors.blueGrey;
      bgColor = const Color(0xFF181C20);
      statusLabel = "他人的採集器";
      timeText = "LOCKED";
      machineVisual = Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.ev_station_rounded,
            color: Colors.blueGrey.shade800,
            size: 48,
          ),
          const Icon(Icons.lock_rounded, color: Colors.white54, size: 20),
        ],
      );
    } else {
      if (now.isAfter(finishTime)) {
        themeColor = Colors.cyanAccent;
        bgColor = const Color(0xFF0D2525);
        final expireTime = finishTime.add(
          const Duration(hours: GatheringService.expireHours),
        );
        Duration timeLeft = expireTime.difference(now);
        statusLabel = "請於以下時間內採收";
        timeText = _formatDuration(timeLeft);

        machineVisual = ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
          child: Image.asset(
            'assets/img/collections/materials/lumen_sand.png',
            fit: BoxFit.cover, // Expand image to fill the entire container
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (ctx, err, stack) => const Icon(
              Icons.auto_awesome,
              color: Colors.cyanAccent,
              size: 48,
            ),
          ),
        );
      } else {
        themeColor = Colors.amber;
        bgColor = const Color(0xFF262010);
        Duration timeLeft = finishTime.difference(now);
        statusLabel = "採集完成剩餘時間";
        timeText = _formatDuration(timeLeft);
        machineVisual = Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.ev_station_rounded, color: Colors.amber, size: 48),
            Positioned(
              top: 12,
              child: RotationTransition(
                turns: _spinController,
                child: const Icon(
                  Icons.settings,
                  color: Colors.black87,
                  size: 16,
                ),
              ),
            ),
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: Colors.amberAccent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.amber.withOpacity(0.8),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: themeColor.withOpacity(isOwner ? 0.8 : 0.4),
          width: (isOwner && now.isAfter(finishTime)) ? 2.5 : 1.5,
        ),
        boxShadow: [
          const BoxShadow(
            color: Colors.black87,
            blurRadius: 8,
            offset: Offset(2, 4),
          ),
          if (isOwner && now.isAfter(finishTime))
            BoxShadow(
              color: Colors.cyanAccent.withOpacity(0.2),
              blurRadius: 15,
              spreadRadius: 2,
            ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // 🌟 拔除 Center，讓裡面的 Stack 能夠展開填滿整個 Expanded 區塊
          Expanded(child: machineVisual),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: BoxDecoration(
              color: themeColor.withOpacity(0.15),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(10),
              ),
            ),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      color: themeColor.withOpacity(0.8),
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    timeText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: themeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      letterSpacing: 1.0,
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
}
