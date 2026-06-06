// lib/pages/my_houses_page.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../services/house_service.dart';
import '../services/station_service.dart';
import 'chat_room_page.dart';

class MyHousesPage extends StatelessWidget {
  const MyHousesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = AppData.stationUser?.uid ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '我的駐靈地',
          style: TextStyle(fontWeight: FontWeight.bold),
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
            return const Center(
              child: Text(
                '你目前還沒有任何駐靈地...\n去站點花費 100 站緣幣銘刻座標吧！',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, height: 1.5),
              ),
            );
          }

          final Map<String, dynamic> dimEndMap =
              (data['dimEnd'] as Map<String, dynamic>?) ?? {};

          return ListView.builder(
            itemCount: houses.length,
            padding: const EdgeInsets.all(16),
            itemBuilder: (context, index) {
              final stationId = houses[index].toString();
              final Timestamp? dimEnd = dimEndMap[stationId] as Timestamp?;

              return _HouseTile(stationId: stationId, dimEnd: dimEnd);
            },
          );
        },
      ),
    );
  }
}

// 🌌 獨立的 Tile Widget，負責自己的倒數計時與按鈕狀態
class _HouseTile extends StatefulWidget {
  final String stationId;
  final Timestamp? dimEnd;

  const _HouseTile({required this.stationId, this.dimEnd});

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

  void _handleConnect() async {
    final station = StationService.getStationById(widget.stationId);
    if (station == null) return;

    DateTime targetEndTime;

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
    final station = StationService.getStationById(widget.stationId);

    String mmss =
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
          station?.nameZh ?? '未知站點',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: const Text(
          '專屬駐靈地',
          style: TextStyle(color: Colors.grey, fontSize: 12),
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
