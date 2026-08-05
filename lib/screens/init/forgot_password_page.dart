// lib/screens/forgot_password_page.dart
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../widgets/my_text.dart';
import '../../services/auth_service.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _emailC = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _emailC.dispose();
    super.dispose();
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _handleSendReset() async {
    final email = _emailC.text.trim();
    if (email.isEmpty) {
      _showMessage('請輸入 Email');
      return;
    }

    setState(() => _sending = true);
    try {
      await AuthService.sendPasswordResetEmail(email);
      _showMessage('已寄出重設密碼信，請到信箱查看');
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _showMessage('寄送失敗：$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 💡 建立符合設計規範的統一輸入框樣式
    InputDecoration _buildInputDecoration(String labelText) {
      return InputDecoration(
        labelText: labelText,
        labelStyle: const TextStyle(color: AppColors.bodyText),
        floatingLabelStyle: const TextStyle(color: AppColors.primaryBlue),
        filled: true,
        fillColor: AppColors.cardBackground, // 💡 使用卡片背景色作為填充
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16.0), // 💡 採用溫馨的 16.0 圓角
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16.0),
          borderSide: const BorderSide(color: Colors.transparent),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16.0),
          borderSide: const BorderSide(
            color: AppColors.primaryBlue,
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20.0,
          vertical: 18.0,
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 修改為高質感深色背景
      appBar: AppBar(
        title: const Text(
          '重設密碼',
          style: TextStyle(
            color: AppColors.titleText, // 💡 採用珍珠白標題文字
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: const IconThemeData(
          color: AppColors.titleText,
        ), // 💡 採用珍珠白返回鍵
        backgroundColor: AppColors.backgroundDark, // 💡 修改為高質感深色背景
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 24.0,
            vertical: 20.0,
          ), // 💡 採用設計規範邊距
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MyText.heroTitle('忘記密碼了嗎？'),
              const SizedBox(height: 10),
              const Text(
                '輸入你的 Email，我們會寄一封重設密碼的連結給你。',
                style: TextStyle(
                  fontSize: 15,
                  color: AppColors.bodyText, // 💡 採用內文灰色
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32), // 💡 採用 major sections 寬鬆間距

              TextField(
                controller: _emailC,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(color: AppColors.titleText),
                decoration: _buildInputDecoration('Email'),
              ),
              const SizedBox(height: 24), // 💡 採用大組件間距
              // 💡 按鈕區塊加上科技藍微光 (Glow Shadow)
              Container(
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16.0),
                  boxShadow: _sending
                      ? null
                      : const [
                          BoxShadow(
                            color: AppColors.glowShadow,
                            blurRadius: 16.0,
                            offset: Offset(0, 4),
                          ),
                        ],
                ),
                child: ElevatedButton(
                  onPressed: _sending ? null : _handleSendReset,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: AppColors.backgroundDark, // 💡 高對比反白文字
                    disabledBackgroundColor: AppColors.primaryBlue.withOpacity(
                      0.3,
                    ),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16.0),
                    ),
                  ),
                  child: _sending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              AppColors.primaryBlue,
                            ), // 💡 與背景完美契合
                          ),
                        )
                      : const Text(
                          '寄出重設密碼信',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
