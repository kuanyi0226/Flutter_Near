// lib/widgets/mirage_note_widget.dart

import 'dart:async';
import 'package:flutter/material.dart';
import '../services/mirage_note_service.dart';
import '../classes/mirage_note.dart';
import 'report_dialog.dart';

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

  // === 新增：脫鉤 Firebase 即時串流的狀態管理 ===
  StreamSubscription<List<MirageNote>>? _notesSub;
  List<MirageNote> _notes = [];
  List<MirageNote>? _pendingNotes; // 凍結期間收到的新資料先存在這裡
  bool _isLoadingNotes = true;
  bool _isFreezingStream = false; // 是否凍結畫面更新

  // 動畫與 UI 狀態
  String? _processingNoteId;
  String? _animatingNoteId;
  bool _isLeavingNote = false;
  bool _isComposing = false;
  MirageNote? _openedNote;

  @override
  void initState() {
    super.initState();
    _noteService = MirageNoteService(stationId: widget.stationId);

    // 將 StreamBuilder 改為手動監聽，以便我們能在播動畫時攔截並凍結更新
    _notesSub = _noteService.streamAvailableNotes().listen(
      (newNotes) {
        if (_isFreezingStream) {
          // 如果正在播動畫，不要更新畫面，先把新資料保留起來
          _pendingNotes = newNotes;
        } else {
          // 正常情況下直接更新畫面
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
    _notesSub?.cancel(); // 記得取消監聽
    _contentController.dispose();
    super.dispose();
  }

  /// 釋放凍結狀態，並套用暫存的新資料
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

  /// 處理抽取字條的邏輯 (包含保護動畫的凍結機制)
  Future<void> _handlePickUp(String noteId) async {
    // 1. 鎖定按鈕，並「凍結」串流更新，保護 Widget 不被銷毀
    setState(() {
      _processingNoteId = noteId;
      _isFreezingStream = true;
    });

    try {
      final note = await _noteService.pickUpNote(noteId);

      if (note != null) {
        // 2. 成功撿起：取消轉圈圈，觸發抽走動畫
        if (mounted) {
          setState(() {
            _processingNoteId = null;
            _animatingNoteId = noteId;
          });
        }

        // 3. 等待動畫平滑播完
        await Future.delayed(const Duration(milliseconds: 800));

        // 4. 動畫播完：打開字條，並解凍背景更新
        if (mounted) {
          setState(() {
            _openedNote = note;
          });
          _releaseStreamFreeze();
        }
      } else {
        // 被別人搶走了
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

  /// 留下新字條
  Future<void> _handleLeaveNote() async {
    final text = _contentController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isLeavingNote = true);
    try {
      await _noteService.leaveNote(content: text, showOnCover: _showOnCover);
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

  @override
  Widget build(BuildContext context) {
    if (_openedNote != null) return _buildReadNoteView();
    if (_isComposing) return _buildComposeView();
    return _buildDiscoveryView();
  }

  /// 主畫面：發現字條列表
  Widget _buildDiscoveryView() {
    Widget listContent;

    // 根據狀態決定顯示讀取中、空狀態或列表
    if (_isLoadingNotes) {
      listContent = const Center(
        child: CircularProgressIndicator(color: Colors.cyan),
      );
    } else if (_notes.isEmpty) {
      listContent = const Center(
        child: Text(
          '此地目前沒有幻象...\n留下第一道軌跡吧。',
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
            // 觸發動畫時，向右滑動 1.2 倍寬度飛出螢幕
            offset: isAnimatingThisNote ? const Offset(1.2, 0) : Offset.zero,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 800),
              // 觸發動畫時，透明度漸漸變為 0
              opacity: isAnimatingThisNote ? 0.0 : 1.0,
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.cyan.withOpacity(0.2)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.cyan.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  title: Text(
                    '來自 $displayName 的字條',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: const Text(
                    '未讀取的幻象...',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  trailing: ElevatedButton(
                    // 只要有任何一張正在處理或播動畫，就鎖死按鈕防止誤觸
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
        // Header Section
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

        // 玩法說明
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

  /// 撰寫字條畫面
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
                hintText: '寫下你想留在這個站點的秘密...\n(只限下一個撿到的人能看見)',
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

  /// 閱讀字條畫面
  Widget _buildReadNoteView() {
    final note = _openedNote!;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32.0),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          colors: [Colors.cyanAccent.withOpacity(0.1), Colors.transparent],
          radius: 0.8,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            note.showOnCover ? '來自: ${note.senderName}' : '來自: 神秘人',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.cyan.shade800,
              letterSpacing: 2.0,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            note.content,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              color: Colors.black87,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 60),

          // 主要動作：讓幻象消散
          ElevatedButton.icon(
            onPressed: () => setState(() => _openedNote = null),
            icon: const Icon(Icons.local_fire_department, color: Colors.white),
            label: const Text(
              '讓幻象消散',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.black87, // 為了區分，將消散按鈕改為深色，讓檢舉的紅色更突出
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              elevation: 4,
            ),
          ),

          const SizedBox(height: 24),

          // 顯眼的檢舉按鈕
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
              backgroundColor: Colors.redAccent.withOpacity(0.05), // 淡淡的紅色警示背景
              side: BorderSide(
                color: Colors.redAccent.withOpacity(0.5),
                width: 1.5,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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
