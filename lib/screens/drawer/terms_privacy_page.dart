import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';

class TermsPrivacyPage extends StatefulWidget {
  const TermsPrivacyPage({super.key});

  @override
  State<TermsPrivacyPage> createState() => _TermsPrivacyPageState();
}

class _TermsPrivacyPageState extends State<TermsPrivacyPage> {
  int _selectedTab = 0;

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
          '服務條款與隱私權政策',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: _LegalGridBackground()),
          SafeArea(
            top: false,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: _LegalHeader(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
                  child: _LegalTabBar(
                    selectedIndex: _selectedTab,
                    onChanged: (value) {
                      setState(() => _selectedTab = value);
                    },
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _selectedTab == 0
                        ? _LegalDocument(
                            key: ValueKey('terms'),
                            sections: _termsSections,
                          )
                        : _LegalDocument(
                            key: ValueKey('privacy'),
                            sections: _privacySections,
                          ),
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

final _termsSections = <_LegalSectionData>[
  _LegalSectionData(
    '01',
    '條款的適用',
    '當你建立帳號、進入站點或使用 Near 的任何功能，即表示你同意遵守本服務條款。若你不同意其中任何內容，請停止使用 Near。',
  ),
  _LegalSectionData(
    '02',
    '帳號與使用資格',
    '你應提供正確的帳號資料，並妥善保管登入憑證。不得冒用他人身分、轉讓帳號，或利用自動化工具大量建立帳號。未成年使用者應在法定代理人同意與指導下使用本服務。',
  ),
  _LegalSectionData(
    '03',
    '定位與站點功能',
    'Near 會依裝置定位判斷你是否位於站點範圍內。定位資訊可能受到 GPS、網路環境、建築物遮蔽或裝置設定影響，因此無法保證絕對精確。請勿將 Near 當作緊急定位、導航或人身安全的唯一依據。',
  ),
  _LegalSectionData(
    '04',
    '使用者內容',
    '你對自己發布的文字、圖片、投票、作品與其他內容負責。你仍保有原始內容的權利，但同意授權 Near 在提供、維護與改善服務所必要的範圍內，儲存、顯示、傳輸及處理該內容。',
  ),
  _LegalSectionData(
    '05',
    '禁止行為',
    '不得騷擾、威脅、跟蹤、歧視或冒犯他人；不得發布違法、侵權、色情、暴力或惡意內容；不得蒐集他人個資、揭露精確位置、規避封鎖或安全機制；不得攻擊系統、濫用漏洞、操縱投票、交易或遊戲機制。',
  ),
  _LegalSectionData(
    '06',
    '虛擬物品與站緣幣',
    '站緣幣、舊世金與其他虛擬物品僅供 Near 服務內使用，除法律另有規定外，不代表現金、存款或可兌換的財產權。我們得因維護平衡、安全或法規要求調整其取得方式與用途。',
  ),
  _LegalSectionData(
    '07',
    '內容管理與帳號處置',
    '為維護社群安全，我們可以移除違規內容、限制功能、暫停或終止帳號。如情況允許，我們會提供處置理由或申訴方式，但涉及安全調查、他人隱私或法律義務時可能無法完整揭露。',
  ),
  _LegalSectionData(
    '08',
    '服務變更與中斷',
    'Near 仍在持續開發，功能可能新增、調整、暫停或終止。我們會盡力維持服務穩定，但不保證服務永不中斷、無錯誤或所有資料永久保存。',
  ),
  _LegalSectionData(
    '09',
    '責任限制',
    '在法律允許的最大範圍內，Near 不對因網路中斷、定位誤差、使用者行為、第三方服務、資料遺失或無法使用服務所造成的間接或衍生損失負責。',
  ),
  _LegalSectionData(
    '10',
    '條款更新與聯絡',
    '我們可能因功能、法規或營運需要更新本條款，並於 App 內標示更新日期。重大變更會以適當方式通知。若有疑問，請聯絡 ${AppData.email}。',
  ),
];

final _privacySections = <_LegalSectionData>[
  _LegalSectionData(
    '01',
    '我們蒐集的資料',
    '可能包含帳號識別資料、暱稱、頭像、登入資訊、使用紀錄、裝置資訊、你主動發布的內容，以及在你授權後取得的定位資料。實際蒐集項目會依你使用的功能而不同。另外，我門並不會蒐集你的登入密碼，因此你需要妥善保管好自己的密碼，若不慎忘記，請至忘記密碼的頁面重新設置密碼。',
  ),
  _LegalSectionData(
    '02',
    '定位資料',
    'Near 使用定位資料判斷你是否位於站點範圍，以及提供附近站點功能。精確座標只在你的裝置上用來計算與固定站點的距離，不會上傳、顯示給其他使用者或用於自動報到。你每次都必須主動點選站點才會進入。你可以拒絕或在裝置設定中關閉定位權限；其他不需要定位的功能仍可使用。',
  ),
  _LegalSectionData(
    '03',
    '資料使用目的',
    '我們使用資料來建立與管理帳號、提供站點與社交功能、顯示個人化內容、維護安全、處理檢舉、防止濫用、分析服務效能，以及改善 Near。',
  ),
  _LegalSectionData(
    '04',
    '資料分享',
    '我們不會出售你的個人資料。僅會在提供服務所需、取得你的同意、配合法律要求、保障使用者安全時分享必要資料。',
  ),
  _LegalSectionData(
    '05',
    '公開內容與站點互動',
    '你發布於聊天室、幻象字條、站點治理、活動或其他公開區域的內容，可能會被同站或具備相應權限的使用者看見。請勿發布地址、電話、證件、即時行程或其他不希望公開的資訊。',
  ),
  _LegalSectionData(
    '06',
    '資料保存',
    '我們只在提供服務、履行法律義務、處理爭議及維護安全所必要的期間保存資料。不同資料的保存時間可能不同；刪除帳號後，部分備份、交易、安全或法定紀錄可能仍需暫時保留。',
  ),
  _LegalSectionData(
    '07',
    '資料安全',
    '我們採取合理的技術與管理措施保護資料，例如身分驗證、權限控管、存取紀錄。但任何網路服務都無法保證百分之百安全，請同時妥善保護帳號與裝置。',
  ),
  _LegalSectionData(
    '08',
    '你的選擇與權利',
    '你可以修改部分帳號資料、調整定位與通知權限、刪除自己發布的部分內容，並依適用法律請求查詢、更正、下載或刪除個人資料。部分請求可能需要驗證身分。',
  ),
  _LegalSectionData(
    '09',
    '兒童與未成年人',
    'Near 不以明知方式蒐集未達適用法律最低年齡者的個人資料。若你認為未成年人未經適當同意提供資料，請聯絡我們處理。',
  ),
  _LegalSectionData(
    '10',
    '政策更新與聯絡',
    '我們可能因功能、技術或法規變更更新本政策。重大變更會透過 App 或其他適當方式通知。隱私相關問題可聯絡 ${AppData.email}。',
  ),
];

class _LegalHeader extends StatelessWidget {
  const _LegalHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground.withOpacity(0.9),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.38)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.verified_user_outlined,
            color: AppColors.primaryBlue,
            size: 26,
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '使用 Near 前，請閱讀以下內容',
                  style: TextStyle(
                    color: AppColors.titleText,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  '本頁說明使用 Near 的基本規則，以及我們如何處理與保護你的資料。',
                  style: TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'LAST UPDATED  ·  2026/09/16',
                  style: TextStyle(
                    color: AppColors.primaryBlue,
                    fontFamily: 'monospace',
                    fontSize: 9,
                    letterSpacing: 1.1,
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

class _LegalTabBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const _LegalTabBar({required this.selectedIndex, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.42)),
      ),
      child: Row(
        children: [
          _TabButton(
            label: '服務條款',
            code: 'TOS',
            selected: selectedIndex == 0,
            onTap: () => onChanged(0),
          ),
          _TabButton(
            label: '隱私權政策',
            code: 'PRV',
            selected: selectedIndex == 1,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String label;
  final String code;
  final bool selected;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    required this.code,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryBlue.withOpacity(0.14)
                : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: selected ? AppColors.primaryBlue : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                code,
                style: TextStyle(
                  color: selected ? AppColors.primaryBlue : AppColors.bodyText,
                  fontFamily: 'monospace',
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: selected ? AppColors.titleText : AppColors.bodyText,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegalDocument extends StatelessWidget {
  final List<_LegalSectionData> sections;

  const _LegalDocument({super.key, required this.sections});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      itemCount: sections.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == sections.length) return const _LegalFooter();

        final section = sections[index];
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.cardBackground.withOpacity(0.92),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.primaryBlue.withOpacity(0.30)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppColors.primaryBlue.withOpacity(0.5),
                  ),
                ),
                child: Text(
                  section.number,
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.title,
                      style: const TextStyle(
                        color: AppColors.titleText,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      section.body,
                      style: const TextStyle(
                        color: AppColors.bodyText,
                        fontSize: 14,
                        height: 1.65,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LegalFooter extends StatelessWidget {
  const _LegalFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryBlue.withOpacity(0.08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.35)),
      ),
      child: const Column(
        children: [
          Icon(Icons.info_outline_rounded, color: AppColors.primaryBlue),
          SizedBox(height: 8),
          Text(
            '使用 Near，即表示您已同意了 Near 的服務條款及隱私權政策',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.bodyText,
              fontSize: 12,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegalSectionData {
  final String number;
  final String title;
  final String body;

  const _LegalSectionData(this.number, this.title, this.body);
}

class _LegalGridBackground extends StatelessWidget {
  const _LegalGridBackground();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _LegalGridPainter());
  }
}

class _LegalGridPainter extends CustomPainter {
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
