import 'dart:convert';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';

class UpdateHistoryPage extends StatefulWidget {
  const UpdateHistoryPage({super.key});

  @override
  State<UpdateHistoryPage> createState() => _UpdateHistoryPageState();
}

class _UpdateHistoryPageState extends State<UpdateHistoryPage> {
  final FirebaseRemoteConfig _remoteConfig = FirebaseRemoteConfig.instance;

  bool _isLoading = true;
  String? _error;
  List<_UpdateHistoryEntry> _entries = const <_UpdateHistoryEntry>[];

  @override
  void initState() {
    super.initState();
    _loadUpdateHistory();
  }

  Future<void> _loadUpdateHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // 正常情況下，App 啟動流程應該已經 fetchAndActivate 過 Remote Config。
      // 這裡只讀目前已啟用的值，避免為了打開這個頁面再次觸發遠端抓取。
      final raw = _remoteConfig.getString('update_history').trim();

      if (raw.isEmpty) {
        if (!mounted) return;
        setState(() {
          _entries = const <_UpdateHistoryEntry>[];
          _isLoading = false;
        });
        return;
      }

      final decoded = jsonDecode(raw);

      final List<dynamic> rawEntries;
      if (decoded is List) {
        rawEntries = decoded;
      } else if (decoded is Map<String, dynamic>) {
        final value = decoded['updates'];
        if (value is! List) {
          throw const FormatException(
            'update_history JSON 必須是陣列，或包含 updates 陣列。',
          );
        }
        rawEntries = value;
      } else {
        throw const FormatException('update_history JSON 格式錯誤。');
      }

      final entries = rawEntries
          .whereType<Map>()
          .map(
            (item) =>
                _UpdateHistoryEntry.fromMap(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.version.isNotEmpty)
          .toList(growable: false);

      entries.sort((a, b) => b.sortDate.compareTo(a.sortDate));

      if (!mounted) return;
      setState(() {
        _entries = entries;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '更新紀錄載入失敗：$e';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        elevation: 0,
        leading: IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        title: const Text(
          '更新紀錄',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: _GridBackground()),
          SafeArea(
            top: false,
            child: RefreshIndicator(
              color: AppColors.primaryBlue,
              backgroundColor: AppColors.cardBackground,
              onRefresh: _reloadFromRemoteConfig,
              child: _buildBody(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reloadFromRemoteConfig() async {
    try {
      await _remoteConfig.fetchAndActivate();
    } catch (_) {
      // 即使 fetch 失敗，也保留目前已啟用的 Remote Config 值繼續讀取。
    }
    await _loadUpdateHistory();
  }

  Widget _buildBody() {
    if (_isLoading) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
        children: const [
          SizedBox(height: 120),
          Center(
            child: CircularProgressIndicator(color: AppColors.primaryBlue),
          ),
        ],
      );
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        children: [
          const _PageIntro(),
          const SizedBox(height: 20),
          _HudPanel(
            child: Column(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.accentPink,
                  size: 34,
                ),
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _reloadFromRemoteConfig,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('重新載入'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryBlue,
                    side: BorderSide(
                      color: AppColors.primaryBlue.withOpacity(0.55),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (_entries.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
        children: const [
          _PageIntro(),
          SizedBox(height: 20),
          _HudPanel(
            child: Column(
              children: [
                Icon(
                  Icons.history_toggle_off_rounded,
                  color: AppColors.primaryBlue,
                  size: 34,
                ),
                SizedBox(height: 10),
                Text(
                  '目前還沒有更新紀錄',
                  style: TextStyle(
                    color: AppColors.titleText,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  '新的版本資訊會在這裡留下紀錄。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      children: [
        const _PageIntro(),
        const SizedBox(height: 20),
        const _SignalStripe(),
        const SizedBox(height: 20),
        const _SectionTitle(code: 'LOG', title: '版本紀錄'),
        const SizedBox(height: 10),
        for (var i = 0; i < _entries.length; i++) ...[
          _UpdateCard(entry: _entries[i], isLatest: i == 0),
          if (i != _entries.length - 1) const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _UpdateHistoryEntry {
  final String version;
  final String date;
  final DateTime sortDate;
  final List<String> content;

  const _UpdateHistoryEntry({
    required this.version,
    required this.date,
    required this.sortDate,
    required this.content,
  });

  factory _UpdateHistoryEntry.fromMap(Map<String, dynamic> map) {
    final version = (map['version'] ?? '').toString().trim();
    final date = (map['date'] ?? '').toString().trim();

    final rawContent = map['content'];
    final content = <String>[];

    if (rawContent is List) {
      for (final item in rawContent) {
        final text = item.toString().trim();
        if (text.isNotEmpty) content.add(text);
      }
    } else if (rawContent != null) {
      final text = rawContent.toString().trim();
      if (text.isNotEmpty) content.add(text);
    }

    return _UpdateHistoryEntry(
      version: version,
      date: date,
      sortDate:
          DateTime.tryParse(date) ?? DateTime.fromMillisecondsSinceEpoch(0),
      content: content,
    );
  }
}

class _PageIntro extends StatelessWidget {
  const _PageIntro();

  @override
  Widget build(BuildContext context) {
    return const _HudPanel(
      child: Column(
        children: [
          _UpdateIcon(),
          SizedBox(height: 16),
          Text(
            'App更新日記',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.titleText,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: 2.8,
            ),
          ),
          SizedBox(height: 7),
          Text(
            'Update History',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.primaryBlue,
              fontFamily: 'monospace',
              fontSize: 10,
              letterSpacing: 1.4,
            ),
          ),
          SizedBox(height: 7),
          Text(
            '目前版本： ${AppData.app_version}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.primaryBlue,
              fontFamily: 'monospace',
              fontSize: 10,
              letterSpacing: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateIcon extends StatelessWidget {
  const _UpdateIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 82,
      height: 82,
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(0.10),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.7)),
        boxShadow: const [
          BoxShadow(
            color: AppColors.glowShadow,
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: const Icon(
        Icons.system_update_alt_rounded,
        size: 43,
        color: AppColors.primaryBlue,
      ),
    );
  }
}

class _UpdateCard extends StatelessWidget {
  final _UpdateHistoryEntry entry;
  final bool isLatest;

  const _UpdateCard({required this.entry, required this.isLatest});

  @override
  Widget build(BuildContext context) {
    return _HudPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppColors.primaryBlue.withOpacity(0.55),
                  ),
                ),
                child: Text(
                  'VER ${entry.version}',
                  style: const TextStyle(
                    color: AppColors.primaryBlue,
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    _formatDate(entry.date),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: AppColors.bodyText.withOpacity(0.78),
                      fontFamily: 'monospace',
                      fontSize: 10,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (isLatest) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.accentPink.withOpacity(0.10),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: AppColors.accentPink.withOpacity(0.42),
                ),
              ),
              child: const Text(
                'LATEST',
                style: TextStyle(
                  color: AppColors.accentPink,
                  fontFamily: 'monospace',
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Divider(height: 1, color: AppColors.bodyText.withOpacity(0.16)),
          const SizedBox(height: 14),
          if (entry.content.isEmpty)
            const Text(
              '此版本沒有附加更新說明。',
              style: TextStyle(
                color: AppColors.bodyText,
                fontSize: 13,
                height: 1.5,
              ),
            )
          else
            ...entry.content.map(
              (text) => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 7),
                      child: SizedBox(
                        width: 5,
                        height: 5,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        text,
                        style: const TextStyle(
                          color: AppColors.bodyText,
                          fontSize: 13,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _formatDate(String raw) {
    final date = DateTime.tryParse(raw);
    if (date == null) return raw.isEmpty ? 'DATE UNKNOWN' : raw;

    final y = date.year.toString();
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y.$m.$d';
  }
}

class _SectionTitle extends StatelessWidget {
  final String code;
  final String title;

  const _SectionTitle({required this.code, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.primaryBlue.withOpacity(0.55)),
          ),
          child: Text(
            code,
            style: const TextStyle(
              color: AppColors.primaryBlue,
              fontFamily: 'monospace',
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: AppColors.titleText,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }
}

class _HudPanel extends StatelessWidget {
  final Widget child;

  const _HudPanel({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground.withOpacity(0.86),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.38)),
      ),
      child: child,
    );
  }
}

class _SignalStripe extends StatelessWidget {
  const _SignalStripe();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 5,
      child: Row(
        children: List.generate(
          18,
          (index) => Expanded(
            child: ColoredBox(
              color: index.isEven
                  ? AppColors.primaryBlue
                  : AppColors.accentPink,
            ),
          ),
        ),
      ),
    );
  }
}

class _GridBackground extends StatelessWidget {
  const _GridBackground();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _GridPainter());
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.bodyText.withOpacity(0.08)
      ..strokeWidth = 0.6;

    const spacing = 28.0;

    for (double x = 0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }

    for (double y = 0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
