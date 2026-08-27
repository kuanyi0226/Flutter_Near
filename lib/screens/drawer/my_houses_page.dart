// lib/pages/my_houses_page.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../classes/station.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/station/house_service.dart';
import '../chat_room_page.dart';

class MyHousesPage extends StatelessWidget {
  const MyHousesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = AppData.stationUser?.uid ?? '';

    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 採用高質感深色背景
      appBar: AppBar(
        title: Text(
          '我的${AppData.house_name}',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.titleText,
          ),
        ),
        backgroundColor: AppColors.backgroundDark, // 💡 採用深色 AppBar 背景
        foregroundColor: AppColors.titleText, // 💡 採用標題珍珠白
        iconTheme: const IconThemeData(color: AppColors.titleText),
        elevation: 0,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppColors.primaryBlue,
                ), // 💡 統一採用科技藍
              ),
            );
          }

          final data = snapshot.data!.data() as Map<String, dynamic>? ?? {};

          // 🛡️ 終極安全解析：先過濾出真正有效的房子資料
          final rawHouses = data['houses'];
          List<Map<String, dynamic>> validHouses = [];

          if (rawHouses is List) {
            for (var item in rawHouses) {
              if (item is Map) {
                validHouses.add(Map<String, dynamic>.from(item));
              }
            }
          }

          if (validHouses.isEmpty) {
            return Center(
              child: Text(
                '你目前還沒有任何${AppData.house_name}...\n去站點「星火小屋」使用 1 個星火屋種銘刻座標吧！',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.bodyText,
                  height: 1.5,
                  fontSize: 15,
                ), // 💡 採用內文灰色
              ),
            );
          }

          final rawDimEnd = data['dimEnd'];
          final Map<String, dynamic> dimEndMap = (rawDimEnd is Map)
              ? Map<String, dynamic>.from(rawDimEnd)
              : {};

          return ListView.builder(
            key: const PageStorageKey('my_houses_list'),
            itemCount: validHouses.length,
            padding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 16,
            ), // 💡 符合設計規範的 screen padding
            itemBuilder: (context, index) {
              final houseMap = validHouses[index];
              final stationId = (houseMap['stationId'] ?? '').toString().trim();
              final nameZh = (houseMap['nameZh'] ?? '未知站點').toString();
              final nameEn = (houseMap['nameEn'] ?? 'Unknown').toString();

              final Timestamp? dimEnd = dimEndMap[stationId] is Timestamp
                  ? dimEndMap[stationId] as Timestamp
                  : null;

              return _HouseTile(
                key: ValueKey(stationId),
                stationId: stationId,
                nameZh: nameZh,
                nameEn: nameEn,
                dimEnd: dimEnd,
              );
            },
          );
        },
      ),
    );
  }
}

class _HouseTile extends StatefulWidget {
  final String stationId;
  final String nameZh;
  final String nameEn;
  final Timestamp? dimEnd;

  const _HouseTile({
    super.key,
    required this.stationId,
    required this.nameZh,
    required this.nameEn,
    this.dimEnd,
  });

  @override
  State<_HouseTile> createState() => _HouseTileState();
}

class _HouseTileState extends State<_HouseTile> {
  Timer? _timer;
  int _secondsLeft = 0;
  bool _isAvailable = false;
  bool _isUsedToday = false;

  @override
  void initState() {
    super.initState();
    _updateState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateState());
  }

  @override
  void didUpdateWidget(covariant _HouseTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateState();
  }

  void _updateState() {
    final now = DateTime.now();

    if (widget.dimEnd == null) {
      _isAvailable = true;
      _isUsedToday = false;
      _secondsLeft = 0;
    } else {
      final endTime = widget.dimEnd!.toDate();
      final startTime = endTime.subtract(
        const Duration(minutes: AppData.DimTime),
      );

      if (now.isBefore(endTime)) {
        _isAvailable = false;
        _isUsedToday = false;
        _secondsLeft = endTime.difference(now).inSeconds;
      } else {
        _secondsLeft = 0;
        if (startTime.year == now.year &&
            startTime.month == now.month &&
            startTime.day == now.day) {
          _isAvailable = false;
          _isUsedToday = true;
        } else {
          _isAvailable = true;
          _isUsedToday = false;
        }
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _handleConnect() async {
    final DateTime targetEndTime;

    if (_isAvailable) {
      targetEndTime = DateTime.now().add(
        const Duration(minutes: AppData.DimTime),
      );
      await HouseService.startDimensionalConnection(
        widget.stationId,
        targetEndTime,
      );
    } else if (_secondsLeft > 0) {
      targetEndTime = widget.dimEnd!.toDate();
    } else {
      return;
    }

    if (mounted) {
      final station = Station(
        id: widget.stationId,
        nameZh: widget.nameZh,
        nameEn: widget.nameEn,
        lat: 0.0,
        lon: 0.0,
        radius: 0,
        parentId: '',
        tags: [],
      );

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ChatRoomPage(
            station: station,
            isDimensionalConnection: true,
            dimensionalEndTime: targetEndTime,
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String mmss =
        '${(_secondsLeft ~/ 60).toString().padLeft(2, '0')}:${(_secondsLeft % 60).toString().padLeft(2, '0')}';

    return Card(
      elevation: 0, // 💡 捨棄舊版 Material 陰影
      margin: const EdgeInsets.only(bottom: 16),
      color: AppColors.cardBackground, // 💡 改用深色卡片表面材質
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20.0),
      ), // 💡 採用 20.0 溫馨圓角
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.accentPink.withOpacity(0.12), // 💡 使用粉橘色微光背景襯托小屋
            borderRadius: BorderRadius.circular(12.0),
          ),
          child: const Icon(
            Icons.castle_rounded,
            color: AppColors.accentPink, // 💡 採用溫馨粉橘色
            size: 28,
          ),
        ),
        // ListTile 會自動把 trailing 按鈕占用的空間扣掉。
        // FittedBox 只在名稱超出剩餘寬度時縮小文字，並維持單行，避免蓋到按鈕。
        title: SizedBox(
          height: 28,
          width: double.infinity,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              widget.nameZh,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.titleText,
                fontSize: 18,
              ),
            ),
          ),
        ),
        subtitle: Text(
          '專屬${AppData.house_name}',
          style: const TextStyle(
            color: AppColors.bodyText,
            fontSize: 12,
          ), // 💡 採用內文灰色
        ),
        trailing: _buildActionButton(mmss),
      ),
    );
  }

  Widget _buildActionButton(String mmss) {
    if (_isAvailable) {
      // 💡 採用具備科技感發光陰影 (Glow) 且圓潤的溫馨粉橘按鈕
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16.0),
          boxShadow: const [
            BoxShadow(
              color: AppColors.glowShadow,
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: ElevatedButton.icon(
          onPressed: _handleConnect,
          icon: const Icon(Icons.stream_rounded, size: 14),
          label: const Text(
            '次元連結',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentPink, // 💡 情感互動連結按鈕
            foregroundColor: AppColors.backgroundDark, // 💡 高對比反白
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16.0),
            ),
          ),
        ),
      );
    } else if (_secondsLeft > 0) {
      // 💡 正在連結倒數中：採用科技藍按鈕加微光點綴
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16.0),
          boxShadow: const [
            BoxShadow(
              color: AppColors.glowShadow,
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: ElevatedButton(
          onPressed: _handleConnect,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryBlue, // 💡 採用科技藍
            foregroundColor: AppColors.backgroundDark, // 💡 高對比反白
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16.0),
            ),
          ),
          child: Text(
            '重新連結 ($mmss)',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
      );
    } else {
      // 💡 今日已用盡：灰色禁用按鈕，改用深色模式專屬低飽和感
      return ElevatedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.lock_clock_rounded, size: 14),
        label: const Text(
          '今日已用盡',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
        style: ElevatedButton.styleFrom(
          disabledBackgroundColor: Colors.white10, // 💡 契合暗色背景
          disabledForegroundColor: AppColors.bodyText, // 💡 內文灰字
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.0),
          ),
        ),
      );
    }
  }
}
