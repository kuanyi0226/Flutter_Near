import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../core/limited_time_event_config.dart';
import '../core/limited_time_event_manager.dart';
import 'first_brew_config.dart';
import 'first_brew_service.dart';

class FirstBrewPage extends StatelessWidget {
  final LimitedTimeEventConfig limitedTimeEventConfig;
  final FirstBrewService service;

  const FirstBrewPage({
    super.key,
    required this.limitedTimeEventConfig,
    required this.service,
  });

  @override
  Widget build(BuildContext context) {
    final phase =
        LimitedTimeEventManager.instance.phaseOf(limitedTimeEventConfig.id) ??
        LimitedTimeEventPhase.archived;
    final config = service.firstBrewConfig;

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        elevation: 0,
        title: Text(limitedTimeEventConfig.nameZh),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFF3A1D22), Color(0xFF201817)],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: const Color(0xFF9B6256).withOpacity(0.55),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.local_bar_rounded,
                      color: Color(0xFFD09A70),
                      size: 34,
                    ),
                    const Spacer(),
                    _PhaseBadge(phase: phase),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  limitedTimeEventConfig.nameZh,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  limitedTimeEventConfig.nameEn,
                  style: const TextStyle(
                    color: Color(0xFFD09A70),
                    letterSpacing: 1.5,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  limitedTimeEventConfig.descriptionZh,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '${_date(limitedTimeEventConfig.startAt)} － ${_date(limitedTimeEventConfig.endAt)}',
                  style: const TextStyle(
                    color: Colors.white54,
                    fontFamily: 'monospace',
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const _Title('活動規則'),
          const SizedBox(height: 10),
          _RuleCard(
            icon: Icons.inventory_2_outlined,
            title:
                '有限的${service.getInventoryDefinition(FirstBrewConfig.oakBarrelKey).nameZh}',
            body:
                '每次開始釀造都要消耗 1 個${service.getInventoryDefinition(FirstBrewConfig.oakBarrelKey).nameZh}。',
          ),
          const SizedBox(height: 9),
          _RuleCard(
            icon: Icons.tune_rounded,
            title: '自由調配',
            body:
                '每桶最多投入 ${config.maxIngredientUnits} 份風味素材。投入數量決定甜、香、酸、醇、澀五種屬性。',
          ),
          const SizedBox(height: 9),
          _RuleCard(
            icon: Icons.hourglass_bottom_rounded,
            title: '時間形成濃烈度',
            body:
                '釀造時間決定 1～5 的濃烈度與酒色深淺，不代表品質高低。完成後需在 ${config.claimWindowHours} 小時內收取。',
          ),
          const SizedBox(height: 22),
          const _Title('釀酒素材'),
          const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final barrel = service.getInventoryDefinition(
                FirstBrewConfig.oakBarrelKey,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.cardBackground,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: Image.asset(
                          barrel.imagePath,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.inventory_2_rounded,
                            color: AppColors.bodyText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              barrel.nameZh,
                              style: const TextStyle(
                                color: AppColors.titleText,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              barrel.description,
                              style: const TextStyle(
                                color: AppColors.bodyText,
                                fontSize: 11,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _AcquisitionRoute(
                              text: _acquisitionRoute(
                                FirstBrewConfig.oakBarrelKey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFC88766).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '釀造必需品',
                          style: TextStyle(
                            color: Color(0xFFC88766),
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          ...service.getMaterialDefinitions().map((material) {
            final item = material.inventoryDefinition;
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.cardBackground,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.white10),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Image.asset(
                        item.imagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.eco_rounded,
                          color: AppColors.bodyText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.nameZh,
                            style: const TextStyle(
                              color: AppColors.titleText,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.bodyText,
                              fontSize: 11,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _AcquisitionRoute(
                            text: _acquisitionRoute(material.inventoryKey),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: FirstBrewConfig.baseColors[material.attribute]
                            ?.withOpacity(0.13),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        FirstBrewConfig.attributeNameZh(material.attribute),
                        style: TextStyle(
                          color: FirstBrewConfig.baseColors[material.attribute],
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          const Text(
            '釀酒地窖位於各站點的功能選單。活動進入收取期間後，不再接受新的釀造。',
            style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.45),
          ),
        ],
      ),
    );
  }

  static String _acquisitionRoute(String inventoryKey) {
    switch (inventoryKey) {
      case FirstBrewConfig.starDewFruitKey:
        return '每日簽到獲得 1 個';
      case FirstBrewConfig.firstBloomKey:
        return '於站點餵食光精靈、留下幻象字條、留下咖啡有機率獲得；'
            '三種方式合計每日最多獲得 5 個';
      case FirstBrewConfig.wastelandBerryKey:
        return '完成區域異常或文明回響並成功結算時，有機率獲得';
      case FirstBrewConfig.septemberWheatKey:
        return '白天進入任意站點有機率獲得，每個站點每日最多獲得一個';
      case FirstBrewConfig.twilightSpiceKey:
        return '夜間進入任意站點有機率獲得，每個站點每日最多獲得一個';
      case FirstBrewConfig.oakBarrelKey:
        return '活動期間限量發放';
      default:
        return '目前沒有可用的取得途徑。';
    }
  }

  static String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.year}.${local.month.toString().padLeft(2, '0')}.${local.day.toString().padLeft(2, '0')}';
  }
}

class _AcquisitionRoute extends StatelessWidget {
  final String text;

  const _AcquisitionRoute({required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.route_rounded, size: 13, color: Color(0xFFC88766)),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            '獲得途徑：$text',
            style: const TextStyle(
              color: Color(0xFFBFAFA7),
              fontSize: 10.5,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _Title extends StatelessWidget {
  final String text;

  const _Title(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: AppColors.titleText,
      fontSize: 18,
      fontWeight: FontWeight.bold,
    ),
  );
}

class _RuleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _RuleCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFFC88766), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhaseBadge extends StatelessWidget {
  final LimitedTimeEventPhase phase;

  const _PhaseBadge({required this.phase});

  @override
  Widget build(BuildContext context) {
    final text = switch (phase) {
      LimitedTimeEventPhase.upcoming => '即將開始',
      LimitedTimeEventPhase.active => '進行中',
      LimitedTimeEventPhase.grace => '收取期間',
      LimitedTimeEventPhase.archived => '已結束',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white12),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white70, fontSize: 11),
      ),
    );
  }
}
