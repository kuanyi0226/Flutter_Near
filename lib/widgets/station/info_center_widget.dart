// lib/widgets/info_center_widget.dart
import 'package:flutter/material.dart';
import '../../materials/app_colors.dart';
import '../station_events_widget.dart';
import 'wiki_widget.dart';

class InfoCenterWidget extends StatefulWidget {
  final String stationId;
  final String? senderTitle;
  final String? senderAvatar;
  final String? senderBadge;
  final ValueChanged<bool>? onWikiEditorVisibilityChanged;

  const InfoCenterWidget({
    super.key,
    required this.stationId,
    this.senderTitle,
    this.senderAvatar,
    this.senderBadge,
    this.onWikiEditorVisibilityChanged,
  });

  @override
  State<InfoCenterWidget> createState() => _InfoCenterWidgetState();
}

class _InfoCenterWidgetState extends State<InfoCenterWidget> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 頂部導覽列
        Container(
          color: const Color(0xFF151515),
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [_buildTab('站點活動', 0), _buildTab('站點 Wiki', 1)],
          ),
        ),
        // 內容區塊
        Expanded(
          child: _currentIndex == 0
              ? StationEventsWidget(
                  stationId: widget.stationId,
                  senderTitle: widget.senderTitle,
                  senderAvatar: widget.senderAvatar,
                  senderBadge: widget.senderBadge,
                )
              : WikiWidget(
                  stationId: widget.stationId,
                  onEditorVisibilityChanged:
                      widget.onWikiEditorVisibilityChanged,
                ),
        ),
      ],
    );
  }

  Widget _buildTab(String title, int index) {
    bool isActive = _currentIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primaryBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive ? AppColors.primaryBlue : AppColors.textBody,
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isActive ? Colors.white : AppColors.textBody,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
