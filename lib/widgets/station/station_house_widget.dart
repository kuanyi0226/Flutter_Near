// lib/widgets/station_house_widget.dart

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/achievement_service.dart';
import '../../services/station/house_service.dart';
import '../../materials/app_data.dart';
import '../../materials/app_colors.dart';

class StationHouseWidget extends StatefulWidget {
  final String stationId;
  final String stationNameZh;
  final String stationNameEn;

  const StationHouseWidget({
    super.key,
    required this.stationId,
    required this.stationNameZh,
    required this.stationNameEn,
  });

  @override
  State<StationHouseWidget> createState() => _StationHouseWidgetState();
}

class _StationHouseWidgetState extends State<StationHouseWidget> {
  bool _isBuying = false;

  Future<void> _handleBuyHouse() async {
    final currentCoins = AppData.stationUser?.coin ?? 0;
    if (currentCoins < 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('站緣幣不足！快去餵食光精靈獲取吧'),
          backgroundColor: AppColors.accentPink,
        ),
      );
      return;
    }

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text(
            '銘刻${AppData.house_name}',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const Text('確定要花費 100 枚站緣幣，在此地建立專屬${AppData.house_name}嗎？'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.purpleAccent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('確認銘刻', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    setState(() => _isBuying = true);
    try {
      final remainingCoins = await HouseService.buyHouse(
        widget.stationId,
        widget.stationNameZh,
        widget.stationNameEn,
      );
      if (mounted) {
        AchievementService.trackProgress(
          achievementId: 'house_count',
          count: 1,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('置產成功！你已將靈魂銘刻於此 (剩餘站緣幣: $remainingCoins)'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.accentPink,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBuying = false);
      }
    }
  }

  Future<void> _handleEditName(String currentName) async {
    final controller = TextEditingController(text: currentName);

    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '修改房名',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: TextField(
          controller: controller,
          maxLength: 20,
          decoration: const InputDecoration(
            hintText: '輸入新的房名',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.purpleAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('確認', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (newName == null || newName.isEmpty) return;

    try {
      await HouseService.updateHouseName(widget.stationId, newName);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('房名已更新！'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('更新失敗：$e'),
            backgroundColor: AppColors.accentPink,
          ),
        );
      }
    }
  }

  Widget _buildHouseModel(String ownerName, bool isMine) {
    return Container(
      width: 160,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                constraints: const BoxConstraints(maxWidth: 110),
                decoration: BoxDecoration(
                  color: isMine ? Colors.purpleAccent : Colors.black87,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: (isMine ? Colors.purpleAccent : Colors.black)
                          .withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  ownerName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (isMine) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () => _handleEditName(ownerName),
                  child: const Icon(
                    Icons.edit_rounded,
                    size: 16,
                    color: Colors.purpleAccent,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isMine
                      ? [Colors.purple.shade300, Colors.deepPurple.shade900]
                      : [Colors.cyan.shade300, Colors.blue.shade900],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: (isMine ? Colors.purple : Colors.cyan).withValues(
                      alpha: 0.4,
                    ),
                    blurRadius: 20,
                    spreadRadius: 2,
                    offset: const Offset(0, 8),
                  ),
                ],
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.3),
                  width: 2,
                ),
              ),
              child: const Center(
                child: Icon(
                  Icons.holiday_village_rounded,
                  size: 80,
                  color: Colors.white70,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: 100,
            height: 10,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(50),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = AppData.stationUser?.uid ?? '';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
          child: Column(
            children: [
              const Icon(
                Icons.castle_rounded,
                color: Colors.purpleAccent,
                size: 48,
              ),
              const SizedBox(height: 16),
              const Text(
                '站點${AppData.house_name}',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textTitle,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '銘刻座標，賦予靈魂棲息之處\n擁有者即使不在站點附近，也能透過次元連結此處',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: HouseService.streamStationHouses(widget.stationId),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final houses = snapshot.data!.docs;
              if (houses.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.landscape_rounded,
                        size: 60,
                        color: Colors.grey.shade300,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '此地尚無人駐足...',
                        style: TextStyle(color: Colors.grey.shade500),
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: houses.length,
                itemBuilder: (context, index) {
                  final data = houses[index].data() as Map<String, dynamic>;
                  final ownerId = houses[index].id;
                  final isMine = ownerId == currentUserId;
                  return _buildHouseModel(data['ownerName'] ?? '神秘人', isMine);
                },
              );
            },
          ),
        ),

        StreamBuilder<QuerySnapshot>(
          stream: HouseService.streamStationHouses(widget.stationId),
          builder: (context, snapshot) {
            bool isOwner = false;
            if (snapshot.hasData) {
              isOwner = snapshot.data!.docs.any(
                (doc) => doc.id == currentUserId,
              );
            }

            if (isOwner) {
              return Container(
                padding: const EdgeInsets.all(24),
                child: const Text(
                  '你已擁有此處的${AppData.house_name}',
                  style: TextStyle(
                    color: Colors.purpleAccent,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2.0,
                  ),
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.all(24.0),
              child: ElevatedButton.icon(
                onPressed: _isBuying ? null : _handleBuyHouse,
                icon: const Icon(Icons.add_home_rounded),
                label: _isBuying
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        '銘刻此地 (-100 站緣幣)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purpleAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                  elevation: 6,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
