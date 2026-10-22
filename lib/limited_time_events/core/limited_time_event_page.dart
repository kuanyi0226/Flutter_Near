import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import 'limited_time_event_config.dart';
import 'limited_time_event_gate.dart';
import 'limited_time_event_manager.dart';
import 'limited_time_event_module.dart';

class LimitedTimeEventPage extends StatelessWidget {
  const LimitedTimeEventPage({super.key});

  @override
  Widget build(BuildContext context) {
    final manager = LimitedTimeEventManager.instance;
    final active = <LimitedTimeEventModule>[
      ...manager.activeLimitedTimeEvents,
      ...manager.graceLimitedTimeEvents,
    ];
    final upcoming = manager.upcomingLimitedTimeEvents;

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        elevation: 0,
        title: const Text(
          '活動訊號',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 30),
        children: [
          const Text(
            '來自各站點的期間限定訊號',
            style: TextStyle(color: AppColors.bodyText, fontSize: 13),
          ),
          const SizedBox(height: 18),
          if (active.isNotEmpty)
            _LimitedTimeEventSection(title: '進行中', modules: active),
          if (upcoming.isNotEmpty)
            _LimitedTimeEventSection(title: '即將開始', modules: upcoming),
          if (active.isEmpty && upcoming.isEmpty)
            const _EmptyLimitedTimeEventState(),
        ],
      ),
    );
  }
}

class _LimitedTimeEventSection extends StatelessWidget {
  final String title;
  final List<LimitedTimeEventModule> modules;

  const _LimitedTimeEventSection({required this.title, required this.modules});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.titleText,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          ...modules.map(
            (module) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LimitedTimeEventGate(
                eventId: module.limitedTimeEventConfig.id,
                access: LimitedTimeEventAccess.catalogUi,
                child: _LimitedTimeEventCard(module: module),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LimitedTimeEventCard extends StatelessWidget {
  static final Map<String, Future<String?>> _bannerUrlCache =
      <String, Future<String?>>{};

  final LimitedTimeEventModule module;

  const _LimitedTimeEventCard({required this.module});

  Future<String?> _bannerUrl(String path) {
    if (path.isEmpty) return Future<String?>.value(null);
    return _bannerUrlCache.putIfAbsent(path, () async {
      try {
        return await FirebaseStorage.instance.ref(path).getDownloadURL();
      } catch (_) {
        return null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = module.limitedTimeEventConfig;
    final phase =
        LimitedTimeEventManager.instance.phaseOf(config.id) ??
        LimitedTimeEventPhase.archived;
    final canOpen =
        phase == LimitedTimeEventPhase.active ||
        phase == LimitedTimeEventPhase.grace;

    return Material(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canOpen
            ? () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => module.buildOverviewPage(context),
                  ),
                );
              }
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 150,
              width: double.infinity,
              child: FutureBuilder<String?>(
                future: _bannerUrl(config.bannerStoragePath),
                builder: (context, snapshot) {
                  final url = snapshot.data;
                  if (url == null || url.isEmpty) {
                    return const _BannerFallback();
                  }
                  return CachedNetworkImage(
                    imageUrl: url,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => const _BannerFallback(),
                    errorWidget: (_, __, ___) => const _BannerFallback(),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          config.nameZh,
                          style: const TextStyle(
                            color: AppColors.titleText,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      _PhaseChip(phase: phase),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    config.nameEn,
                    style: const TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 12,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    config.descriptionZh,
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${_date(config.startAt)} － ${_date(config.endAt)}',
                    style: const TextStyle(
                      color: Colors.white38,
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.year}.${local.month.toString().padLeft(2, '0')}.${local.day.toString().padLeft(2, '0')}';
  }
}

class _PhaseChip extends StatelessWidget {
  final LimitedTimeEventPhase phase;

  const _PhaseChip({required this.phase});

  @override
  Widget build(BuildContext context) {
    final label = switch (phase) {
      LimitedTimeEventPhase.upcoming => '即將開始',
      LimitedTimeEventPhase.active => '進行中',
      LimitedTimeEventPhase.grace => '收取期間',
      LimitedTimeEventPhase.archived => '已結束',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white12),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color.fromARGB(255, 247, 255, 158),
          fontSize: 11,
        ),
      ),
    );
  }
}

class _BannerFallback extends StatelessWidget {
  const _BannerFallback();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF32171C), Color(0xFF171311)],
        ),
      ),
      child: const Center(
        child: Icon(
          Icons.local_bar_rounded,
          color: Color(0xFFC88A65),
          size: 54,
        ),
      ),
    );
  }
}

class _EmptyLimitedTimeEventState extends StatelessWidget {
  const _EmptyLimitedTimeEventState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 80),
      child: Column(
        children: [
          Icon(Icons.radar_rounded, color: Colors.white24, size: 48),
          SizedBox(height: 12),
          Text('目前沒有可接收的限時活動訊號', style: TextStyle(color: AppColors.bodyText)),
        ],
      ),
    );
  }
}
