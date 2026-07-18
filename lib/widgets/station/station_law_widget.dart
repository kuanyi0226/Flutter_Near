// lib/widgets/station_law_widget.dart
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

import '../../materials/app_data.dart';
import '../../services/station/station_law_service.dart';

class StationLawWidget extends StatefulWidget {
  final String stationId;

  const StationLawWidget({super.key, required this.stationId});

  @override
  State<StationLawWidget> createState() => _StationLawWidgetState();
}

class _StationLawWidgetState extends State<StationLawWidget> {
  late final StationLawService _lawService;

  bool _isCitizen = false;
  bool _checkingCitizen = true;
  String _stationNameZh = '';

  int _currentLawTab = 0;

  final Color _marbleColor = const Color(0xFFE8DECA);
  final Color _goldColor = const Color(0xFFD4AF37);
  final Color _darkBg = const Color(0xFF151515);

  @override
  void initState() {
    super.initState();
    _lawService = StationLawService(stationId: widget.stationId);
    _loadInitialData();
  }

  /// 初始化只讀取一次公民資格與一次站點名稱。
  /// 法律資料仍由單一 registry document stream 提供。
  Future<void> _loadInitialData() async {
    final uid = AppData.stationUser?.uid;

    final results = await Future.wait<dynamic>([
      uid == null
          ? Future<bool>.value(false)
          : _lawService.checkCitizenship(uid),
      _lawService.getStationNameZh(),
    ]);

    if (!mounted) return;

    setState(() {
      _isCitizen = results[0] as bool;
      _stationNameZh = results[1] as String;
      _checkingCitizen = false;
    });
  }

  void _showProposalDialog({
    bool isRepeal = false,
    Map<String, dynamic>? targetLaw,
  }) {
    if (!_isCitizen) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('唯有向本站光精靈獻上 10 次能量的公民，方能提筆刻下法案。')),
      );
      return;
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProposalDialog(
        service: _lawService,
        stationNameZh: _stationNameZh.isEmpty
            ? widget.stationId
            : _stationNameZh,
        marbleColor: _marbleColor,
        goldColor: _goldColor,
        darkBg: _darkBg,
        isRepeal: isRepeal,
        targetLaw: targetLaw,
      ),
    );
  }

  void _showCodexWall(List<Map<String, dynamic>> historicalLaws) {
    historicalLaws.sort((a, b) {
      final tA = a['proposeTime'] as Timestamp?;
      final tB = b['proposeTime'] as Timestamp?;
      return (tB?.millisecondsSinceEpoch ?? 0).compareTo(
        tA?.millisecondsSinceEpoch ?? 0,
      );
    });

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: _darkBg,
          shape: Border.all(color: _goldColor, width: 3),
          child: Container(
            padding: const EdgeInsets.all(16),
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(
              children: [
                Text(
                  '法典之牆',
                  style: TextStyle(
                    color: _goldColor,
                    fontSize: 24,
                    fontFamily: 'serif',
                  ),
                ),
                const Divider(color: Colors.white24),
                const Text(
                  '歷史的餘燼，刻印著舊日榮光與被推翻的教訓',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView.builder(
                    itemCount: historicalLaws.length,
                    itemBuilder: (context, index) {
                      final law = historicalLaws[index];
                      final status = law['status'] as String? ?? '';
                      final isPassed =
                          status == 'active' ||
                          status == 'repealed_success' ||
                          status == 'stamp_applied';

                      final timestamp = law['proposeTime'] as Timestamp?;
                      final date = timestamp?.toDate();
                      final timeText = date == null
                          ? ''
                          : '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          border: Border(
                            left: BorderSide(
                              color: isPassed ? _goldColor : Colors.redAccent,
                              width: 4,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              law['title'] as String? ?? '未命名提案',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '提案者：${law['proposerName'] ?? '未知'}  |  $timeText',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              law['content'] as String? ?? '',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            if (_isStampProposal(law)) ...[
                              const SizedBox(height: 12),
                              _StampPreview(
                                stampData: _stampData(law),
                                size: 160,
                              ),
                            ],
                            const SizedBox(height: 8),
                            Text(
                              '狀態：${status.toUpperCase()}',
                              style: TextStyle(
                                color: isPassed ? _goldColor : Colors.redAccent,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTab(String title, int index) {
    final isActive = _currentLawTab == index;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _currentLawTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isActive ? _goldColor : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            title,
            style: TextStyle(
              color: isActive ? _goldColor : Colors.white54,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              fontSize: 15,
              fontFamily: 'serif',
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingCitizen) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.amber),
      );
    }

    return Container(
      color: _darkBg,
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _lawService.streamLaws(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.amber),
            );
          }

          final data = snapshot.data?.data() ?? const <String, dynamic>{};
          final lawsMap =
              data['laws'] as Map<String, dynamic>? ??
              const <String, dynamic>{};

          final activeLaws = <Map<String, dynamic>>[];
          final votingLaws = <Map<String, dynamic>>[];
          final noticeLaws = <Map<String, dynamic>>[];
          final historicalLaws = <Map<String, dynamic>>[];

          final now = DateTime.now();

          lawsMap.forEach((key, value) {
            final law = Map<String, dynamic>.from(value as Map);
            law['id'] ??= key;

            final status = law['status'] as String? ?? '';
            final noticeEnd = (law['noticeEndTime'] as Timestamp?)?.toDate();
            final votingEnd = (law['votingEndTime'] as Timestamp?)?.toDate();

            if (status == 'pending' && noticeEnd != null && votingEnd != null) {
              if (now.isAfter(votingEnd)) {
                // 沿用原本自動結算行為；Cloud Function 僅負責印章通過後的搬檔。
                _lawService.settleLawIfExpired(key, law);
                historicalLaws.add(law);
              } else if (now.isAfter(noticeEnd)) {
                votingLaws.add(law);
              } else {
                noticeLaws.add(law);
              }
            } else if (status == 'active') {
              // 紀念章條例永遠不會進入 active，因此不會顯示在執行中。
              activeLaws.add(law);
              historicalLaws.add(law);
            } else {
              historicalLaws.add(law);
            }
          });

          final Widget tabContent;
          if (_currentLawTab == 0) {
            tabContent = activeLaws.isEmpty
                ? const Center(
                    child: Text(
                      '目前無生效之律法',
                      style: TextStyle(color: Colors.white54),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: activeLaws.map(_buildActiveLawCard).toList(),
                  );
          } else if (_currentLawTab == 1) {
            tabContent = votingLaws.isEmpty
                ? const Center(
                    child: Text(
                      '目前無待投票之提案',
                      style: TextStyle(color: Colors.white54),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: votingLaws
                        .map((law) => _buildPendingLawCard(law, true))
                        .toList(),
                  );
          } else {
            tabContent = noticeLaws.isEmpty
                ? const Center(
                    child: Text(
                      '目前無公告中之提案',
                      style: TextStyle(color: Colors.white54),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: noticeLaws
                        .map((law) => _buildPendingLawCard(law, false))
                        .toList(),
                  );
          }

          return Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                color: Colors.black,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '共識殿堂',
                            style: TextStyle(
                              color: _marbleColor,
                              fontSize: 24,
                              fontFamily: 'serif',
                            ),
                          ),
                          Text(
                            _isCitizen ? '您擁有神聖的公民權' : '餵食光精靈 10 次以獲取公民權',
                            style: TextStyle(color: _goldColor, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _showCodexWall(historicalLaws),
                      icon: const Icon(
                        Icons.account_balance,
                        color: Colors.black,
                        size: 16,
                      ),
                      label: const Text(
                        '法典之牆',
                        style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _goldColor,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                color: Colors.black,
                child: Row(
                  children: [
                    _buildTab('執行中', 0),
                    _buildTab('待投票', 1),
                    _buildTab('公告中', 2),
                  ],
                ),
              ),
              Expanded(child: tabContent),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black,
                  border: Border(
                    top: BorderSide(color: _goldColor.withOpacity(0.3)),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: _showProposalDialog,
                      icon: Icon(Icons.add, color: _marbleColor),
                      label: Text(
                        '起草新提案（需消耗 1 個共鳴議案）',
                        style: TextStyle(
                          color: _marbleColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: _marbleColor, width: 1.5),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActiveLawCard(Map<String, dynamic> law) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _marbleColor,
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(color: _goldColor.withOpacity(0.2), blurRadius: 10),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  law['title'] as String? ?? '未命名法律',
                  style: TextStyle(
                    color: _darkBg,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'serif',
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.gavel, color: Colors.red),
                tooltip: '發起廢除',
                onPressed: () =>
                    _showProposalDialog(isRepeal: true, targetLaw: law),
              ),
            ],
          ),
          Text(
            law['content'] as String? ?? '',
            style: TextStyle(color: _darkBg.withOpacity(0.8)),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingLawCard(Map<String, dynamic> law, bool isVotingPhase) {
    final noticeEnd = (law['noticeEndTime'] as Timestamp?)?.toDate();
    final statusText = isVotingPhase ? '投票進行中' : '七日公告期';

    final uid = AppData.stationUser?.uid ?? '';
    final votedUsers = List<String>.from(
      law['votedUsers'] as List? ?? const <String>[],
    );
    final hasVoted = votedUsers.contains(uid);

    final support = (law['supportVotes'] as num?)?.toInt() ?? 0;
    final oppose = (law['opposeVotes'] as num?)?.toInt() ?? 0;
    final totalVotes = support + oppose;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: isVotingPhase ? _goldColor : Colors.white38),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  law['title'] as String? ?? '未命名提案',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                color: isVotingPhase ? _goldColor : Colors.white24,
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: _darkBg,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '提案者：${law['proposerName'] ?? '未知'}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Text(
            law['content'] as String? ?? '',
            style: const TextStyle(color: Colors.white70),
          ),
          if (_isStampProposal(law)) ...[
            const SizedBox(height: 16),
            _StampPreview(stampData: _stampData(law), size: 210),
          ],
          const SizedBox(height: 16),
          if (isVotingPhase) ...[
            Text(
              '支持：$support　反對：$oppose　總投票：$totalVotes / 至少 ${StationLawService.minimumVotesToPass} 人',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Spacer(),
                if (!hasVoted && _isCitizen) ...[
                  ElevatedButton(
                    onPressed: () => _lawService.voteLaw(
                      lawId: law['id'] as String,
                      userId: uid,
                      support: true,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _goldColor,
                    ),
                    child: const Text(
                      '支持',
                      style: TextStyle(color: Colors.black),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => _lawService.voteLaw(
                      lawId: law['id'] as String,
                      userId: uid,
                      support: false,
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.redAccent),
                    ),
                    child: const Text(
                      '反對',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ),
                ] else if (hasVoted)
                  const Text(
                    '您已投票',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ] else
            Text(
              noticeEnd == null
                  ? '開放投票時間尚未設定'
                  : '開放投票時間：${noticeEnd.month.toString().padLeft(2, '0')}/${noticeEnd.day.toString().padLeft(2, '0')} ${noticeEnd.hour.toString().padLeft(2, '0')}:${noticeEnd.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
        ],
      ),
    );
  }

  bool _isStampProposal(Map<String, dynamic> law) {
    return law['proposalType'] ==
        StationProposalType.stampAmendment.firestoreValue;
  }

  Map<String, dynamic> _stampData(Map<String, dynamic> law) {
    final value = law['stamp'];
    return value is Map
        ? Map<String, dynamic>.from(value)
        : const <String, dynamic>{};
  }
}

class _ProposalDialog extends StatefulWidget {
  final StationLawService service;
  final String stationNameZh;
  final Color marbleColor;
  final Color goldColor;
  final Color darkBg;
  final bool isRepeal;
  final Map<String, dynamic>? targetLaw;

  const _ProposalDialog({
    required this.service,
    required this.stationNameZh,
    required this.marbleColor,
    required this.goldColor,
    required this.darkBg,
    required this.isRepeal,
    required this.targetLaw,
  });

  @override
  State<_ProposalDialog> createState() => _ProposalDialogState();
}

class _ProposalDialogState extends State<_ProposalDialog> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  StationProposalType _selectedType = StationProposalType.generalLaw;
  Uint8List? _originalImageBytes;
  Uint8List? _processedPreviewBytes;

  Color _themeColor = const Color(0xFFB3261E);
  bool _applyBinaryProcessing = true;
  double _threshold = 150;
  bool _isSubmitting = false;
  bool _isProcessingImage = false;

  static const List<Color> _stampColors = <Color>[
    Color(0xFFB3261E),
    Color(0xFF7F1D1D),
    Color(0xFF1D4ED8),
    Color(0xFF14532D),
    Color(0xFF6B21A8),
    Color(0xFF111827),
  ];

  @override
  void initState() {
    super.initState();

    if (widget.isRepeal) {
      _selectedType = StationProposalType.repealLaw;
      _titleController.text = '【廢除】${widget.targetLaw?['title'] ?? ''}';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickStampImage() async {
    final file = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 95,
      maxWidth: 2048,
      maxHeight: 2048,
    );

    if (file == null) return;

    final bytes = await file.readAsBytes();
    _originalImageBytes = bytes;
    await _refreshProcessedPreview();
  }

  Future<void> _refreshProcessedPreview() async {
    final source = _originalImageBytes;
    if (source == null) return;

    setState(() => _isProcessingImage = true);

    try {
      final processed = widget.service.processStampImage(
        sourceBytes: source,
        themeColorValue: _themeColor.value,
        applyBinaryProcessing: _applyBinaryProcessing,
        threshold: _threshold.round(),
      );

      if (!mounted) return;
      setState(() => _processedPreviewBytes = processed);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) {
        setState(() => _isProcessingImage = false);
      }
    }
  }

  Future<void> _submit() async {
    final isStamp = _selectedType == StationProposalType.stampAmendment;
    final title = isStamp ? '紀念章修改條例' : _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty || content.isEmpty) return;

    if (_selectedType == StationProposalType.stampAmendment &&
        _originalImageBytes == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('請先選擇紀念章圖片。')));
      return;
    }

    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final user = AppData.stationUser!;

      if (_selectedType == StationProposalType.stampAmendment) {
        await widget.service.proposeStampAmendment(
          userId: user.uid,
          userName: user.userName,
          title: title,
          content: content,
          draft: StampProposalDraft(
            stationNameZh: widget.stationNameZh,
            sourceImageBytes: _originalImageBytes!,
            themeColorValue: _themeColor.value,
            applyBinaryProcessing: _applyBinaryProcessing,
            threshold: _threshold.round(),
          ),
        );
      } else {
        await widget.service.proposeLaw(
          userId: user.uid,
          userName: user.userName,
          title: title,
          content: content,
          isRepeal: widget.isRepeal,
          targetLawId: widget.targetLaw?['id'] as String?,
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('提案成功！')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      messenger.showSnackBar(
        SnackBar(content: Text(error.toString().replaceAll('Exception: ', ''))),
      );
    }
  }

  InputDecoration _inputDecoration({
    required String labelText,
    String? hintText,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      filled: true,
      fillColor: const Color(0xFFF8F1DF),
      labelStyle: TextStyle(
        color: widget.darkBg.withOpacity(0.78),
        fontWeight: FontWeight.w700,
      ),
      floatingLabelStyle: TextStyle(
        color: widget.darkBg,
        fontWeight: FontWeight.w900,
      ),
      hintStyle: TextStyle(color: widget.darkBg.withOpacity(0.42)),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(
          color: widget.darkBg.withOpacity(0.32),
          width: 1.2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: widget.goldColor, width: 2),
      ),
      disabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: widget.darkBg.withOpacity(0.18)),
      ),
    );
  }

  Future<void> _showCustomColorDialog() async {
    HSVColor workingColor = HSVColor.fromColor(_themeColor);

    final selected = await showDialog<Color>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final previewColor = workingColor.toColor();

            return AlertDialog(
              backgroundColor: const Color(0xFFF8F1DF),
              title: Text(
                '自訂印章顏色',
                style: TextStyle(
                  color: widget.darkBg,
                  fontWeight: FontWeight.w900,
                ),
              ),
              content: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      height: 56,
                      decoration: BoxDecoration(
                        color: previewColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: widget.darkBg.withOpacity(0.3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _ColorSliderRow(
                      label: '色相',
                      value: workingColor.hue,
                      min: 0,
                      max: 360,
                      onChanged: (value) {
                        setDialogState(() {
                          workingColor = workingColor.withHue(value);
                        });
                      },
                    ),
                    _ColorSliderRow(
                      label: '飽和',
                      value: workingColor.saturation,
                      min: 0,
                      max: 1,
                      onChanged: (value) {
                        setDialogState(() {
                          workingColor = workingColor.withSaturation(value);
                        });
                      },
                    ),
                    _ColorSliderRow(
                      label: '明度',
                      value: workingColor.value,
                      min: 0,
                      max: 1,
                      onChanged: (value) {
                        setDialogState(() {
                          workingColor = workingColor.withValue(value);
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '#${previewColor.value.toRadixString(16).substring(2).toUpperCase()}',
                      style: TextStyle(
                        color: widget.darkBg,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text('取消', style: TextStyle(color: widget.darkBg)),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.darkBg,
                    foregroundColor: widget.goldColor,
                  ),
                  onPressed: () =>
                      Navigator.of(dialogContext).pop(previewColor),
                  child: const Text('套用'),
                ),
              ],
            );
          },
        );
      },
    );

    if (selected == null || !mounted) return;

    setState(() => _themeColor = selected);
    await _refreshProcessedPreview();
  }

  @override
  Widget build(BuildContext context) {
    final isStamp = _selectedType == StationProposalType.stampAmendment;

    return Dialog(
      backgroundColor: widget.marbleColor,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 760),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isStamp ? Icons.approval_rounded : Icons.history_edu_rounded,
                color: widget.darkBg,
                size: 40,
              ),
              const SizedBox(height: 8),
              Text(
                widget.isRepeal ? '起草廢除案' : '起草新提案',
                style: TextStyle(
                  color: widget.darkBg,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'serif',
                ),
              ),
              if (!widget.isRepeal) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<StationProposalType>(
                  initialValue: _selectedType,
                  dropdownColor: const Color(0xFFF8F1DF),
                  style: TextStyle(
                    color: widget.darkBg,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                  iconEnabledColor: widget.darkBg,
                  decoration: _inputDecoration(labelText: '提案類型'),
                  items: const [
                    DropdownMenuItem(
                      value: StationProposalType.generalLaw,
                      child: Text('一般法律'),
                    ),
                    DropdownMenuItem(
                      value: StationProposalType.stampAmendment,
                      child: Text('紀念章修改條例'),
                    ),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (value) {
                          if (value == null) return;

                          setState(() {
                            _selectedType = value;

                            if (value == StationProposalType.stampAmendment) {
                              _titleController.text = '紀念章修改條例';
                            } else if (_titleController.text == '紀念章修改條例') {
                              _titleController.clear();
                            }
                          });
                        },
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _titleController,
                enabled: !widget.isRepeal && !isStamp && !_isSubmitting,
                style: TextStyle(
                  color: widget.darkBg,
                  fontWeight: FontWeight.bold,
                ),
                decoration: _inputDecoration(
                  labelText: isStamp ? '條例名稱（固定）' : '法案名稱',
                  hintText: isStamp ? '紀念章修改條例' : '請輸入法案名稱',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _contentController,
                maxLines: 4,
                enabled: !_isSubmitting,
                style: TextStyle(color: widget.darkBg),
                cursorColor: widget.darkBg,
                decoration: _inputDecoration(
                  labelText: widget.isRepeal
                      ? '廢除理由'
                      : isStamp
                      ? '紀念章修改說明'
                      : '法案內容',
                  hintText: widget.isRepeal
                      ? '請說明罷黜理由'
                      : isStamp
                      ? '請說明本次紀念章修改目的'
                      : '請輸入法案內容',
                ),
              ),
              if (isStamp) ...[const SizedBox(height: 16), _buildStampEditor()],
              const SizedBox(height: 16),
              Text(
                '注意：此操作將消耗 1 個 [共鳴議案]',
                style: TextStyle(
                  color: Colors.red.shade900,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(
                      '取消',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: _isSubmitting ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.darkBg,
                      foregroundColor: widget.goldColor,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: Colors.amber,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            '提案',
                            style: TextStyle(fontFamily: 'serif'),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStampEditor() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.35),
        border: Border.all(color: widget.darkBg.withOpacity(0.25)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('紀念章圖樣', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isSubmitting ? null : _pickStampImage,
              icon: const Icon(Icons.image_search_rounded),
              label: Text(_originalImageBytes == null ? '選擇圖片' : '重新選擇圖片'),
            ),
          ),
          const SizedBox(height: 12),
          const Text('主題色', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _stampColors.map((color) {
              final selected = color.value == _themeColor.value;

              return InkWell(
                onTap: _isSubmitting
                    ? null
                    : () async {
                        setState(() => _themeColor = color);
                        await _refreshProcessedPreview();
                      },
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? widget.goldColor : Colors.white,
                      width: selected ? 4 : 2,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isSubmitting ? null : _showCustomColorDialog,
              icon: Icon(Icons.palette_outlined, color: widget.darkBg),
              label: Text(
                '自選任意顏色',
                style: TextStyle(
                  color: widget.darkBg,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: widget.darkBg.withOpacity(0.45)),
                backgroundColor: const Color(0xFFF8F1DF),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '開啟印章加工',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            subtitle: const Text(
              '將圖片轉為單色、透明背景',
              style: TextStyle(fontSize: 12, color: Colors.black),
            ),
            value: _applyBinaryProcessing,
            onChanged: _isSubmitting
                ? null
                : (value) async {
                    setState(() => _applyBinaryProcessing = value);
                    await _refreshProcessedPreview();
                  },
          ),
          if (_applyBinaryProcessing) ...[
            Text('調整印章', style: const TextStyle(fontSize: 12)),
            Slider(
              min: 50,
              max: 230,
              divisions: 18,
              value: _threshold,
              onChanged: _isSubmitting
                  ? null
                  : (value) => setState(() => _threshold = value),
              onChangeEnd: (_) => _refreshProcessedPreview(),
            ),
          ],
          const SizedBox(height: 8),
          Center(
            child: _isProcessingImage
                ? const SizedBox(
                    width: 190,
                    height: 190,
                    child: Center(child: CircularProgressIndicator()),
                  )
                : _StampPreview(
                    localBytes: _processedPreviewBytes,
                    stampData: <String, dynamic>{
                      'themeColor': _themeColor.value,
                      'stationNameZh': widget.stationNameZh,
                      'exampleDate': '20260901',
                    },
                    size: 190,
                  ),
          ),
        ],
      ),
    );
  }
}

class _ColorSliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  const _ColorSliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 42,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFF151515),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            max > 1 ? value.round().toString() : value.toStringAsFixed(2),
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: Color(0xFF151515),
              fontFamily: 'monospace',
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }
}

class _StampPreview extends StatelessWidget {
  final Map<String, dynamic> stampData;
  final Uint8List? localBytes;
  final double size;

  const _StampPreview({
    required this.stampData,
    required this.size,
    this.localBytes,
  });

  @override
  Widget build(BuildContext context) {
    final colorValue =
        (stampData['themeColor'] as num?)?.toInt() ??
        const Color(0xFFB3261E).value;
    final color = Color(colorValue);
    final stationName = stampData['stationNameZh'] as String? ?? '未知站點';
    final exampleDate = stampData['exampleDate'] as String? ?? '20260901';
    // 紀念章通過後，Cloud Function 會把圖片從 voting 搬到 decided，
    // 但 registry 內可能同時保留舊的 votingStoragePath。
    // 因此必須優先使用 decidedStoragePath，否則會嘗試讀取已被刪除的 voting 檔案。
    final storagePath =
        stampData['decidedStoragePath'] as String? ??
        stampData['votingStoragePath'] as String?;

    return Container(
      width: size,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E7),
        border: Border.all(color: color.withOpacity(0.65), width: 2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: localBytes != null
                ? Image.memory(
                    localBytes!,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                  )
                : storagePath == null
                ? Icon(Icons.approval_rounded, size: size * 0.45, color: color)
                : FutureBuilder<String>(
                    future: FirebaseStorage.instance
                        .ref(storagePath)
                        .getDownloadURL(),
                    builder: (context, snapshot) {
                      final url = snapshot.data;
                      if (url == null) {
                        return Center(
                          child: snapshot.hasError
                              ? Icon(
                                  Icons.broken_image_rounded,
                                  size: size * 0.35,
                                  color: color.withOpacity(0.55),
                                )
                              : CircularProgressIndicator(color: color),
                        );
                      }

                      return Image.network(
                        url,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.broken_image_rounded,
                          size: size * 0.35,
                          color: color.withOpacity(0.55),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            stationName,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontFamily: 'serif',
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            exampleDate,
            style: TextStyle(
              color: color.withOpacity(0.8),
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
