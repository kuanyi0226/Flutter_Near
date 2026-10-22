import 'package:flutter/material.dart';

import '../../classes/rv/rv_message.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/auth_service.dart';
import '../../services/rv/rv_service.dart';
import '../report_dialog.dart';
import 'rv_room_scene.dart';

class RVMessageBoardSheet extends StatefulWidget {
  final String ownerUid;
  final bool owner;
  final RVService service;

  const RVMessageBoardSheet({
    super.key,
    required this.ownerUid,
    required this.owner,
    required this.service,
  });

  @override
  State<RVMessageBoardSheet> createState() => _RVMessageBoardSheetState();
}

class _RVMessageBoardSheetState extends State<RVMessageBoardSheet> {
  final _controller = TextEditingController();
  late Future<List<RVMessage>> _future;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _future = widget.service.loadMessageBoard(widget.ownerUid);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    _future = widget.service.loadMessageBoard(widget.ownerUid);
  });

  Future<void> _post() async {
    final text = _controller.text.trim();
    if (_submitting || text.isEmpty || text.length > 120) return;
    setState(() => _submitting = true);
    try {
      await widget.service.postMessage(ownerUid: widget.ownerUid, text: text);
      _controller.clear();
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('留言已寫上黑板。')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _block(RVMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: const Text('封鎖這位訪客？'),
        content: Text('封鎖 ${message.actorName} 後，將不再看到對方的互動。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('封鎖'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await AuthService.blockUser(message.actorUid);
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.cardBackground,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    clipBehavior: Clip.antiAlias,
    child: SafeArea(
      top: false,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.bodyText.withValues(alpha: .42),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              children: [
                Icon(Icons.draw_outlined, color: RVPalette.cream),
                SizedBox(width: 10),
                Text(
                  '留言板',
                  style: TextStyle(
                    color: AppColors.titleText,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              decoration: BoxDecoration(
                color: const Color(0xff263a34),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xff896b45), width: 7),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 10,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: FutureBuilder<List<RVMessage>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(
                      child: CircularProgressIndicator(color: RVPalette.cream),
                    );
                  }
                  if (snapshot.hasError) {
                    return _BoardState(text: '暫時無法讀取留言。', action: _reload);
                  }
                  final messages = (snapshot.data ?? const <RVMessage>[])
                      .where(
                        (message) =>
                            !AppData.blockedUserIds.contains(message.actorUid),
                      )
                      .toList(growable: false);
                  if (messages.isEmpty) {
                    return const _BoardState(text: '黑板上還沒有留言。');
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: messages.length,
                    separatorBuilder: (_, _) =>
                        Divider(color: RVPalette.cream.withValues(alpha: .12)),
                    itemBuilder: (context, index) => _MessageRow(
                      message: messages[index],
                      onReport: () => ReportDialog.show(
                        context: context,
                        reportedUserId: messages[index].actorUid,
                        stationId: 'rv',
                        contentType: 'rv_message',
                        contentId: '${widget.ownerUid}_${messages[index].id}',
                        contentSummary: messages[index].text,
                      ),
                      onBlock: () => _block(messages[index]),
                    ),
                  );
                },
              ),
            ),
          ),
          if (!widget.owner)
            Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                0,
                14,
                MediaQuery.viewInsetsOf(context).bottom > 0 ? 10 : 14,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !_submitting,
                      minLines: 1,
                      maxLines: 3,
                      maxLength: 120,
                      style: const TextStyle(color: AppColors.titleText),
                      decoration: InputDecoration(
                        hintText: '留下一句話（每天一次）',
                        hintStyle: const TextStyle(color: AppColors.bodyText),
                        filled: true,
                        fillColor: AppColors.backgroundDark,
                        counterStyle: const TextStyle(
                          color: AppColors.bodyText,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: '留言',
                    onPressed: _submitting ? null : _post,
                    style: IconButton.styleFrom(
                      backgroundColor: RVPalette.cream,
                      foregroundColor: AppColors.backgroundDark,
                    ),
                    icon: _submitting
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.edit_rounded),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _MessageRow extends StatelessWidget {
  final RVMessage message;
  final VoidCallback onReport;
  final VoidCallback onBlock;

  const _MessageRow({
    required this.message,
    required this.onReport,
    required this.onBlock,
  });

  @override
  Widget build(BuildContext context) {
    final local = message.at.toLocal();
    final time =
        '${local.month}/${local.day} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    final isSelf = message.actorUid == AppData.stationUser?.uid;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${message.actorName}  ·  $time',
                style: TextStyle(
                  color: RVPalette.cream.withValues(alpha: .72),
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                message.text,
                style: const TextStyle(
                  color: RVPalette.cream,
                  fontSize: 15,
                  height: 1.45,
                  letterSpacing: .4,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        if (!isSelf)
          PopupMenuButton<String>(
            color: AppColors.cardBackground,
            iconColor: RVPalette.cream.withValues(alpha: .7),
            onSelected: (value) => value == 'report' ? onReport() : onBlock(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report', child: Text('檢舉留言')),
              PopupMenuItem(value: 'block', child: Text('封鎖訪客')),
            ],
          ),
      ],
    );
  }
}

class _BoardState extends StatelessWidget {
  final String text;
  final VoidCallback? action;
  const _BoardState({required this.text, this.action});

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, style: const TextStyle(color: RVPalette.cream)),
        if (action != null)
          TextButton(onPressed: action, child: const Text('重新載入')),
      ],
    ),
  );
}
