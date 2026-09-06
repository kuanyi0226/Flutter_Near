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

    final messenger = ScaffoldMessenger.of(context);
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
        messenger: messenger,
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
      barrierColor: Colors.black.withOpacity(0.78),
      builder: (ctx) {
        final screenSize = MediaQuery.of(ctx).size;

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: screenSize.height * 0.84,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF211F1B),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFF9B8254), width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black87,
                    blurRadius: 28,
                    offset: Offset(0, 14),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: CustomPaint(
                        painter: _StoneWallBackgroundPainter(),
                      ),
                    ),
                    Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.28),
                            border: const Border(
                              bottom: BorderSide(
                                color: Color(0x665F513B),
                                width: 1,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.account_balance_rounded,
                                color: Color(0xFFD6B76A),
                                size: 27,
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '法典之牆',
                                      style: TextStyle(
                                        color: Color(0xFFE6D5AA),
                                        fontSize: 25,
                                        fontWeight: FontWeight.w900,
                                        fontFamily: 'serif',
                                        letterSpacing: 3,
                                        shadows: [
                                          Shadow(
                                            color: Colors.black,
                                            blurRadius: 4,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(height: 3),
                                    Text(
                                      '每一道裂痕，都記錄著站點曾經做出的選擇',
                                      style: TextStyle(
                                        color: Color(0xFFB7A98A),
                                        fontSize: 11,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Color(0xFFC9B98F),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: historicalLaws.isEmpty
                              ? const Center(
                                  child: Text(
                                    '石壁尚未留下任何法令',
                                    style: TextStyle(
                                      color: Color(0xFFB7A98A),
                                      fontFamily: 'serif',
                                      fontSize: 15,
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    14,
                                    14,
                                    20,
                                  ),
                                  itemCount: historicalLaws.length,
                                  itemBuilder: (context, index) {
                                    final law = historicalLaws[index];
                                    final status =
                                        law['status'] as String? ?? '';
                                    final statusInfo = _lawStatusInfo(status);

                                    final timestamp =
                                        law['proposeTime'] as Timestamp?;
                                    final date = timestamp?.toDate();
                                    final timeText = date == null
                                        ? '日期不詳'
                                        : '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';

                                    return _StoneLawTablet(
                                      title: law['title'] as String? ?? '未命名提案',
                                      proposer:
                                          law['proposerName'] as String? ??
                                          '未知',
                                      dateText: timeText,
                                      content: law['content'] as String? ?? '',
                                      statusLabel: statusInfo.label,
                                      statusColor: statusInfo.color,
                                      supportVotes:
                                          (law['supportVotes'] as num?)
                                              ?.toInt() ??
                                          0,
                                      opposeVotes:
                                          (law['opposeVotes'] as num?)
                                              ?.toInt() ??
                                          0,
                                      isStampProposal: _isStampProposal(law),
                                      stampData: _isStampProposal(law)
                                          ? _stampData(law)
                                          : null,
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  _LawStatusInfo _lawStatusInfo(String status) {
    switch (status) {
      case 'active':
        return const _LawStatusInfo('執行中', Color(0xFFB9D59B));
      case 'pending':
        return const _LawStatusInfo('審議中', Color(0xFFD8C27A));
      case 'approved_pending_finalize':
        return const _LawStatusInfo('已通過・待套用', Color(0xFFD8C27A));
      case 'stamp_applied':
        return const _LawStatusInfo('紀念章已生效', Color(0xFF86C9B0));
      case 'repealed_success':
        return const _LawStatusInfo('罷黜通過', Color(0xFFD99A7C));
      case 'repealed':
        return const _LawStatusInfo('已廢止', Color(0xFF9F9A91));
      case 'rejected':
        return const _LawStatusInfo('未通過', Color(0xFFC77E72));
      case 'rejected_insufficient_votes':
        return const _LawStatusInfo('未達最低投票人數', Color(0xFFC77E72));
      default:
        return const _LawStatusInfo('狀態不明', Color(0xFFA8A39A));
    }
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
    final votingEnd = (law['votingEndTime'] as Timestamp?)?.toDate();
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
              votingEnd == null
                  ? '投票結束時間尚未設定'
                  : '投票結束時間：${votingEnd.month.toString().padLeft(2, '0')}/${votingEnd.day.toString().padLeft(2, '0')} ${votingEnd.hour.toString().padLeft(2, '0')}:${votingEnd.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              '投票數：$totalVotes / 通過至少需 ${StationLawService.minimumVotesToPass} 人',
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

class _LawStatusInfo {
  final String label;
  final Color color;

  const _LawStatusInfo(this.label, this.color);
}

class _StoneLawTablet extends StatelessWidget {
  final String title;
  final String proposer;
  final String dateText;
  final String content;
  final String statusLabel;
  final Color statusColor;
  final int supportVotes;
  final int opposeVotes;
  final bool isStampProposal;
  final Map<String, dynamic>? stampData;

  const _StoneLawTablet({
    required this.title,
    required this.proposer,
    required this.dateText,
    required this.content,
    required this.statusLabel,
    required this.statusColor,
    required this.supportVotes,
    required this.opposeVotes,
    required this.isStampProposal,
    this.stampData,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: CustomPaint(
        painter: _StoneTabletPainter(accentColor: statusColor),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFFE5D8BC),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'serif',
                        letterSpacing: 1.2,
                        shadows: [
                          Shadow(
                            color: Colors.black,
                            blurRadius: 3,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: statusColor.withOpacity(0.72),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                '提案者：$proposer　｜　$dateText',
                style: const TextStyle(
                  color: Color(0xFFADA087),
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                height: 1,
                color: const Color(0xFF8B7A5C).withOpacity(0.28),
              ),
              const SizedBox(height: 12),
              Text(
                content,
                style: const TextStyle(
                  color: Color(0xFFC9BDA4),
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _CodexVoteCount(
                      icon: Icons.thumb_up_alt_rounded,
                      label: '贊成',
                      count: supportVotes,
                      color: const Color(0xFFC7B56E),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _CodexVoteCount(
                      icon: Icons.thumb_down_alt_rounded,
                      label: '反對',
                      count: opposeVotes,
                      color: const Color(0xFFC17A70),
                    ),
                  ),
                ],
              ),
              if (isStampProposal && stampData != null) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.center,
                  child: _StampPreview(stampData: stampData!, size: 165),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CodexVoteCount extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final Color color;

  const _CodexVoteCount({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.42), width: 0.8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '$label：$count 人',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                fontFamily: 'serif',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StoneWallBackgroundPainter extends CustomPainter {
  const _StoneWallBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF2B2924), Color(0xFF1E1D19), Color(0xFF25231F)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Offset.zero & size);

    canvas.drawRect(Offset.zero & size, base);

    final stainPaint = Paint()
      ..color = const Color(0xFF6D6048).withOpacity(0.08);

    final stains = <Rect>[
      Rect.fromLTWH(size.width * 0.08, 48, 90, 44),
      Rect.fromLTWH(size.width * 0.62, 110, 120, 62),
      Rect.fromLTWH(size.width * 0.18, size.height * 0.54, 135, 74),
      Rect.fromLTWH(size.width * 0.66, size.height * 0.72, 90, 48),
    ];

    for (final stain in stains) {
      canvas.drawOval(stain, stainPaint);
    }

    final crackPaint = Paint()
      ..color = const Color(0xFF0D0C0A).withOpacity(0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final cracks = <Path>[
      Path()
        ..moveTo(18, 86)
        ..lineTo(42, 112)
        ..lineTo(35, 141)
        ..lineTo(58, 167),
      Path()
        ..moveTo(size.width - 28, 58)
        ..lineTo(size.width - 52, 92)
        ..lineTo(size.width - 44, 128),
      Path()
        ..moveTo(12, size.height * 0.74)
        ..lineTo(39, size.height * 0.70)
        ..lineTo(55, size.height * 0.75)
        ..lineTo(74, size.height * 0.72),
    ];

    for (final crack in cracks) {
      canvas.drawPath(crack, crackPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StoneTabletPainter extends CustomPainter {
  final Color accentColor;

  const _StoneTabletPainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);

    final stonePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF4A4842), Color(0xFF34332F), Color(0xFF403E39)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(rect);

    final path = Path()
      ..moveTo(9, 0)
      ..lineTo(size.width - 14, 0)
      ..lineTo(size.width, 10)
      ..lineTo(size.width - 3, size.height - 13)
      ..lineTo(size.width - 15, size.height)
      ..lineTo(11, size.height - 2)
      ..lineTo(0, size.height - 14)
      ..lineTo(3, 11)
      ..close();

    canvas.drawShadow(path, Colors.black87, 10, false);
    canvas.drawPath(path, stonePaint);

    final edgePaint = Paint()
      ..color = const Color(0xFF8F8777).withOpacity(0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(path, edgePaint);

    final accentPaint = Paint()
      ..color = accentColor.withOpacity(0.68)
      ..strokeWidth = 3;
    canvas.drawLine(
      const Offset(4, 18),
      Offset(4, size.height - 18),
      accentPaint,
    );

    final stainPaint = Paint()
      ..color = const Color(0xFF161512).withOpacity(0.14);

    canvas.drawOval(Rect.fromLTWH(size.width * 0.62, 18, 95, 32), stainPaint);
    canvas.drawOval(Rect.fromLTWH(22, size.height * 0.62, 76, 28), stainPaint);

    final crackPaint = Paint()
      ..color = const Color(0xFF171612).withOpacity(0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    final crack = Path()
      ..moveTo(size.width - 24, size.height * 0.20)
      ..lineTo(size.width - 41, size.height * 0.28)
      ..lineTo(size.width - 34, size.height * 0.36)
      ..lineTo(size.width - 52, size.height * 0.44);
    canvas.drawPath(crack, crackPaint);
  }

  @override
  bool shouldRepaint(covariant _StoneTabletPainter oldDelegate) {
    return oldDelegate.accentColor != accentColor;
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
  final ScaffoldMessengerState messenger;

  const _ProposalDialog({
    required this.service,
    required this.stationNameZh,
    required this.marbleColor,
    required this.goldColor,
    required this.darkBg,
    required this.isRepeal,
    required this.targetLaw,
    required this.messenger,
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
      widget.messenger.showSnackBar(SnackBar(content: Text('$error')));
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
      widget.messenger.showSnackBar(
        const SnackBar(content: Text('請先選擇紀念章圖片。')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final messenger = widget.messenger;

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
                onTapOutside: (_) {
                  FocusManager.instance.primaryFocus?.unfocus();
                },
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
                onTapOutside: (_) {
                  FocusManager.instance.primaryFocus?.unfocus();
                },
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
