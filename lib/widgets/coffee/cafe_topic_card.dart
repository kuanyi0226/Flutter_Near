import 'dart:async';

import 'package:flutter/material.dart';

import '../../materials/cafe_topic_cards.dart';
import '../../models/coffee/cafe_topic_round_state.dart';

class CafeTopicCard extends StatefulWidget {
  final CafeTopicRoundState round;
  final String currentUid;
  final Future<bool> Function(String? answer) onSubmit;
  final Future<CafeTopicReveal?> Function() onLoadReveal;
  final Future<bool> Function() onAdvance;

  const CafeTopicCard({
    super.key,
    required this.round,
    required this.currentUid,
    required this.onSubmit,
    required this.onLoadReveal,
    required this.onAdvance,
  });

  @override
  State<CafeTopicCard> createState() => _CafeTopicCardState();
}

class _CafeTopicCardState extends State<CafeTopicCard> {
  Timer? _transitionTimer;
  bool _advanceRequested = false;

  CafeTopicPrompt get _prompt => CafeTopicCards.forRound(
    sessionSeed: widget.round.sessionSeed,
    sequence: widget.round.sequence,
  );

  @override
  void initState() {
    super.initState();
    _scheduleTransition();
  }

  @override
  void didUpdateWidget(covariant CafeTopicCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.round.roundId != widget.round.roundId) {
      _advanceRequested = false;
      _scheduleTransition();
    }
  }

  @override
  void dispose() {
    _transitionTimer?.cancel();
    super.dispose();
  }

  void _scheduleTransition() {
    _transitionTimer?.cancel();
    final now = DateTime.now();
    final appearsAt = widget.round.appearsAt;
    if (appearsAt != null && now.isBefore(appearsAt)) {
      _transitionTimer = Timer(appearsAt.difference(now), () {
        if (!mounted) return;
        setState(() {});
        _scheduleTransition();
      });
      return;
    }

    final transitionAt = widget.round.nextTransitionAt;
    if (transitionAt == null) return;
    if (now.isBefore(transitionAt)) {
      _transitionTimer = Timer(transitionAt.difference(now), () {
        if (!mounted) return;
        setState(() {});
        _scheduleTransition();
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestAdvance());
  }

  Future<void> _requestAdvance() async {
    if (!mounted || _advanceRequested) return;
    _advanceRequested = true;
    final succeeded = await widget.onAdvance();
    if (!mounted || succeeded) return;
    _advanceRequested = false;
    _transitionTimer = Timer(const Duration(seconds: 30), _requestAdvance);
  }

  Future<void> _openSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF211A16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _CafeTopicSheet(
        round: widget.round,
        prompt: _prompt,
        currentUid: widget.currentUid,
        onSubmit: widget.onSubmit,
        onLoadReveal: widget.onLoadReveal,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.round.isVisibleAt(DateTime.now())) {
      return const SizedBox.shrink(key: ValueKey('topic_card_waiting'));
    }
    final completed = widget.round.userCompleted(widget.currentUid);
    final status = widget.round.revealReady
        ? '答案已揭露'
        : completed
        ? '等待對方'
        : '可以回答或跳過';
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      child: Container(
        key: ValueKey('cafe_topic_${widget.round.roundId}'),
        margin: const EdgeInsets.fromLTRB(10, 5, 10, 1),
        padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
        decoration: BoxDecoration(
          color: const Color(0xFF2B2520),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF806A4A)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x44000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(
              Icons.style_outlined,
              color: Color(0xFFE1BD79),
              size: 23,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _prompt.question,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFF1E4CE),
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    status,
                    style: const TextStyle(
                      color: Color(0x75FFFFFF),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              key: const Key('cafe_topic_open'),
              onPressed: _openSheet,
              child: Text(widget.round.revealReady ? '查看' : '回應'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CafeTopicSheet extends StatefulWidget {
  final CafeTopicRoundState round;
  final CafeTopicPrompt prompt;
  final String currentUid;
  final Future<bool> Function(String? answer) onSubmit;
  final Future<CafeTopicReveal?> Function() onLoadReveal;

  const _CafeTopicSheet({
    required this.round,
    required this.prompt,
    required this.currentUid,
    required this.onSubmit,
    required this.onLoadReveal,
  });

  @override
  State<_CafeTopicSheet> createState() => _CafeTopicSheetState();
}

class _CafeTopicSheetState extends State<_CafeTopicSheet> {
  final TextEditingController _answerController = TextEditingController();
  CafeTopicReveal? _reveal;
  bool _isSubmitting = false;
  bool _isLoadingReveal = false;

  @override
  void initState() {
    super.initState();
    if (widget.round.revealReady) _loadReveal();
  }

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  Future<void> _loadReveal() async {
    if (_isLoadingReveal || _reveal != null) return;
    setState(() => _isLoadingReveal = true);
    final reveal = await widget.onLoadReveal();
    if (!mounted) return;
    setState(() {
      _isLoadingReveal = false;
      _reveal = reveal;
    });
  }

  Future<void> _submit(String? answer) async {
    if (_isSubmitting) return;
    final normalized = answer?.trim();
    if (answer != null && (normalized == null || normalized.isEmpty)) return;
    setState(() => _isSubmitting = true);
    final succeeded = await widget.onSubmit(normalized);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (succeeded) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final completed = widget.round.userCompleted(widget.currentUid);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .78,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              children: [
                Icon(Icons.style_outlined, color: Color(0xFFE1BD79)),
                SizedBox(width: 8),
                Text(
                  '同桌話題卡',
                  style: TextStyle(
                    color: Color(0xFFE6C78F),
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              widget.prompt.question,
              style: const TextStyle(
                color: Color(0xFFF4E9D7),
                fontSize: 17,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              '不用急著回答，也可以安靜跳過。兩人完成前，彼此看不到答案。',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 11,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            if (widget.round.revealReady)
              _RevealSection(reveal: _reveal, loading: _isLoadingReveal)
            else if (completed)
              const _WaitingSection()
            else ...[
              TextField(
                key: const Key('cafe_topic_answer'),
                controller: _answerController,
                enabled: !_isSubmitting,
                maxLength: 80,
                minLines: 2,
                maxLines: 4,
                textInputAction: TextInputAction.done,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: '寫下一句簡短回答…',
                  hintStyle: const TextStyle(color: Colors.white30),
                  filled: true,
                  fillColor: const Color(0xFF302821),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      key: const Key('cafe_topic_skip'),
                      onPressed: _isSubmitting ? null : () => _submit(null),
                      child: const Text('這題先跳過'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      key: const Key('cafe_topic_submit'),
                      onPressed: _isSubmitting
                          ? null
                          : () => _submit(_answerController.text),
                      child: _isSubmitting
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('回答'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WaitingSection extends StatelessWidget {
  const _WaitingSection();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(
        color: Color(0xFF2C302C),
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      child: const Text(
        '你的回應已傳送。等對方慢慢回答或跳過後，答案才會一起揭露。',
        style: TextStyle(color: Color(0xFFB9D2C6), height: 1.45),
      ),
    );
  }
}

class _RevealSection extends StatelessWidget {
  final CafeTopicReveal? reveal;
  final bool loading;

  const _RevealSection({required this.reveal, required this.loading});

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final answers = reveal?.answers ?? const <CafeTopicAnswer>[];
    if (answers.isEmpty) {
      return const Text(
        '答案暫時無法載入，稍後再打開看看。',
        style: TextStyle(color: Colors.white54),
      );
    }
    return Column(
      children: [
        for (final answer in answers)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 9),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: answer.isMine
                  ? const Color(0xFF29413D)
                  : const Color(0xFF352C25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: answer.isMine
                    ? const Color(0xFF557F78)
                    : const Color(0xFF66513F),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  answer.isMine ? '${answer.userName}・我' : answer.userName,
                  style: const TextStyle(
                    color: Color(0xFFE2BE74),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  answer.skipped ? '這題先安靜跳過' : answer.answer ?? '未留下回答',
                  style: const TextStyle(color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
