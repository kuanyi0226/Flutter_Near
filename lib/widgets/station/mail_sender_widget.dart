// lib/widgets/mail_sender_widget.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../../services/mail_service.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';
import '../../screens/drawer/contacts_page.dart';
import '../../services/contact_service.dart';
import '../../services/station_service.dart';

class MailSenderWidget extends StatefulWidget {
  /// 目前所在站點 ID，用來讀取 stations/{stationId}/laws/stamp。
  final String stationId;
  final String stationNameZh;
  final String stationNameEn;

  const MailSenderWidget({
    super.key,
    required this.stationId,
    this.stationNameZh = '',
    this.stationNameEn = '',
  });

  @override
  State<MailSenderWidget> createState() => _MailSenderWidgetState();
}

class _MailSenderWidgetState extends State<MailSenderWidget> {
  static const int _maximumCollectedStamps = 100;

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Map<String, Future<String>> _stampUrlCache = {};
  final Map<String, int> _envelopeInventory = {};

  int _currentStep = 0; // 0: 選紙, 1: 尋呼, 2: 撰寫
  bool _isLoading = false;
  bool _isLoadingEnvelopeInventory = true;
  String? _envelopeInventoryError;

  // 郵件設定資料
  String _selectedEnvelope = 'basic';
  String _selectedEnvelopeItemId = MailService.plainEnvelopeItemId;

  // 呼號鎖定資料
  final TextEditingController _targetNameCtrl = TextEditingController();
  final List<int> _frequencyCode = [0, 0, 0, 0];
  final List<FixedExtentScrollController> _frequencyControllers =
      List<FixedExtentScrollController>.generate(
        4,
        (_) => FixedExtentScrollController(),
      );
  String? _targetUid;

  // 撰寫資料
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _contentCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadEnvelopeInventory();
  }

  @override
  void dispose() {
    _targetNameCtrl.dispose();
    for (final controller in _frequencyControllers) {
      controller.dispose();
    }
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEnvelopeInventory() async {
    if (mounted) {
      setState(() {
        _isLoadingEnvelopeInventory = true;
        _envelopeInventoryError = null;
      });
    }

    try {
      final inventory = await MailService.loadEnvelopeInventory();
      if (!mounted) return;
      setState(() {
        _envelopeInventory
          ..clear()
          ..addAll(inventory);
        _isLoadingEnvelopeInventory = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingEnvelopeInventory = false;
        _envelopeInventoryError = error.toString().replaceFirst(
          'Exception: ',
          '',
        );
      });
    }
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

  Future<void> _selectContact() async {
    FocusScope.of(context).unfocus();
    final contact = await Navigator.of(context).push<ContactEntry>(
      MaterialPageRoute<ContactEntry>(
        builder: (_) => const ContactsPage(selectionMode: true),
      ),
    );
    if (!mounted || contact == null) return;
    if (!RegExp(r'^\d{4}$').hasMatch(contact.callSign)) {
      _showMessage('這位聯絡人的呼號不是 4 位數字，無法自動填入', isError: true);
      return;
    }

    final digits = contact.callSign
        .split('')
        .map(int.parse)
        .toList(growable: false);
    setState(() {
      _targetNameCtrl.text = contact.nickname;
      _targetUid = null;
      for (var index = 0; index < _frequencyCode.length; index += 1) {
        _frequencyCode[index] = digits[index];
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (var index = 0; index < _frequencyControllers.length; index += 1) {
        final controller = _frequencyControllers[index];
        if (controller.hasClients) controller.jumpToItem(digits[index]);
      }
    });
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
      final remainingEnvelopeCount = await MailService.sendPrivateMail(
        targetUserId: _targetUid!,
        stationId: widget.stationId,
        stationNameZh: widget.stationNameZh,
        stationNameEn: widget.stationNameEn,
        title: title,
        content: content,
        envelopeItemId: _selectedEnvelopeItemId,
        envelopeType: _selectedEnvelope,
      );

      final envelope = InventoryDictionary.get(_selectedEnvelopeItemId);
      _showMessage('訊號已發射，已消耗 1 個${envelope.nameZh}');

      if (mounted) {
        setState(() {
          _envelopeInventory[_selectedEnvelopeItemId] = remainingEnvelopeCount;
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

  Future<void> _showCurrentStationStamp() async {
    final dialogContext = context;
    final messenger = ScaffoldMessenger.of(context);

    showDialog<void>(
      context: dialogContext,
      builder: (_) => _CurrentStationStampDialog(
        stationId: widget.stationId,
        database: _db,
        urlCache: _stampUrlCache,
        maximumCollectedStamps: _maximumCollectedStamps,
        messenger: messenger,
      ),
    );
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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isLoading ? null : _showCurrentStationStamp,
                      icon: const Icon(Icons.approval_rounded, size: 17),
                      label: const Text('紀念章'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.amber,
                        side: BorderSide(
                          color: Colors.amber.withValues(alpha: 0.65),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 7,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (_currentStep > 0 && !_isLoading) ...[
                      const SizedBox(width: 7),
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
                  ],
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
    final plainEnvelope = InventoryDictionary.get(
      MailService.plainEnvelopeItemId,
    );
    final heartEnvelope = InventoryDictionary.get(
      MailService.heartEnvelopeItemId,
    );

    if (_isLoadingEnvelopeInventory) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.amber),
            SizedBox(height: 14),
            Text('正在確認通訊載體庫存...', style: TextStyle(color: Colors.white60)),
          ],
        ),
      );
    }

    if (_envelopeInventoryError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.signal_wifi_connected_no_internet_4_rounded,
                color: Colors.white54,
                size: 42,
              ),
              const SizedBox(height: 12),
              Text(
                _envelopeInventoryError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: _loadEnvelopeInventory,
                child: const Text('重新確認'),
              ),
            ],
          ),
        ),
      );
    }

    final plainCount = _envelopeInventory[MailService.plainEnvelopeItemId] ?? 0;
    final heartCount = _envelopeInventory[MailService.heartEnvelopeItemId] ?? 0;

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
            const Text(
              '從背包消耗 1 個',
              style: TextStyle(
                color: Colors.amber,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
                fontSize: 11,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _buildEnvelopeCard(
          item: plainEnvelope,
          icon: Icons.mail_outline,
          color: Colors.white70,
          ownedCount: plainCount,
          onTap: plainCount <= 0
              ? null
              : () {
                  _selectedEnvelope = 'basic';
                  _selectedEnvelopeItemId = plainEnvelope.id;
                  setState(() => _currentStep = 1);
                },
        ),
        const SizedBox(height: 16),
        _buildEnvelopeCard(
          item: heartEnvelope,
          icon: Icons.favorite_border,
          color: Colors.pinkAccent,
          ownedCount: heartCount,
          onTap: heartCount <= 0
              ? null
              : () {
                  _selectedEnvelope = 'pinkHeart';
                  _selectedEnvelopeItemId = heartEnvelope.id;
                  setState(() => _currentStep = 1);
                },
        ),
        if (plainCount <= 0 && heartCount <= 0) ...[
          const SizedBox(height: 20),
          const Text(
            '背包中沒有可用信封',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.amber, height: 1.5),
          ),
        ],
      ],
    );
  }

  Widget _buildEnvelopeCard({
    required InventoryItemDef item,
    required IconData icon,
    required Color color,
    required int ownedCount,
    required VoidCallback? onTap,
  }) {
    final isAvailable = ownedCount > 0;
    return Opacity(
      opacity: isAvailable ? 1 : 0.48,
      child: InkWell(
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
              SizedBox(
                width: 44,
                height: 44,
                child: item.imagePath.isEmpty
                    ? Icon(icon, size: 40, color: color)
                    : Image.asset(
                        item.imagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            Icon(icon, size: 40, color: color),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.nameZh,
                      style: TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
              // 背包消耗標籤
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black,
                  border: Border.all(color: Colors.red.shade900),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.inventory_2_outlined,
                      color: Colors.amber,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isAvailable ? '庫存 $ownedCount' : '無庫存',
                      style: TextStyle(
                        color: isAvailable ? Colors.amber : Colors.redAccent,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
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

          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _selectContact,
            icon: const Icon(Icons.contacts_rounded, size: 18),
            label: const Text('從通訊錄自動填入'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.cyanAccent,
              side: BorderSide(
                color: Colors.cyanAccent.withValues(alpha: 0.55),
              ),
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
        controller: _frequencyControllers[index],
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
                '消耗 1 個${InventoryDictionary.get(_selectedEnvelopeItemId).nameZh}投遞',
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

class _StampDialogData {
  final Map<String, dynamic>? stampData;
  final int stampCount;

  const _StampDialogData({required this.stampData, required this.stampCount});
}

class _CurrentStationStampDialog extends StatefulWidget {
  final String stationId;
  final FirebaseFirestore database;
  final Map<String, Future<String>> urlCache;
  final int maximumCollectedStamps;
  final ScaffoldMessengerState messenger;

  const _CurrentStationStampDialog({
    required this.stationId,
    required this.database,
    required this.urlCache,
    required this.maximumCollectedStamps,
    required this.messenger,
  });

  @override
  State<_CurrentStationStampDialog> createState() =>
      _CurrentStationStampDialogState();
}

class _CurrentStationStampDialogState
    extends State<_CurrentStationStampDialog> {
  late final Future<_StampDialogData> _dialogDataFuture;

  bool _isCollecting = false;
  int _cachedStampCount = 0;
  final Set<String> _cachedStampKeys = <String>{};

  @override
  void initState() {
    super.initState();
    _dialogDataFuture = _loadDialogDataOnce();
  }

  /// 開啟紀念章視窗時一次讀完：
  /// 1. 目前站點印章
  /// 2. 使用者紀念章冊摘要
  ///
  /// 後續重複點擊同一枚印章，會先由本地快取擋下，不再產生 Firebase read。
  Future<_StampDialogData> _loadDialogDataOnce() async {
    final uid = AppData.stationUser?.uid;

    final stampRef = widget.database
        .collection('stations')
        .doc(widget.stationId)
        .collection('laws')
        .doc('stamp');

    final historyRef = uid == null
        ? null
        : widget.database
              .collection('users')
              .doc(uid)
              .collection('history')
              .doc('stamp_history');

    final results = await Future.wait<DocumentSnapshot<Map<String, dynamic>>?>([
      stampRef.get(),
      historyRef?.get() ??
          Future<DocumentSnapshot<Map<String, dynamic>>?>.value(null),
    ]);

    final stampSnapshot = results[0];
    final historySnapshot = results[1];

    Map<String, dynamic>? stampData;
    if (stampSnapshot != null &&
        stampSnapshot.exists &&
        stampSnapshot.data() != null) {
      stampData = Map<String, dynamic>.from(stampSnapshot.data()!);

      await StationService.ensureLoaded();
      final station = StationService.getStationById(widget.stationId);
      final localName = station?.nameZh.trim() ?? '';

      stampData['stationNameZh'] =
          (stampData['stationNameZh'] as String?)?.trim().isNotEmpty == true
          ? stampData['stationNameZh']
          : localName.isNotEmpty
          ? localName
          : widget.stationId;
    }

    final historyRaw =
        historySnapshot?.data()?['stamps'] as List? ?? const <dynamic>[];

    final history = historyRaw
        .whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value))
        .take(widget.maximumCollectedStamps)
        .toList();

    _cachedStampCount = history.length;
    _cachedStampKeys
      ..clear()
      ..addAll(
        history.map(_stampIdentityFromHistory).where((key) => key.isNotEmpty),
      );

    return _StampDialogData(
      stampData: stampData,
      stampCount: _cachedStampCount,
    );
  }

  Future<String> _downloadUrl(String path) {
    return widget.urlCache.putIfAbsent(
      path,
      () => FirebaseStorage.instance.ref(path).getDownloadURL(),
    );
  }

  String _stampIdentityFromCurrent(Map<String, dynamic> stampData) {
    final proposalId = stampData['sourceProposalId'] as String?;
    if (proposalId != null && proposalId.isNotEmpty) {
      return 'proposal:$proposalId';
    }

    final imagePath = stampData['imagePath'] as String? ?? '';
    return imagePath.isEmpty ? '' : 'image:$imagePath';
  }

  String _stampIdentityFromHistory(Map<String, dynamic> stampData) {
    final stampKey = stampData['stampKey'] as String?;
    if (stampKey != null && stampKey.isNotEmpty) return stampKey;

    final proposalId = stampData['sourceProposalId'] as String?;
    if (proposalId != null && proposalId.isNotEmpty) {
      return 'proposal:$proposalId';
    }

    final imagePath = stampData['imagePath'] as String? ?? '';
    return imagePath.isEmpty ? '' : 'image:$imagePath';
  }

  String _todayStampDate() {
    final now = DateTime.now();
    return '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _collectStamp(Map<String, dynamic> stampData) async {
    final user = AppData.stationUser;
    if (user == null || _isCollecting) return;

    final imagePath = stampData['imagePath'] as String? ?? '';
    final stationName =
        stampData['stationNameZh'] as String? ?? widget.stationId;
    final sourceProposalId = stampData['sourceProposalId'] as String? ?? '';
    final stampKey = _stampIdentityFromCurrent(stampData);

    if (imagePath.isEmpty || stampKey.isEmpty) {
      _showMessage('目前站點的紀念章圖片尚未完成。', isError: true);
      return;
    }

    // 先使用開啟視窗時取得的本地摘要阻擋，避免章冊已滿或重複狂按時
    // 每次都進入 Firestore Transaction。
    if (_cachedStampCount >= widget.maximumCollectedStamps) {
      _showMessage('紀念印章冊已滿', isError: true);
      return;
    }

    // 同一站點可以收藏不同版本；只阻擋「完全相同的印章版本」。
    if (_cachedStampKeys.contains(stampKey)) {
      _showMessage('這個樣式的紀念章已經收藏過了。', isError: true);
      return;
    }

    setState(() => _isCollecting = true);

    final historyRef = widget.database
        .collection('users')
        .doc(user.uid)
        .collection('history')
        .doc('stamp_history');

    try {
      // Transaction 仍保留，確保多裝置同時蓋章時也不會突破 100 枚。
      // 每次真正新增一個「新樣式」時，只產生 1 read + 1 write。
      await widget.database.runTransaction((transaction) async {
        final snapshot = await transaction.get(historyRef);
        final raw = snapshot.data()?['stamps'] as List? ?? const [];

        final stamps = raw
            .whereType<Map>()
            .map((value) => Map<String, dynamic>.from(value))
            .toList();

        if (stamps.length >= widget.maximumCollectedStamps) {
          throw Exception('紀念印章冊已滿');
        }

        final alreadyCollected = stamps.any(
          (item) => _stampIdentityFromHistory(item) == stampKey,
        );

        if (alreadyCollected) {
          throw Exception('這個樣式的紀念章已經收藏過了。');
        }

        final date = _todayStampDate();
        final stampId =
            '${widget.stationId}_${DateTime.now().microsecondsSinceEpoch}';

        stamps.add({
          'id': stampId,
          'stampKey': stampKey,
          'sourceProposalId': sourceProposalId,
          'stationId': widget.stationId,
          'stationNameZh': stationName,
          'imagePath': imagePath,
          'themeColor': stampData['themeColor'],
          'stampedDate': date,
          'collectedAt': Timestamp.now(),
        });

        transaction.set(historyRef, {
          'stamps': stamps,
          'stampCount': stamps.length,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });

      if (!mounted) return;

      // 成功後同步本地摘要。使用者再次狂按同一顆按鈕時，
      // 不會再次讀寫 Firebase。
      setState(() {
        _cachedStampCount += 1;
        _cachedStampKeys.add(stampKey);
      });

      _showMessage('已將「$stationName」的紀念章蓋入章冊。');
    } catch (error) {
      final message = error.toString().replaceAll('Exception: ', '');

      if (message.contains('紀念印章冊已滿') && mounted) {
        setState(() {
          _cachedStampCount = widget.maximumCollectedStamps;
        });
      }

      _showMessage(message, isError: true);
    } finally {
      if (mounted) setState(() => _isCollecting = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    widget.messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError
              ? Colors.red.shade800
              : Colors.brown.shade700,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF17110E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFD4AF37), width: 2),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: FutureBuilder<_StampDialogData>(
            future: _dialogDataFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 280,
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.amber),
                  ),
                );
              }

              if (snapshot.hasError) {
                return _buildMessageState(
                  icon: Icons.warning_amber_rounded,
                  message: '讀取站點紀念章失敗：${snapshot.error}',
                );
              }

              final dialogData = snapshot.data;
              final stamp = dialogData?.stampData;
              if (stamp == null) {
                return _buildMessageState(
                  icon: Icons.approval_outlined,
                  message: '目前站點尚未制定紀念章。',
                );
              }

              final imagePath = stamp['imagePath'] as String? ?? '';

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.approval_rounded, color: Colors.amber),
                      SizedBox(width: 8),
                      Text(
                        '目前站點紀念章',
                        style: TextStyle(
                          color: Colors.amber,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: 240,
                    height: 240,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7E8),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.red.shade300, width: 2),
                    ),
                    child: imagePath.isEmpty
                        ? const Icon(
                            Icons.broken_image_rounded,
                            color: Colors.redAccent,
                            size: 80,
                          )
                        : FutureBuilder<String>(
                            future: _downloadUrl(imagePath),
                            builder: (context, urlSnapshot) {
                              final url = urlSnapshot.data;
                              if (url == null) {
                                return Center(
                                  child: urlSnapshot.hasError
                                      ? const Icon(
                                          Icons.broken_image_rounded,
                                          color: Colors.redAccent,
                                          size: 72,
                                        )
                                      : const CircularProgressIndicator(
                                          color: Colors.redAccent,
                                        ),
                                );
                              }

                              // 通訊局預覽只顯示印章圖案，不顯示站名與日期。
                              return Image.network(
                                url,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.broken_image_rounded,
                                  color: Colors.redAccent,
                                  size: 72,
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '紀念章冊：$_cachedStampCount / ${widget.maximumCollectedStamps}',
                    style: TextStyle(
                      color: _cachedStampCount >= widget.maximumCollectedStamps
                          ? Colors.redAccent
                          : Colors.white60,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed:
                          _isCollecting ||
                              _cachedStampCount >= widget.maximumCollectedStamps
                          ? null
                          : () => _collectStamp(stamp),
                      icon: _isCollecting
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                color: Colors.black,
                                strokeWidth: 2,
                              ),
                            )
                          : Icon(
                              _cachedStampCount >= widget.maximumCollectedStamps
                                  ? Icons.inventory_2_rounded
                                  : Icons.gesture_rounded,
                            ),
                      label: Text(
                        _cachedStampCount >= widget.maximumCollectedStamps
                            ? '紀念印章冊已滿'
                            : _isCollecting
                            ? '蓋章中...'
                            : '蓋入紀念章冊',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber,
                        foregroundColor: Colors.black,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMessageState({required IconData icon, required String message}) {
    return SizedBox(
      height: 250,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.amber, size: 54),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, height: 1.5),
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
