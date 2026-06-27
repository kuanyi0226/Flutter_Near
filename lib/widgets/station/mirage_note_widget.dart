// lib/widgets/mirage_note_widget.dart

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:near/services/achievement_service.dart';
import '../../materials/app_data.dart';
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
            const SnackBar(
              content: Text('這張蜃景字條剛剛被別人搶先一步撿走了...'),
              backgroundColor: Colors.grey,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error picking up note: $e');
      _releaseStreamFreeze();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('感知干擾，請稍後再試')));
      }
    }
  }

  Future<void> _handleLeaveNote() async {
    final text = _contentController.text.trim();

    // 🛡️ 新增：驗證字數是否達到 20 字元
    if (text.length < AppData.MirageNoteLength) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '字數不足，幻象無法凝聚...\n(目前 ${text.length} 字，還需 ${AppData.MirageNoteLength - text.length} 字)',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.orangeAccent.shade700,
            behavior: SnackBarBehavior.floating, // 讓橫幅浮動，視覺更現代
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('你的秘密已化為幻象留在這裡了'),
            backgroundColor: Colors.cyan,
          ),
        );
        setState(() {
          _isComposing = false;
          _contentController.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('留下字條失敗')));
      }
    } finally {
      if (mounted) setState(() => _isLeavingNote = false);
    }
  }

  // 🛡️ 效能大幅優化版：不再使用 GridView，改用極速的 CustomPaint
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
        color: Colors.white,
        border: Border.all(color: Colors.grey.withOpacity(0.3)),
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        // 🚀 使用 CustomPaint 把渲染工作直接交給底層的 Skia/Impeller 引擎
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
        child: CircularProgressIndicator(color: Colors.cyan),
      );
    } else if (_notes.isEmpty) {
      listContent = const Center(
        child: Text(
          '此地目前沒有其他人的幻象字條...\n留下一則字條吧。',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey, height: 1.5),
        ),
      );
    } else {
      listContent = ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: _notes.length,
        itemBuilder: (context, index) {
          final note = _notes[index];
          final displayName = note.showOnCover ? note.senderName : '神秘人';
          final isProcessingThisNote = _processingNoteId == note.id;
          final isAnimatingThisNote = _animatingNoteId == note.id;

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
                          colors: [Colors.purple.shade50, Colors.cyan.shade50],
                        )
                      : null,
                  color: note.isMascot ? null : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: note.isMascot
                        ? Colors.purpleAccent.withOpacity(0.5)
                        : Colors.cyan.withOpacity(0.2),
                    width: note.isMascot ? 1.5 : 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: note.isMascot
                          ? Colors.purpleAccent.withOpacity(0.2)
                          : Colors.cyan.withOpacity(0.05),
                      blurRadius: note.isMascot ? 15 : 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  title: Row(
                    children: [
                      if (note.isMascot)
                        const Icon(
                          Icons.stars_rounded,
                          color: Colors.purpleAccent,
                          size: 16,
                        ),
                      if (note.isMascot) const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '來自 $displayName 的字條',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  subtitle: const Text(
                    '未讀取的幻象...',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  trailing: ElevatedButton(
                    onPressed:
                        (_processingNoteId != null || _animatingNoteId != null)
                        ? null
                        : () => _handlePickUp(note.id),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black87,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      elevation: 4,
                    ),
                    child: isProcessingThisNote
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            '窺探',
                            style: TextStyle(
                              fontSize: 12,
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
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Row(
            children: [
              const Icon(Icons.waves_rounded, color: Colors.cyan, size: 28),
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
                        color: Colors.black87,
                      ),
                    ),
                    Text(
                      '成為秘密的唯一繼承者',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _isComposing = true),
                icon: const Icon(Icons.edit_note, color: Colors.cyan),
                label: const Text(
                  '留字條',
                  style: TextStyle(
                    color: Colors.cyan,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: TextButton.styleFrom(
                  backgroundColor: Colors.cyan.withOpacity(0.1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.cyan.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.cyan.withOpacity(0.3), width: 1),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1. 留下的字條將化為幻象，只有「下一個」觸碰的人能看見。',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.black87,
                  height: 1.4,
                ),
              ),
              Text(
                '2. 一旦字條被讀取，就會在世上永久消散 (窺後即焚)。',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.black87,
                  height: 1.4,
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
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.grey),
                onPressed: () => setState(() => _isComposing = false),
              ),
              const Text(
                '凝聚幻象',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.cyan.withOpacity(0.3)),
            ),
            child: TextField(
              controller: _contentController,
              minLines: 8,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                // 🛡️ 新增：更新提示文字提醒玩家需大於 ?? 字
                hintText:
                    '寫下你想留在這個站點的秘密...\n(只限下一個撿到的人能看見，請至少輸入 ${AppData.MirageNoteLength} 個字元)',
                hintStyle: TextStyle(color: Colors.grey),
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          CheckboxListTile(
            title: const Text('在幻象封面上署名', style: TextStyle(fontSize: 14)),
            subtitle: const Text(
              '若取消，對方將看見來自「神秘人」',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            value: _showOnCover,
            activeColor: Colors.cyan.shade700,
            onChanged: (val) => setState(() => _showOnCover = val ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isLeavingNote ? null : _handleLeaveNote,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.black87,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _isLeavingNote
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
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

  // 🌟 這裡經過重構，加入 ScrollView 來解決過長字條導致溢出的問題
  Widget _buildReadNoteView() {
    final note = _openedNote!;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 24.0),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          colors: note.isMascot
              ? [Colors.purpleAccent.withOpacity(0.15), Colors.transparent]
              : [Colors.cyanAccent.withOpacity(0.1), Colors.transparent],
          radius: 0.8,
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          Text(
            note.showOnCover ? '來自: ${note.senderName}' : '來自: 神秘人',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: note.isMascot
                  ? Colors.purple.shade800
                  : Colors.cyan.shade800,
              letterSpacing: 2.0,
            ),
          ),
          const SizedBox(height: 16),

          // 🌟 核心修改區塊：讓文字內容可滑動，且短文時保持置中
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
                            fontSize: 20,
                            color: Colors.black87,
                            height: 1.6,
                          ),
                        ),
                        // 🛡️ 圖騰展示區
                        if (note.totemPixels != null) ...[
                          const SizedBox(height: 32),
                          const Text(
                            '✦ 來自出發地的圖騰 ✦',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.purple,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2.0,
                            ),
                          ),
                          const SizedBox(height: 12),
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

          // 下方按鈕區：固定在最下面，不會因為字數變多而被擠掉
          ElevatedButton.icon(
            onPressed: () => setState(() => _openedNote = null),
            icon: const Icon(Icons.local_fire_department, color: Colors.white),
            label: const Text(
              '讓幻象消散',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.black87,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              elevation: 4,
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
                color: Colors.redAccent,
                size: 15,
              ),
              label: const Text(
                '檢舉此字條',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                ),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.redAccent.withOpacity(0.05),
                side: BorderSide(
                  color: Colors.redAccent.withOpacity(0.5),
                  width: 1.5,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
