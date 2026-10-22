import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/inventory_dictionary.dart';
import '../core/limited_time_event_config.dart';
import 'halloween_config.dart';
import 'halloween_models.dart';
import 'halloween_service.dart';

class HalloweenPage extends StatefulWidget {
  final LimitedTimeEventConfig limitedTimeEventConfig;
  final HalloweenConfig config;
  final HalloweenService service;

  const HalloweenPage({
    super.key,
    required this.limitedTimeEventConfig,
    required this.config,
    required this.service,
  });

  @override
  State<HalloweenPage> createState() => _HalloweenPageState();
}

class _HalloweenPageState extends State<HalloweenPage> {
  HalloweenStatus? _status;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final status = await widget.service.loadStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  Future<void> _run(
    Future<HalloweenStatus> Function() action, {
    String? successMessage,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final status = await action();
      if (!mounted) return;
      setState(() => _status = status);
      if (successMessage != null) {
        final messenger = ScaffoldMessenger.of(context);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(successMessage),
              behavior: SnackBarBehavior.fixed,
            ),
          );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        elevation: 0,
        title: Text(widget.limitedTimeEventConfig.nameZh),
      ),
      body: status == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator(color: Color(0xFFD59B61))
                  : TextButton(onPressed: _load, child: const Text('重新載入')),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                children: <Widget>[
                  _Header(config: widget.limitedTimeEventConfig),
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _CountCard(
                          itemId: HalloweenConfig.redCandyId,
                          count: status.redCandy,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PlainCountCard(
                          label: '收到的糖果',
                          count: status.blueCandyReceived,
                          icon: Icons.card_giftcard_rounded,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const _Notice(content: '紅色糖果只能用來送人，不會計入收到的糖果數量'),
                  const SizedBox(height: 10),
                  _ProgressCard(
                    title: '2026萬聖狂歡限定紀念徽章',
                    value: status.blueCandyReceived,
                    target: widget.config.badgeCandyRequired,
                    claimed: status.pumpkinBadgeClaimed,
                    actionLabel: '領取徽章',
                    busy: _busy,
                    onPressed: () => _run(
                      widget.service.claimBadge,
                      successMessage: '已領取「2026萬聖狂歡」勳章。',
                    ),
                  ),
                  const SizedBox(height: 8),
                  const _Notice(content: '可於「用戶中心 - 徽章牆」查看並配戴獲得的勳章'),
                  const SizedBox(height: 10),
                  _EnergyCard(
                    status: status,
                    step: widget.config.fireEnergyStep,
                    busy: _busy,
                    onClaim: () => _run(
                      widget.service.claimFires,
                      successMessage: '已領取萬聖鬼火。',
                    ),
                  ),
                  const SizedBox(height: 22),
                  const _SectionTitle('如何累積萬聖能量'),
                  const SizedBox(height: 8),
                  const _RuleList(),
                  const SizedBox(height: 22),
                  const _SectionTitle('活動商店'),
                  const SizedBox(height: 8),
                  ...widget.config.shopItems.map(
                    (item) => _ShopItemCard(
                      item: item,
                      status: status,
                      busy: _busy,
                      onBuy: () => _run(
                        () => widget.service.buyItem(item.itemId),
                        successMessage:
                            '已兌換「${InventoryDictionary.get(item.itemId).nameZh}」。',
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Header extends StatelessWidget {
  final LimitedTimeEventConfig config;

  const _Header({required this.config});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: <Color>[Color(0xFF3B2521), Color(0xFF1C2020)],
      ),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFB77A4B).withValues(alpha: .55)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Icon(Icons.nightlight_round, color: Color(0xFFE5B16F), size: 34),
        const SizedBox(height: 12),
        Text(
          config.nameZh,
          style: const TextStyle(
            color: AppColors.titleText,
            fontSize: 27,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          config.descriptionZh,
          style: const TextStyle(color: AppColors.bodyText, height: 1.5),
        ),
        const SizedBox(height: 10),
        Text(
          '${_date(config.startAt)} － ${_date(config.endAt)}',
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
      ],
    ),
  );

  static String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.year}.${local.month.toString().padLeft(2, '0')}.'
        '${local.day.toString().padLeft(2, '0')}';
  }
}

class _CountCard extends StatelessWidget {
  final String itemId;
  final int count;

  const _CountCard({required this.itemId, required this.count});

  @override
  Widget build(BuildContext context) {
    final item = InventoryDictionary.get(itemId);
    return _StatShell(
      child: Row(
        children: <Widget>[
          Image.asset(
            item.imagePath,
            width: 48,
            height: 48,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.nameZh,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '×$count',
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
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

class _PlainCountCard extends StatelessWidget {
  final String label;
  final int count;
  final IconData icon;

  const _PlainCountCard({
    required this.label,
    required this.count,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => _StatShell(
    child: Row(
      children: <Widget>[
        Icon(icon, size: 38, color: const Color(0xFF9CBBC4)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
              ),
              Text(
                '$count',
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _StatShell extends StatelessWidget {
  final Widget child;

  const _StatShell({required this.child});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white10),
    ),
    child: child,
  );
}

class _Notice extends StatelessWidget {
  final String content;
  const _Notice({required this.content});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: Color(0xFFE5B16F),
          ),
        ),
        SizedBox(width: 7),
        Expanded(
          child: Text(
            content,
            style: TextStyle(
              color: AppColors.bodyText,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}

class _ProgressCard extends StatelessWidget {
  final String title;
  final String actionLabel;
  final int value;
  final int target;
  final bool claimed;
  final bool busy;
  final VoidCallback onPressed;

  const _ProgressCard({
    required this.title,
    required this.value,
    required this.target,
    required this.claimed,
    required this.actionLabel,
    required this.busy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final ready = value >= target && !claimed;
    return _StatShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                claimed ? '已領取' : '${value.clamp(0, target)} / $target',
                style: const TextStyle(color: Color(0xFFE5B16F)),
              ),
            ],
          ),
          const SizedBox(height: 9),
          LinearProgressIndicator(
            value: target > 0 ? (value / target).clamp(0, 1) : 0,
            color: const Color(0xFFE5B16F),
            backgroundColor: Colors.white10,
          ),
          if (!claimed) ...<Widget>[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: ready && !busy ? onPressed : null,
                child: Text(actionLabel),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EnergyCard extends StatelessWidget {
  final HalloweenStatus status;
  final int step;
  final bool busy;
  final VoidCallback onClaim;

  const _EnergyCard({
    required this.status,
    required this.step,
    required this.busy,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final earned = step > 0 ? status.halloweenEnergy ~/ step : 0;
    final claimable = (earned - status.claimedFireLevels)
        .clamp(0, 1 << 30)
        .toInt();
    final currentStepEnergy = step > 0 ? status.halloweenEnergy % step : 0;
    final energyUntilNext = step > 0 ? step - currentStepEnergy : 0;
    final progress = step > 0 ? currentStepEnergy / step : 0.0;
    final fire = InventoryDictionary.get(HalloweenConfig.wispId);
    return _StatShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.bolt_rounded,
                size: 42,
                color: Color(0xFFE5B16F),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      '萬聖能量',
                      style: TextStyle(color: AppColors.bodyText),
                    ),
                    Text(
                      '${status.halloweenEnergy}',
                      style: const TextStyle(
                        color: AppColors.titleText,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Image.asset(
                    fire.imagePath,
                    width: 38,
                    height: 38,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(width: 5),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        fire.nameZh,
                        style: const TextStyle(
                          color: AppColors.bodyText,
                          fontSize: 10,
                        ),
                      ),
                      Text(
                        '×${status.halloweenWisps}',
                        style: const TextStyle(
                          color: Color(0xFFAED7D8),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: progress,
                    color: const Color(0xFFE5B16F),
                    backgroundColor: Colors.white10,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$currentStepEnergy / $step',
                style: const TextStyle(color: AppColors.bodyText, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '目前總能量 ${status.halloweenEnergy}；再獲得 $energyUntilNext 點可解鎖下一個${fire.nameZh}。目前可領取 $claimable 個。',
            style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
          ),
          const SizedBox(height: 9),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: claimable > 0 && !busy ? onClaim : null,
              child: Text(claimable > 0 ? '領取全部 $claimable 個' : '目前沒有可領取的鬼火'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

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

class _RuleList extends StatelessWidget {
  const _RuleList();

  static const List<String> rules = <String>[
    '每日簽到：5 點，並獲得 5 顆紅色糖果',
    '每天進入站點：3 點',
    '每站每天發送聊天室訊息：3 點',
    '每天完成一次給糖或搗蛋：10 點',
    '每站每天留下咖啡：5 點',
    '每站每天留下幻象字條：10 點',
    '每天完成一次區域異常：5 點',
    '每天完成一次文明回響：5 點',
  ];

  @override
  Widget build(BuildContext context) => _StatShell(
    child: Column(
      children: rules
          .map(
            (rule) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Icon(
                      Icons.brightness_1,
                      size: 7,
                      color: Color(0xFFE5B16F),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      rule,
                      style: const TextStyle(
                        color: AppColors.bodyText,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(growable: false),
    ),
  );
}

class _ShopItemCard extends StatelessWidget {
  final HalloweenShopItem item;
  final HalloweenStatus status;
  final bool busy;
  final VoidCallback onBuy;

  const _ShopItemCard({
    required this.item,
    required this.status,
    required this.busy,
    required this.onBuy,
  });

  @override
  Widget build(BuildContext context) {
    final definition = InventoryDictionary.get(item.itemId);
    final sold =
        item.purchaseOnce && status.purchasedOnceItems.contains(item.itemId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: _StatShell(
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 58,
              height: 58,
              child: Image.asset(
                definition.imagePath,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.bodyText,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    definition.nameZh,
                    style: const TextStyle(
                      color: AppColors.titleText,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    item.purchaseOnce ? '限定一次' : '不限購買數量',
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: !sold && !busy && status.halloweenWisps >= item.price
                  ? onBuy
                  : null,
              child: Text(sold ? '已兌換' : '${item.price} 鬼火'),
            ),
          ],
        ),
      ),
    );
  }
}
