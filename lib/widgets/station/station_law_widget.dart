// lib/widgets/station_law_widget.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/station/station_law_service.dart';
import '../../materials/app_data.dart';

class StationLawWidget extends StatefulWidget {
  final String stationId;
  const StationLawWidget({super.key, required this.stationId});

  @override
  State<StationLawWidget> createState() => _StationLawWidgetState();
}

class _StationLawWidgetState extends State<StationLawWidget> {
  late StationLawService _lawService;
  bool _isCitizen = false;
  bool _checkingCitizen = true;

  int _currentLawTab = 0;

  final Color _marbleColor = const Color(0xFFE8DECA);
  final Color _goldColor = const Color(0xFFD4AF37);
  final Color _darkBg = const Color(0xFF151515);

  @override
  void initState() {
    super.initState();
    _lawService = StationLawService(stationId: widget.stationId);
    _verifyCitizenship();
  }

  Future<void> _verifyCitizenship() async {
    final uid = AppData.stationUser?.uid;
    if (uid != null) {
      bool citizen = await _lawService.checkCitizenship(uid);
      if (mounted) {
        setState(() {
          _isCitizen = citizen;
          _checkingCitizen = false;
        });
      }
    }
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

    final titleC = TextEditingController();
    final contentC = TextEditingController();

    if (isRepeal && targetLaw != null) {
      titleC.text = '【廢除】${targetLaw['title']}';
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        bool isSubmitting = false;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: _marbleColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.history_edu_rounded, color: _darkBg, size: 40),
                    const SizedBox(height: 8),
                    Text(
                      isRepeal ? '起草廢除案' : '起草新提案',
                      style: TextStyle(
                        color: _darkBg,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'serif',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: titleC,
                      enabled: !isRepeal && !isSubmitting,
                      style: TextStyle(
                        color: _darkBg,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: const InputDecoration(
                        labelText: '法案名稱',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: contentC,
                      maxLines: 4,
                      enabled: !isSubmitting,
                      style: TextStyle(color: _darkBg),
                      decoration: InputDecoration(
                        labelText: isRepeal ? '廢除理由' : '法案內容',
                        border: const OutlineInputBorder(),
                      ),
                    ),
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
                          onPressed: isSubmitting
                              ? null
                              : () => Navigator.pop(ctx),
                          child: Text(
                            '取消',
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _darkBg,
                            foregroundColor: _goldColor,
                          ),
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  if (titleC.text.isEmpty ||
                                      contentC.text.isEmpty)
                                    return;

                                  debugPrint(
                                    "DEBUG: [StationLawWidget] 按下銘刻按鈕，進入送出狀態",
                                  );
                                  setDialogState(() => isSubmitting = true);

                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );

                                  try {
                                    await _lawService.proposeLaw(
                                      userId: AppData.stationUser!.uid,
                                      userName: AppData.stationUser!.userName,
                                      title: titleC.text,
                                      content: contentC.text,
                                      isRepeal: isRepeal,
                                      targetLawId: targetLaw?['id'],
                                    );

                                    debugPrint(
                                      "DEBUG: [StationLawWidget] 提案 API 執行完畢",
                                    );
                                    if (mounted) {
                                      Navigator.pop(ctx);
                                      messenger.showSnackBar(
                                        const SnackBar(content: Text('提案成功！')),
                                      );
                                    }
                                  } catch (e) {
                                    debugPrint(
                                      "DEBUG: [StationLawWidget] 捕獲到錯誤: $e",
                                    );
                                    setDialogState(() => isSubmitting = false);
                                    if (mounted) {
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            e.toString().replaceAll(
                                              'Exception: ',
                                              '',
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                          child: isSubmitting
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
            );
          },
        );
      },
    );
  }

  void _showCodexWall(List<Map<String, dynamic>> historicalLaws) {
    historicalLaws.sort((a, b) {
      Timestamp tA = a['proposeTime'];
      Timestamp tB = b['proposeTime'];
      return tB.compareTo(tA);
    });

    showDialog(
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
                    itemBuilder: (context, i) {
                      final law = historicalLaws[i];
                      final bool isPassed =
                          law['status'] == 'active' ||
                          law['status'] == 'repealed_success';

                      final Timestamp? ts = law['proposeTime'];
                      String timeStr = '';
                      if (ts != null) {
                        final d = ts.toDate();
                        timeStr =
                            '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
                      }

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
                              law['title'],
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '提案者: ${law['proposerName']}  |  $timeStr',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              law['content'],
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '狀態: ${law['status'].toString().toUpperCase()}',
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
    bool isActive = _currentLawTab == index;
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
      child: StreamBuilder<DocumentSnapshot>(
        stream: _lawService.streamLaws(),
        builder: (context, snapshot) {
          if (!snapshot.hasData)
            return const Center(
              child: CircularProgressIndicator(color: Colors.amber),
            );

          final data = snapshot.data?.data() as Map<String, dynamic>? ?? {};
          final lawsMap = data['laws'] as Map<String, dynamic>? ?? {};

          List<Map<String, dynamic>> activeLaws = [];
          List<Map<String, dynamic>> votingLaws = [];
          List<Map<String, dynamic>> noticeLaws = [];
          List<Map<String, dynamic>> historicalLaws = [];

          final now = DateTime.now();

          lawsMap.forEach((key, val) {
            final law = Map<String, dynamic>.from(val);
            final status = law['status'] ?? '';
            final noticeEnd = (law['noticeEndTime'] as Timestamp).toDate();
            final votingEndTime = (law['votingEndTime'] as Timestamp).toDate();

            if (status == 'pending') {
              if (now.isAfter(votingEndTime)) {
                _lawService.settleLawIfExpired(key, law);
                historicalLaws.add(law);
              } else if (now.isAfter(noticeEnd)) {
                votingLaws.add(law);
              } else {
                noticeLaws.add(law);
              }
            } else if (status == 'active') {
              activeLaws.add(law);
              historicalLaws.add(law);
            } else {
              historicalLaws.add(law);
            }
          });

          Widget tabContent;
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
                    children: activeLaws
                        .map((l) => _buildActiveLawCard(l))
                        .toList(),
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
                        .map((l) => _buildPendingLawCard(l, true))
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
                        .map((l) => _buildPendingLawCard(l, false))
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
                    Column(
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
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 10,
                      offset: Offset(0, -5),
                    ),
                  ],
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
                        '起草新提案 (需消耗 1 個共鳴議案)',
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                law['title'],
                style: TextStyle(
                  color: _darkBg,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'serif',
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
            law['content'],
            style: TextStyle(color: _darkBg.withOpacity(0.8)),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingLawCard(Map<String, dynamic> law, bool isVotingPhase) {
    final noticeEnd = (law['noticeEndTime'] as Timestamp).toDate();
    final String statusText = isVotingPhase ? '投票進行中' : '七日公告期';

    final uid = AppData.stationUser?.uid ?? '';
    final votedUsers = List<String>.from(law['votedUsers'] ?? []);
    final bool hasVoted = votedUsers.contains(uid);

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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                law['title'],
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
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
            '提案者: ${law['proposerName']}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Text(law['content'], style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 16),

          if (isVotingPhase) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '支持: ${law['supportVotes']}  |  反對: ${law['opposeVotes']}',
                    style: const TextStyle(color: Colors.white54),
                  ),
                ),
                if (!hasVoted && _isCitizen) ...[
                  ElevatedButton(
                    onPressed: () => _lawService.voteLaw(
                      lawId: law['id'],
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
                      lawId: law['id'],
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
                ] else if (hasVoted) ...[
                  const Text(
                    '您已投票',
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
          ] else ...[
            Text(
              '開放投票時間: ${noticeEnd.month.toString().padLeft(2, '0')}/${noticeEnd.day.toString().padLeft(2, '0')} ${noticeEnd.hour.toString().padLeft(2, '0')}:${noticeEnd.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
