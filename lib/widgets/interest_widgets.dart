import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';

import '../materials/app_colors.dart';
import '../services/interest_service.dart';

class InterestSurveySheetResult {
  final List<InterestAnswer> answers;
  final bool answerMore;

  const InterestSurveySheetResult({
    required this.answers,
    required this.answerMore,
  });
}

class InterestSurveySheet extends StatefulWidget {
  final String uid;
  final List<InterestQuestion> questions;
  final Set<String> initialCategories;
  final Future<void> Function(Set<String>, List<InterestAnswer>) onComplete;
  final bool deferQuestionSave;

  const InterestSurveySheet({
    super.key,
    required this.uid,
    required this.questions,
    required this.initialCategories,
    required this.onComplete,
    this.deferQuestionSave = false,
  });

  @override
  State<InterestSurveySheet> createState() => _InterestSurveySheetState();
}

class _InterestSurveySheetState extends State<InterestSurveySheet> {
  late final Set<String> _categories = {...widget.initialCategories};
  final Map<String, String> _answers = <String, String>{};
  bool _saving = false;

  Future<void> _finish({bool answerMore = false}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final answers = <InterestAnswer>[];
    for (final question in widget.questions) {
      final optionId = _answers[question.id];
      if (optionId == null) continue;
      answers.add(
        InterestAnswer(
          questionId: question.id,
          categoryId: question.categoryId,
          optionId: optionId,
          revision: question.revision,
        ),
      );
    }
    if (widget.deferQuestionSave) {
      if (mounted) {
        Navigator.of(context).pop(
          InterestSurveySheetResult(answers: answers, answerMore: answerMore),
        );
      }
      return;
    }

    try {
      await widget.onComplete(_categories, answers);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final showingQuestions = widget.questions.isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.bodyText.withOpacity(.4),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                showingQuestions ? '回答以下問題' : '選取你有興趣的方向',
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '回答只會用來找比較好聊的話題，若不想要回答問題或匹配可以到「用戶中心 - 其他設定」關閉功能',
                style: TextStyle(color: AppColors.bodyText, fontSize: 12),
              ),
              const SizedBox(height: 16),
              if (!showingQuestions)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: InterestBank.categories.map((category) {
                    final selected = _categories.contains(category.id);
                    return FilterChip(
                      selected: selected,
                      label: Text(category.title),
                      selectedColor: AppColors.primaryBlue.withOpacity(.28),
                      checkmarkColor: AppColors.primaryBlue,
                      labelStyle: TextStyle(
                        color: selected
                            ? AppColors.titleText
                            : AppColors.bodyText,
                      ),
                      onSelected: (value) {
                        setState(() {
                          if (value) {
                            _categories.add(category.id);
                          } else {
                            _categories.remove(category.id);
                          }
                        });
                      },
                    );
                  }).toList(),
                )
              else
                ...widget.questions.map(
                  (question) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.backgroundDark,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              question.prompt,
                              style: const TextStyle(
                                color: AppColors.titleText,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...question.options.map(
                              (option) => Material(
                                type: MaterialType.transparency,
                                child: RadioListTile<String>(
                                  value: option.id,
                                  groupValue: _answers[question.id],
                                  onChanged: (value) {
                                    if (value == null) return;
                                    setState(
                                      () => _answers[question.id] = value,
                                    );
                                  },
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  activeColor: AppColors.primaryBlue,
                                  title: Text(
                                    option.label,
                                    style: const TextStyle(
                                      color: AppColors.bodyText,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              if (showingQuestions && widget.deferQuestionSave)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving
                            ? null
                            : () => _finish(answerMore: true),
                        child: const Text('回答其他問題'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: _saving ? null : _finish,
                        child: const Text('完成'),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _finish,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(showingQuestions ? '完成今日回答' : '保存興趣'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class StationTopicBanner extends StatefulWidget {
  final String stationId;
  final StationTopic topic;
  final InterestService? service;
  final void Function(String option, Map<String, int> voteCounts)? onVoted;

  const StationTopicBanner({
    super.key,
    required this.stationId,
    required this.topic,
    this.service,
    this.onVoted,
  });

  @override
  State<StationTopicBanner> createState() => _StationTopicBannerState();
}

class _StationTopicBannerState extends State<StationTopicBanner> {
  String? _selected;
  bool _saving = false;
  bool _hasVoted = false;
  bool _collapsed = false;
  Timer? _collapseTimer;
  late Map<String, int> _voteCounts;

  @override
  void initState() {
    super.initState();
    _voteCounts = Map<String, int>.from(widget.topic.voteCounts);
    _hasVoted = widget.topic.hasVoted;
    _selected = widget.topic.selectedOption;
    _collapsed = widget.topic.hasVoted || widget.topic.selectedOption != null;
  }

  @override
  void didUpdateWidget(covariant StationTopicBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic.topicId != widget.topic.topicId) {
      _collapseTimer?.cancel();
      _selected = widget.topic.selectedOption;
      _hasVoted = widget.topic.hasVoted;
      _collapsed = widget.topic.hasVoted || widget.topic.selectedOption != null;
      _voteCounts = Map<String, int>.from(widget.topic.voteCounts);
    } else if (!oldWidget.topic.hasVoted && widget.topic.hasVoted) {
      _collapsed = true;
    }
  }

  Future<void> _vote(String option) async {
    if (_saving || _selected != null || _hasVoted) return;
    setState(() {
      _saving = true;
      _selected = option;
    });
    try {
      final counts = await widget.service?.publishOrVoteTopic(
        stationId: widget.stationId,
        topic: widget.topic,
        option: option,
      );
      if (mounted && counts != null) {
        setState(() {
          _voteCounts = counts;
          _hasVoted = true;
        });
        widget.onVoted?.call(option, counts);
        _collapseTimer?.cancel();
        _collapseTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _collapsed = true);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _selected = null);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _collapseTimer?.cancel();
    super.dispose();
  }

  Widget _buildCollapsedTopic() {
    return Row(
      children: [
        const Icon(Icons.forum_rounded, color: AppColors.primaryBlue, size: 18),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            widget.topic.prompt,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.titleText,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        IconButton(
          tooltip: '展開站點話題',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          onPressed: () => setState(() => _collapsed = false),
          icon: const Icon(
            Icons.expand_more_rounded,
            color: AppColors.primaryBlue,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalVotes = _voteCounts.values.fold<int>(
      0,
      (total, count) => total + count,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(.55)),
      ),
      child: _collapsed
          ? _buildCollapsedTopic()
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.forum_rounded,
                      color: AppColors.primaryBlue,
                      size: 18,
                    ),
                    const SizedBox(width: 7),
                    const Text(
                      '今日站點話題',
                      style: TextStyle(
                        color: AppColors.titleText,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '收合站點話題',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: () => setState(() => _collapsed = true),
                      icon: const Icon(
                        Icons.expand_less_rounded,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    if (_saving)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  widget.topic.prompt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: widget.topic.options.map((option) {
                    final selected = _selected == option;
                    return OutlinedButton(
                      onPressed: _saving || _selected != null || _hasVoted
                          ? null
                          : () => _vote(option),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: selected
                            ? AppColors.primaryBlue
                            : AppColors.titleText,
                        disabledForegroundColor: selected
                            ? AppColors.primaryBlue
                            : AppColors.bodyText,
                        side: BorderSide(
                          color: selected
                              ? AppColors.primaryBlue
                              : AppColors.primaryBlue.withOpacity(.45),
                          width: selected ? 2 : 1,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      child: Text(option, style: const TextStyle(fontSize: 11)),
                    );
                  }).toList(),
                ),
                if (totalVotes > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    _voteCounts.entries
                        .map((entry) => '${entry.key} ${entry.value}票')
                        .join('・'),
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 11,
                    ),
                  ),
                ],
                if (totalVotes == 0) ...[
                  const SizedBox(height: 6),
                  const Text(
                    '目前還沒有投票',
                    style: TextStyle(color: AppColors.bodyText, fontSize: 11),
                  ),
                ],
              ],
            ),
    );
  }
}

class ResonanceCard extends StatefulWidget {
  final Map<String, dynamic> data;

  const ResonanceCard({super.key, required this.data});

  @override
  State<ResonanceCard> createState() => _ResonanceCardState();
}

class _ResonanceCardState extends State<ResonanceCard> {
  final GlobalKey _cardKey = GlobalKey();
  bool _saving = false;

  Future<void> _saveImage() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      await Gal.putImageBytes(bytes.buffer.asUint8List());
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('共鳴卡片已保存到相簿')));
      }
    } on GalException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('無法保存卡片：${error.type}')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shared =
        (widget.data['sharedCategoryIds'] is List
                ? (widget.data['sharedCategoryIds'] as List).whereType<String>()
                : const <String>[])
            .take(3)
            .map(
              (id) => InterestBank.categories
                  .firstWhere(
                    (category) => category.id == id,
                    orElse: () => InterestCategory(id, id),
                  )
                  .title,
            )
            .join('・');
    final reasons =
        (widget.data['reasonIds'] is List
                ? (widget.data['reasonIds'] as List).whereType<String>()
                : const <String>[])
            .take(3)
            .map(_reasonLabel)
            .toList(growable: false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          key: _cardKey,
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.all(20),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1A2527),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: const Color(0xFF78BDB8).withOpacity(.75),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'NEAR / 共鳴紀錄',
                  style: TextStyle(
                    color: AppColors.primaryBlue,
                    fontSize: 11,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: AppColors.backgroundDark,
                      backgroundImage: widget.data['avatarUrl'] is String
                          ? NetworkImage(widget.data['avatarUrl'] as String)
                          : null,
                      child: widget.data['avatarUrl'] is String
                          ? null
                          : const Icon(
                              Icons.person_rounded,
                              color: AppColors.bodyText,
                            ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.data['displayName']?.toString() ?? '過客',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.titleText,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '呼號 ${widget.data['callSign']?.toString() ?? '----'}',
                            style: const TextStyle(color: AppColors.bodyText),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  '你們可能會聊得來的方向',
                  style: TextStyle(color: AppColors.bodyText, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(
                  shared.isEmpty ? '有一點相似，也保留一點未知' : shared,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (reasons.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ...reasons.map(
                    (reason) => Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        '・$reason',
                        style: const TextStyle(
                          color: AppColors.bodyText,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: _saving ? null : _saveImage,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(_saving ? '保存中…' : '下載共鳴卡片'),
        ),
      ],
    );
  }

  String _reasonLabel(String reasonId) {
    switch (reasonId) {
      case 'shared_category':
        return '你們有共同興趣，可以從熟悉的話題開始。';
      case 'same_answer':
        return '你們在一個二選一問題上選了相同答案。';
      case 'opposite_answer':
        return '你們有不同答案，剛好可以交換各自的理由。';
      default:
        return '系統找到了一個適合開口的話題。';
    }
  }
}
