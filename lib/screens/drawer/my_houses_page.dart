// lib/pages/my_houses_page.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../classes/station.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/house_service.dart';
import '../chat_room_page.dart';

class MyHousesPage extends StatelessWidget {
  const MyHousesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = AppData.stationUser?.uid ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '我的${AppData.house_name}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textTitle,
        elevation: 1,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!.data() as Map<String, dynamic>? ?? {};
          final List<dynamic> houses = data['houses'] ?? [];

          if (houses.isEmpty) {
            return Center(
              child: Text(
                '你目前還沒有任何${AppData.house_name}...\n去站點花費 100 站緣幣銘刻座標吧！',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, height: 1.5),
              ),
            );
          }

          final Map<String, dynamic> dimEndMap =
              (data['dimEnd'] as Map<String, dynamic>?) ?? {};

          return ListView.builder(
            key: const PageStorageKey('my_houses_list'),
            itemCount: houses.length,
            padding: const EdgeInsets.all(16),
            itemBuilder: (context, index) {
              // ✅ 每個 element 是 map
              final houseMap = houses[index] as Map<String, dynamic>;
              final stationId = (houseMap['stationId'] ?? '').toString().trim();
              final nameZh = (houseMap['nameZh'] ?? '未知站點').toString();
              final nameEn = (houseMap['nameEn'] ?? 'Unknown').toString();
              final Timestamp? dimEnd = dimEndMap[stationId] as Timestamp?;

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
      final startTime = endTime.subtract(const Duration(minutes: 10));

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
      targetEndTime = DateTime.now().add(const Duration(minutes: 10));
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
      // ✅ 直接用 widget 上的資料組 Station，不需要 fetch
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
      elevation: 4,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 12,
        ),
        leading: const Icon(
          Icons.castle_rounded,
          color: Colors.purpleAccent,
          size: 36,
        ),
        title: Text(
          widget.nameZh,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '專屬${AppData.house_name}',
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        trailing: _buildActionButton(mmss),
      ),
    );
  }

  Widget _buildActionButton(String mmss) {
    if (_isAvailable) {
      return ElevatedButton.icon(
        onPressed: _handleConnect,
        icon: const Icon(Icons.stream_rounded, size: 16),
        label: const Text('次元連結'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.purpleAccent,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      );
    } else if (_secondsLeft > 0) {
      return ElevatedButton.icon(
        onPressed: _handleConnect,
        label: Text('重新連結 ($mmss)'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.orangeAccent.shade700,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      );
    } else {
      return ElevatedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.lock_clock_rounded, size: 16),
        label: const Text('今日已用盡'),
        style: ElevatedButton.styleFrom(
          disabledBackgroundColor: Colors.grey.shade300,
          disabledForegroundColor: Colors.grey.shade600,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      );
    }
  }
}
