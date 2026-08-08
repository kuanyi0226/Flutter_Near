// lib/widgets/mirage_note_widget.dart

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:near/services/achievement_service.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../limited_time_events/core/limited_time_event_manager.dart';
import '../../limited_time_events/core/limited_time_event_reward.dart';
import '../../services/station/mirage_note_service.dart';
import '../../classes/mirage_note.dart';
import '../report_dialog.dart';

// =========================================================================
// 🚀 效能優化核心：直接使用底層 Canvas 繪製像素，取代萬個 Container 元件
// =========================================================================
class TotemPainter extends CustomPainter {
  final List<int> pixels;
  final int gridSize;

  TotemPainter({required this.pixels, required this.gridSize});

  @override
  void paint(Canvas canvas, Size size) {
    // 預先計算每一格像素的寬高
    final double pixelWidth = size.width / gridSize;
    final double pixelHeight = size.height / gridSize;
    final Paint paint = Paint();

    for (int i = 0; i < pixels.length; i++) {
      // 效能再提升：如果是完全透明的顏色或預設的 0，直接跳過不畫
      if (pixels[i] == 0 || Color(pixels[i]).alpha == 0) continue;

      final int x = i % gridSize;
      final int y = i ~/ gridSize;

      paint.color = Color(pixels[i]);
      canvas.drawRect(
        Rect.fromLTWH(x * pixelWidth, y * pixelHeight, pixelWidth, pixelHeight),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant TotemPainter oldDelegate) {
    return oldDelegate.pixels != pixels;
  }
}

class MirageNoteWidget extends StatefulWidget {
  final String stationId;

  const MirageNoteWidget({super.key, required this.stationId});

  @override
  State<MirageNoteWidget> createState() => _MirageNoteWidgetState();
}

class _MirageNoteWidgetState extends State<MirageNoteWidget> {
  late MirageNoteService _noteService;

  final TextEditingController _contentController = TextEditingController();
  bool _showOnCover = false;

  // Disconnect Firebase real-time stream state management
  StreamSubscription<List<MirageNote>>? _notesSub;
  List<MirageNote> _notes = [];
  List<MirageNote>? _pendingNotes;
  bool _isLoadingNotes = true;
  bool _isFreezingStream = false;

  // Animation and UI states
  String? _processingNoteId;
  String? _animatingNoteId;
  bool _isLeavingNote = false;
  bool _isComposing = false;
  MirageNote? _openedNote;

  @override
  void initState() {
    super.initState();
    _noteService = MirageNoteService(stationId: widget.stationId);

    _notesSub = _noteService.streamAvailableNotes().listen(
      (newNotes) {
        if (_isFreezingStream) {
          _pendingNotes = newNotes;
        } else {
          if (mounted) {
            setState(() {
              _notes = newNotes;
              _isLoadingNotes = false;
            });
          }
        }
      },
      onError: (e) {
        debugPrint('Stream error: $e');
        if (mounted) {
          setState(() => _isLoadingNotes = false);
        }
      },
    );
  }

  @override
  void dispose() {
    _notesSub?.cancel();
    _contentController.dispose();
    super.dispose();
  }

  void _releaseStreamFreeze() {
    if (mounted) {
      setState(() {
        _processingNoteId = null;
        _animatingNoteId = null;
        _isFreezingStream = false;
        if (_pendingNotes != null) {
          _notes = _pendingNotes!;
          _pendingNotes = null;
        }
      });
    }
  }

  Future<void> _handlePickUp(String noteId) async {
    setState(() {
      _processingNoteId = noteId;
      _isFreezingStream = true;
    });

    try {
      final note = await _noteService.pickUpNote(noteId);

      if (note != null) {
        if (mounted) {
          setState(() {
            _processingNoteId = null;
            _animatingNoteId = noteId;
          });
        }

        await Future.delayed(const Duration(milliseconds: 800));

        if (mounted) {
          setState(() {
            _openedNote = note;
          });
          _releaseStreamFreeze();
        }
      } else {
        _releaseStreamFreeze();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                '這張蜃景字條剛剛被別人搶先一步撿走了...',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              backgroundColor: AppColors.accentPink,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4.0),
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error picking up note: $e');
      _releaseStreamFreeze();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              '感知干擾，請稍後再試',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: AppColors.accentPink,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4.0),
            ),
          ),
        );
      }
    }
  }

  Future<void> _handleLeaveNote() async {
    final text = _contentController.text.trim();

    if (text.length < AppData.MirageNoteLength) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.backgroundDark,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '字數不足，幻象無法凝聚...\n(目前 ${text.length} 字，還需 ${AppData.MirageNoteLength - text.length} 字)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.backgroundDark,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.accentPink, // 💡 採用溫馨粉橘色
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4.0),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    setState(() => _isLeavingNote = true);
    try {
      await _noteService.leaveNote(content: text, showOnCover: _showOnCover);
      AchievementService.trackProgress(achievementId: 'mirage_count', count: 1);

      final userId = AppData.stationUser?.uid ?? '';
      final limitedRewards =
          await LimitedTimeEventManager.instance.handleStationFacilityUse(
        userId: userId,
        stationId: widget.stationId,
        facilityId: LimitedTimeEventStationFacility.mirageNoteLeave,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '你的秘密已化為幻象留在這裡了'
              '${limitedRewards.isEmpty ? '' : '\n獲得活動素材：${limitedRewards.displayText}'}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.backgroundDark,
              ),
            ),
            backgroundColor: AppColors.primaryBlue, // 💡 成功採用主要科技藍
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4.0),
            ),
          ),
        );
        setState(() {
          _isComposing = false;
          _contentController.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              '留下字條失敗',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: AppColors.accentPink,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4.0),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLeavingNote = false);
    }
  }

  Widget _buildTotemGrid(List<int> pixels, double size) {
    if (pixels.isEmpty) return const SizedBox();

    int gridSize = math.sqrt(pixels.length).toInt();
    if (gridSize * gridSize != pixels.length) {
      gridSize = 16;
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.backgroundDark, // 💡 全息圖騰底座改用深背景
        border: Border.all(color: Colors.white10, width: 0.8),
        borderRadius: BorderRadius.circular(4.0),
        boxShadow: const [
          BoxShadow(
            color: AppColors.softShadow,
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3.0),
        child: CustomPaint(
          size: Size(size, size),
          painter: TotemPainter(pixels: pixels, gridSize: gridSize),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_openedNote != null) return _buildReadNoteView();
    if (_isComposing) return _buildComposeView();
    return _buildDiscoveryView();
  }

  Widget _buildDiscoveryView() {
    Widget listContent;

    if (_isLoadingNotes) {
      listContent = const Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryBlue),
        ),
      );
    } else if (_notes.isEmpty) {
      listContent = const Center(
        child: Text(
          '此地目前沒有其他人的幻象字條...\n留下一則字條吧。',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.bodyText,
            height: 1.5,
            fontSize: 14,
          ),
        ),
      );
    } else {
      listContent = ListView.builder(
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 8,
        ), // 💡 採用 20 標準水平邊距
        itemCount: _notes.length,
        itemBuilder: (context, index) {
          final note = _notes[index];
          final displayName = note.showOnCover ? note.senderName : '神秘人';
          final isProcessingThisNote = _processingNoteId == note.id;
          final isAnimatingThisNote = _animatingNoteId == note.id;

          final Color mascotTrackColor = const Color(0xFF2A1535); // 💡 精緻暗紫全息調
          final Color standardTrackColor = AppColors.cardBackground;

          return AnimatedSlide(
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeInOutCubic,
            offset: isAnimatingThisNote ? const Offset(1.2, 0) : Offset.zero,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 800),
              opacity: isAnimatingThisNote ? 0.0 : 1.0,
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  gradient: note.isMascot
                      ? LinearGradient(
                          colors: [
                            mascotTrackColor,
                            mascotTrackColor.withOpacity(0.6),
                          ],
                        )
                      : null,
                  color: note.isMascot ? null : standardTrackColor,
                  borderRadius: BorderRadius.circular(4.0), // 統一低圓角語彙
                  border: Border.all(
                    color: note.isMascot
                        ? AppColors.accentPink.withOpacity(0.4) // 💡 光精靈改用溫馨粉外框
                        : AppColors.primaryBlue.withOpacity(
                            0.15,
                          ), // 💡 一般改用科技藍微邊框
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: note.isMascot
                          ? AppColors.glowShadow
                          : AppColors.softShadow,
                      blurRadius: note.isMascot ? 16 : 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  title: Row(
                    children: [
                      if (note.isMascot)
                        const Icon(
                          Icons.stars_rounded,
                          color: AppColors.accentPink, // 💡 改用全域溫馨點綴粉橘色
                          size: 16,
                        ),
                      if (note.isMascot) const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '來自 $displayName 的字條',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AppColors.titleText, // 💡 採用珍珠白
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  subtitle: const Padding(
                    padding: EdgeInsets.only(top: 2.0),
                    child: Text(
                      '未讀取的幻象...',
                      style: TextStyle(
                        color: AppColors.bodyText,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  trailing: ElevatedButton(
                    onPressed:
                        (_processingNoteId != null || _animatingNoteId != null)
                        ? null
                        : () => _handlePickUp(note.id),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue, // 💡 採用主要行動科技藍
                      foregroundColor: AppColors.backgroundDark, // 💡 高對比反白
                      disabledBackgroundColor: AppColors.primaryBlue
                          .withOpacity(0.2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4.0),
                      ),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                    child: isProcessingThisNote
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: AppColors.backgroundDark,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            '窺探',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Row(
            children: [
              const Icon(
                Icons.waves_rounded,
                color: AppColors.primaryBlue,
                size: 26,
              ), // 💡 採用主要科技藍
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '幻象字條',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.titleText, // 💡 採用珍珠白
                      ),
                    ),
                    Text(
                      '成為秘密的唯一繼承者',
                      style: TextStyle(fontSize: 12, color: AppColors.bodyText),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _isComposing = true),
                icon: const Icon(Icons.edit_note, color: AppColors.primaryBlue),
                label: const Text(
                  '留字條',
                  style: TextStyle(
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue.withOpacity(0.12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withOpacity(0.06),
            borderRadius: BorderRadius.circular(4.0),
            border: Border.all(
              color: AppColors.primaryBlue.withOpacity(0.2),
              width: 1,
            ),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1. 留下的字條將化為幻象，只有「下一個」觸碰的人能看見。',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.titleText, // 💡 採用珍珠白提升暗部易讀性
                  height: 1.5,
                ),
              ),
              SizedBox(height: 4),
              Text(
                '2. 一旦字條被讀取，就會在世上永久消散 (窺後即焚)。',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.titleText,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: listContent),
      ],
    );
  }

  Widget _buildComposeView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.bodyText,
                ),
                onPressed: () => setState(() => _isComposing = false),
              ),
              const Text(
                '凝聚幻象',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.titleText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardBackground, // 💡 採用卡片表面材質色
              borderRadius: BorderRadius.circular(4.0),
              border: Border.all(
                color: AppColors.primaryBlue.withOpacity(0.15),
              ),
            ),
            child: TextField(
              controller: _contentController,
              minLines: 8,
              maxLines: null,
              style: const TextStyle(color: AppColors.titleText),
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                hintText:
                    '寫下你想留在這個站點的秘密...\n(只限下一個撿到的人能看見，請至少輸入 ${AppData.MirageNoteLength} 個字元)',
                hintStyle: TextStyle(color: AppColors.bodyText),
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Theme(
            data: ThemeData(unselectedWidgetColor: AppColors.bodyText),
            child: CheckboxListTile(
              title: const Text(
                '在幻象封面上署名',
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.titleText,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: const Padding(
                padding: EdgeInsets.only(top: 2.0),
                child: Text(
                  '若取消，對方將看見來自「神秘人」',
                  style: TextStyle(fontSize: 12, color: AppColors.bodyText),
                ),
              ),
              value: _showOnCover,
              activeColor: AppColors.primaryBlue,
              checkColor: AppColors.backgroundDark,
              onChanged: (val) => setState(() => _showOnCover = val ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4.0),
              boxShadow: _isLeavingNote
                  ? null
                  : const [
                      BoxShadow(
                        color: AppColors.glowShadow,
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
            ),
            child: ElevatedButton(
              onPressed: _isLeavingNote ? null : _handleLeaveNote,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: AppColors.backgroundDark, // 💡 高對比反白文字
                disabledBackgroundColor: AppColors.primaryBlue.withOpacity(0.3),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4.0),
                ),
              ),
              child: _isLeavingNote
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: AppColors.backgroundDark,
                        strokeWidth: 2.5,
                      ),
                    )
                  : const Text(
                      '留在這裡',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadNoteView() {
    final note = _openedNote!;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 24.0),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          colors: note.isMascot
              ? [
                  AppColors.accentPink.withOpacity(0.12),
                  Colors.transparent,
                ] // 💡 改用溫馨粉點綴
              : [AppColors.primaryBlue.withOpacity(0.1), Colors.transparent],
          radius: 0.8,
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          Text(
            note.showOnCover ? '來自: ${note.senderName}' : '來自: 神秘人',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: note.isMascot
                  ? AppColors
                        .accentPink // 💡 採用全域溫馨點綴粉橘色
                  : AppColors.primaryBlue, // 💡 採用主要科技藍
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 24),

          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          note.content,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 18, // 💡 微調行內大小
                            color: AppColors.titleText, // 💡 採用珍珠白
                            height: 1.6,
                          ),
                        ),
                        if (note.totemPixels != null) ...[
                          const SizedBox(height: 40),
                          const Text(
                            '✦ 來自出發地的圖騰 ✦',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: AppColors.primaryBlue,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.5,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildTotemGrid(note.totemPixels!, 100),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 24),

          Container(
            width: double.infinity,
            height: 52,
            decoration: const BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: AppColors.glowShadow,
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton.icon(
              onPressed: () => setState(() => _openedNote = null),
              icon: const Icon(Icons.local_fire_department_rounded),
              label: const Text(
                '讓幻象消散',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentPink, // 💡 焚毀互動改用溫馨感珊瑚粉橘
                foregroundColor: AppColors.backgroundDark, // 💡 高對比反白
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4.0),
                ),
              ),
            ),
          ),

          const SizedBox(height: 16),

          if (!note.isMascot)
            OutlinedButton.icon(
              onPressed: () {
                ReportDialog.show(
                  context: context,
                  reportedUserId: note.senderId,
                  stationId: note.stationId,
                  contentType: 'mirage_note',
                  contentId: note.id,
                  contentSummary: note.content,
                );
              },
              icon: const Icon(
                Icons.report_gmailerrorred_rounded,
                color: AppColors.accentPink, // 💡 警戒色採用全域點綴粉橘
                size: 15,
              ),
              label: const Text(
                '檢舉此字條',
                style: TextStyle(
                  color: AppColors.accentPink,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                side: BorderSide(
                  color: AppColors.accentPink.withOpacity(0.3),
                  width: 1.2,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4.0),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
