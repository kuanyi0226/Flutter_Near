import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import 'terms_privacy_page.dart';

class AboutNearPage extends StatelessWidget {
  const AboutNearPage({super.key});

  static final String appVersion = AppData.app_version;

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
          '關於 Near',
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
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
              children: [
                const _HudPanel(
                  child: Column(
                    children: [
                      _NearLogo(),
                      SizedBox(height: 16),
                      Text(
                        'NEAR',
                        style: TextStyle(
                          color: AppColors.titleText,
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 5,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'STAY CLOSE, WITHOUT THE PRESSURE.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.primaryBlue,
                          fontFamily: 'monospace',
                          fontSize: 10,
                          letterSpacing: 1.4,
                        ),
                      ),
                      SizedBox(height: 14),
                      Text(
                        '世界已經破碎，但我們仍能慢慢建立生活。',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.bodyText,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const _SignalStripe(),
                const SizedBox(height: 20),
                const _SectionTitle(code: 'MISSION', title: '我們想建立的世界'),
                const SizedBox(height: 10),
                const _HudPanel(
                  child: Text(
                    'Near 是一款以真實地點為基礎的低壓力社交 App。'
                    '在星塵風暴後的世界裡，現實中的各種場所會成為倖存者站點。'
                    '你可以在每天經過的地方留下訊息、餵食光精靈、參與站點活動，'
                    '並與附近的人建立不必急著靠近的微小連結，沒有強制互動，而是讓關係自然累積。',
                    style: TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 15,
                      height: 1.65,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const _SectionTitle(code: 'VALUES', title: 'Near 的核心價值'),
                const SizedBox(height: 10),
                const _ValueGrid(),
                const SizedBox(height: 20),
                const _SectionTitle(code: 'WORLD', title: '關於這個世界'),
                const SizedBox(height: 10),
                const _HudPanel(
                  child: Column(
                    children: [
                      _InfoRow(
                        icon: Icons.location_on_rounded,
                        title: '站點即避難所',
                        description: '真實地標會被映射為倖存者站點，只有抵達附近才能進入。',
                      ),
                      _Divider(),
                      _InfoRow(
                        icon: Icons.auto_awesome_rounded,
                        title: '光精靈',
                        description: '由 AI「巴力」釋放的微光生命，陪伴倖存者重建連結。',
                      ),
                      _Divider(),
                      _InfoRow(
                        icon: Icons.satellite_alt_rounded,
                        title: '蒼穹空間站',
                        description: '在任何地方都能將意識上傳到地球之上的「蒼穹」，體驗空間站獨有的功能。',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const _SectionTitle(code: 'SYSTEM', title: '系統資訊'),
                const SizedBox(height: 10),
                _TerminalTile(
                  command: 'VER',
                  icon: Icons.memory_rounded,
                  title: '目前版本',
                  trailingText: appVersion,
                ),
                const SizedBox(height: 10),
                _TerminalTile(
                  command: 'LAW',
                  icon: Icons.gavel_rounded,
                  title: '服務條款與隱私權政策',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TermsPrivacyPage(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                _TerminalTile(
                  command: 'MAIL',
                  icon: Icons.mail_outline_rounded,
                  title: '聯絡我們',
                  trailingText: AppData.email,
                ),
                const SizedBox(height: 24),
                const _Footer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NearLogo extends StatelessWidget {
  const _NearLogo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 82,
      height: 82,
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(0.10),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.7)),
        boxShadow: [
          BoxShadow(
            color: AppColors.glowShadow,
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: const Icon(
        Icons.radar_rounded,
        size: 45,
        color: AppColors.primaryBlue,
      ),
    );
  }
}

class _ValueGrid extends StatelessWidget {
  const _ValueGrid();

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.shield_outlined, '安全', '保護位置與社交邊界'),
      (Icons.favorite_border_rounded, '溫度', '讓互動保有溫暖'),
      (Icons.blur_on_rounded, '低壓力', '不要求立即回覆或靠近'),
      (Icons.public_rounded, '真實連結', '線上互動連結生活場域'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: items.map((item) {
            return SizedBox(
              width: width,
              child: _HudPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(item.$1, color: AppColors.primaryBlue, size: 24),
                    const SizedBox(height: 10),
                    Text(
                      item.$2,
                      style: const TextStyle(
                        color: AppColors.titleText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.$3,
                      style: const TextStyle(
                        color: AppColors.bodyText,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _InfoRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.primaryBlue, size: 23),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: const TextStyle(
                  color: AppColors.bodyText,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TerminalTile extends StatelessWidget {
  final String command;
  final IconData icon;
  final String title;
  final String? trailingText;
  final VoidCallback? onTap;

  const _TerminalTile({
    required this.command,
    required this.icon,
    required this.title,
    this.trailingText,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.primaryBlue.withOpacity(0.55)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppColors.primaryBlue.withOpacity(0.5),
                  ),
                ),
                child: Text(
                  command,
                  style: const TextStyle(
                    color: AppColors.primaryBlue,
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Icon(icon, color: AppColors.primaryBlue, size: 21),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailingText != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 18,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        trailingText!,
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: AppColors.bodyText,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.primaryBlue.withOpacity(0.7),
                ),
            ],
          ),
        ),
      ),
    );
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

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Divider(height: 1, color: AppColors.bodyText.withOpacity(0.18)),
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

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Icon(Icons.auto_awesome_rounded, color: AppColors.primaryBlue),
        SizedBox(height: 8),
        Text(
          '感謝你成為這片廢土中的一道微光',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.bodyText, fontSize: 12),
        ),
        SizedBox(height: 4),
        Text(
          '© 2026 Near',
          style: TextStyle(
            color: AppColors.bodyText,
            fontFamily: 'monospace',
            fontSize: 10,
            letterSpacing: 1.2,
          ),
        ),
      ],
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
