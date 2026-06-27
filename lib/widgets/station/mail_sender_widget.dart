// lib/widgets/mail_sender_widget.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/mail_service.dart';
import '../../materials/app_data.dart';

class MailSenderWidget extends StatefulWidget {
  const MailSenderWidget({super.key});

  @override
  State<MailSenderWidget> createState() => _MailSenderWidgetState();
}

class _MailSenderWidgetState extends State<MailSenderWidget> {
  int _currentStep = 0; // 0: 選紙, 1: 尋呼, 2: 撰寫
  bool _isLoading = false;

  // 郵件設定資料
  String _selectedEnvelope = 'basic';
  int _mailCost = 1;

  // 呼號鎖定資料
  final TextEditingController _targetNameCtrl = TextEditingController();
  final List<int> _frequencyCode = [0, 0, 0, 0];
  String? _targetUid;

  // 撰寫資料
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _contentCtrl = TextEditingController();

  @override
  void dispose() {
    _targetNameCtrl.dispose();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  void _showMessage(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade800 : Colors.brown.shade700,
      ),
    );
  }

  // ==========================================
  // 動作處理 (無修改)
  // ==========================================

  Future<void> _verifyCallSign() async {
    final name = _targetNameCtrl.text.trim();
    if (name.isEmpty) {
      _showMessage('請輸入目標倖存者的名稱', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    final codeStr = _frequencyCode.join('');
    final uid = await MailService.verifyCallSign(name, codeStr);

    setState(() => _isLoading = false);

    if (uid != null) {
      if (uid == AppData.stationUser?.uid) {
        _showMessage('無線電發生回授，你不能呼叫自己。', isError: true);
        return;
      }
      setState(() {
        _targetUid = uid;
        _currentStep = 2; // 鎖定成功，進入撰寫
      });
    } else {
      _showMessage('只有無盡的雜音... 查無此波段。', isError: true);
    }
  }

  Future<void> _sendMail() async {
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();

    if (title.isEmpty || content.isEmpty) {
      _showMessage('訊號內容不可為空', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      await MailService.sendPrivateMail(
        targetUserId: _targetUid!,
        title: title,
        content: content,
        cost: _mailCost,
        envelopeType: _selectedEnvelope,
      );

      // 🌟 讀取扣款後的最新餘額
      final remainingCoin = AppData.stationUser?.coin ?? 0;

      // 🌟 顯示包含餘額的成功訊息
      _showMessage('訊號已發射，信件投遞成功！(剩餘站緣幣: $remainingCoin)');

      if (mounted) {
        setState(() {
          _isLoading = false;
          _titleCtrl.clear(); // 清空主旨
          _contentCtrl.clear(); // 清空內文
          _currentStep = 0; // 🌟 寄件成功後，退回選擇訊號紙的第一頁
        });
      }
    } catch (e) {
      _showMessage(e.toString().replaceAll('Exception: ', ''), isError: true);
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ==========================================
  // 🌟 升級版 UI 渲染區塊 (廢土重機具風格)
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: BoxDecoration(
        // 🌟 模擬重金屬機殼的漸層
        gradient: const LinearGradient(
          colors: [Color(0xFF3E2D27), Color(0xFF1E1411), Color(0xFF0F0A08)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Colors.white12, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 20)],
      ),
      child: Column(
        children: [
          // 🌟 儀器頂部：散熱孔與機殼把手
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              5,
              (index) => Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: 12,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(color: Colors.white24, width: 0.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 🌟 儀表板表頭
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.black45,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    // 運作指示燈
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _isLoading ? Colors.amber : Colors.greenAccent,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _isLoading
                                ? Colors.amber
                                : Colors.greenAccent,
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      '荒野通訊局',
                      style: TextStyle(
                        color: Colors.amber,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
                if (_currentStep > 0 && !_isLoading)
                  InkWell(
                    onTap: () => setState(() => _currentStep--),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.red.shade900,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: const Icon(
                        Icons.arrow_back,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(color: Colors.black, height: 1, thickness: 2),
          const Divider(color: Colors.white12, height: 1, thickness: 1),

          // 🌟 主內容區塊
          Expanded(
            child: Stack(
              children: [
                // 背景紋理 (軍事網格)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.05,
                    child: CustomPaint(painter: _GridPainter()),
                  ),
                ),

                if (_currentStep == 0) _buildStep1EnvelopeShop(),
                if (_currentStep == 1) _buildStep2RadioTuning(),
                if (_currentStep == 2) _buildStep3Compose(),

                // 🌟 載入遮罩 (CRT 閃爍效果)
                if (_isLoading)
                  Container(
                    color: Colors.black.withValues(alpha: 0.8),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(
                            color: Colors.cyanAccent,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '傳送中...',
                            style: TextStyle(
                              color: Colors.cyanAccent.withValues(alpha: 0.8),
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              letterSpacing: 4,
                            ),
                          ),
                        ],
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

  // ------------------------------------------
  // 階段 1：購買訊號紙 (金屬卡槽風格)
  // ------------------------------------------
  Widget _buildStep1EnvelopeShop() {
    final coin = AppData.stationUser?.coin ?? 0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '選擇通訊載體',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontFamily: 'monospace',
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black,
                border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '目前站緣幣: $coin',
                style: const TextStyle(
                  color: Colors.amber,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _buildEnvelopeCard(
          title: '基礎訊號紙',
          desc: '標準的廢土通訊用低光紙張。',
          price: 1,
          icon: Icons.mail_outline,
          color: Colors.white70,
          onTap: () {
            _selectedEnvelope = 'basic';
            _mailCost = 1;
            setState(() => _currentStep = 1);
          },
        ),
        const SizedBox(height: 16),
        _buildEnvelopeCard(
          title: '粉紅愛心特製紙',
          desc: '散發微弱香氣的舊時代遺物。',
          price: 2,
          icon: Icons.favorite_border,
          color: Colors.pinkAccent,
          onTap: () {
            _selectedEnvelope = 'pinkHeart';
            _mailCost = 2;
            setState(() => _currentStep = 1);
          },
        ),
      ],
    );
  }

  Widget _buildEnvelopeCard({
    required String title,
    required String desc,
    required int price,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 2),
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
        ),
        child: Row(
          children: [
            // 偽裝的螺絲
            const Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(Icons.add_circle, size: 8, color: Colors.white24),
                SizedBox(height: 30),
                Icon(Icons.add_circle, size: 8, color: Colors.white24),
              ],
            ),
            const SizedBox(width: 16),
            Icon(icon, size: 40, color: color),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: color,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
            // 數位價格標籤
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black,
                border: Border.all(color: Colors.red.shade900),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.monetization_on,
                    color: Colors.amber,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$price',
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      fontSize: 16,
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

  // ------------------------------------------
  // 階段 2：調頻鎖定 (逼真軍用電台)
  // ------------------------------------------
  Widget _buildStep2RadioTuning() {
    // 🌟 偵測鍵盤狀態以動態調整間距
    final bool isKeyboardUp = MediaQuery.of(context).viewInsets.bottom > 0;

    // 🌟 修改：將 Padding 替換為 SingleChildScrollView，解決鍵盤彈出時的溢出問題
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text(
            '請輸入目標呼號',
            style: TextStyle(
              color: Colors.cyanAccent,
              fontSize: 14,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
              letterSpacing: 2,
            ),
          ),

          // 🌟 修改：動態縮減間距
          SizedBox(height: isKeyboardUp ? 12 : 20),

          // 終端機 LCD 螢幕 (輸入名稱)
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0A140A), // 深墨綠
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Colors.greenAccent.withValues(alpha: 0.5),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.greenAccent.withValues(alpha: 0.1),
                  blurRadius: 10,
                ),
              ],
            ),
            child: TextField(
              controller: _targetNameCtrl,
              style: const TextStyle(
                color: Colors.greenAccent,
                fontSize: 20,
                letterSpacing: 4,
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                hintText: '輸入收件人名稱',
                hintStyle: TextStyle(color: Color(0xFF1E3A1E)), // 暗綠色提示
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),

          // 🌟 修改：動態縮減間距
          SizedBox(height: isKeyboardUp ? 20 : 30),

          // 實體齒輪撥盤模組
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white24, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black87,
                  blurRadius: 15,
                  spreadRadius: 5,
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 撥盤本體
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.settings_input_antenna,
                      color: Colors.orangeAccent,
                      size: 28,
                    ),
                    const SizedBox(width: 16),
                    ...List.generate(4, (index) => _buildNumberDial(index)),
                  ],
                ),
                // 裝飾用面板螺絲
                const Positioned(
                  top: -15,
                  left: 5,
                  child: Icon(Icons.circle, size: 6, color: Colors.white24),
                ),
                const Positioned(
                  top: -15,
                  right: 5,
                  child: Icon(Icons.circle, size: 6, color: Colors.white24),
                ),
                const Positioned(
                  bottom: -15,
                  left: 5,
                  child: Icon(Icons.circle, size: 6, color: Colors.white24),
                ),
                const Positioned(
                  bottom: -15,
                  right: 5,
                  child: Icon(Icons.circle, size: 6, color: Colors.white24),
                ),
              ],
            ),
          ),

          // 🌟 修改：拔除 Spacer()！改用動態 SizedBox 推開距離
          SizedBox(height: isKeyboardUp ? 24 : 40),

          // 工業級發射按鈕
          SizedBox(
            width: double.infinity,
            height: isKeyboardUp ? 48 : 56, // 🌟 鍵盤彈出時按鈕稍微變矮一點點
            child: ElevatedButton.icon(
              onPressed: _verifyCallSign,
              icon: const Icon(Icons.radar, color: Colors.white),
              label: const Text(
                '發射探測訊號',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                  fontFamily: 'monospace',
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.cyan.shade900,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: const BorderSide(color: Colors.cyanAccent, width: 2),
                ),
                elevation: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNumberDial(int index) {
    return Container(
      width: 48,
      height: 120,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF000000),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white12),
      ),
      child: ListWheelScrollView.useDelegate(
        itemExtent: 45,
        physics: const FixedExtentScrollPhysics(),
        perspective: 0.005,
        squeeze: 1.1,
        overAndUnderCenterOpacity: 0.2,
        onSelectedItemChanged: (val) {
          HapticFeedback.heavyImpact(); // 🌟 加重物理回饋感
          _frequencyCode[index] = val % 10;
        },
        childDelegate: ListWheelChildLoopingListDelegate(
          children: List.generate(10, (i) {
            return Center(
              child: Text(
                i.toString(),
                style: const TextStyle(
                  fontSize: 32,
                  color: Colors.amber, // 復古琥珀色文字
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  shadows: [Shadow(color: Colors.orange, blurRadius: 10)],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  // ------------------------------------------
  // 階段 3：撰寫與投遞 (綠色終端機畫布)
  // ------------------------------------------
  Widget _buildStep3Compose() {
    final bool isKeyboardUp = MediaQuery.of(context).viewInsets.bottom > 0;

    // 🌟 學習幻象字條：將外層改為 SingleChildScrollView，讓畫面可以自由滾動不受壓迫
    return SingleChildScrollView(
      padding: EdgeInsets.all(isKeyboardUp ? 12.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.greenAccent.withValues(alpha: 0.1),
              border: Border.all(color: Colors.greenAccent),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.lock_outline,
                  color: Colors.greenAccent,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  '已鎖定目標: ${_targetNameCtrl.text}',
                  style: const TextStyle(
                    color: Colors.greenAccent,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: isKeyboardUp ? 8 : 20),

          // 🌟 終端機文字編輯區
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0A140A), // 深綠螢幕背景
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Colors.greenAccent.withValues(alpha: 0.3),
                width: 2,
              ),
              boxShadow: const [
                BoxShadow(color: Colors.black87, blurRadius: 10),
              ],
            ),
            child: Column(
              children: [
                TextField(
                  controller: _titleCtrl,
                  maxLength: 20,
                  style: const TextStyle(
                    color: Colors.greenAccent,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    fontFamily: 'monospace',
                  ),
                  decoration: const InputDecoration(
                    hintText: '訊號主旨...',
                    hintStyle: TextStyle(color: Color(0xFF1E3A1E)),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.greenAccent),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white),
                    ),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),

                // 🌟 學習幻象字條：拔除 Expanded 與 expands:true，改用 minLines 控制基本高度
                TextField(
                  controller: _contentCtrl,
                  style: const TextStyle(
                    color: Colors.greenAccent,
                    height: 1.6,
                    fontFamily: 'monospace',
                  ),
                  minLines: 6, // 給予一個舒適的初始行數高度
                  maxLines: null, // 允許無限往下長
                  keyboardType: TextInputType.multiline, // 啟用多行模式
                  decoration: const InputDecoration(
                    hintText: '撰寫你要傳遞的內容...',
                    hintStyle: TextStyle(color: Color(0xFF1E3A1E)),
                    border: InputBorder.none,
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: isKeyboardUp ? 8 : 20),

          // 重工業警告發送按鈕
          SizedBox(
            width: double.infinity,
            height: isKeyboardUp ? 48 : 56,
            child: ElevatedButton.icon(
              onPressed: _sendMail,
              icon: const Icon(Icons.send, color: Colors.black),
              label: Text(
                '消耗 $_mailCost 枚站緣幣投遞',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                  color: Colors.black,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _selectedEnvelope == 'pinkHeart'
                    ? Colors.pinkAccent
                    : Colors.amber,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                elevation: 8,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// 🌟 背景輔助裝飾：軍事網格畫筆
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.0;

    const double spacing = 30.0;

    for (double i = 0; i < size.width; i += spacing) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double i = 0; i < size.height; i += spacing) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
