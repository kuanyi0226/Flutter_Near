// lib/screens/register_page.dart
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../widgets/my_text.dart';
import '../../services/auth_service.dart';
import 'init_page.dart';
import '../drawer/terms_privacy_page.dart';

class RegisterPage extends StatefulWidget {
  final VoidCallback onTapToggle; // 切換回登入頁

  const RegisterPage({super.key, required this.onTapToggle});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _nameC = TextEditingController();
  final _emailC = TextEditingController();
  final _passwordC = TextEditingController();
  final _confirmPasswordC = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _nameC.dispose();
    _emailC.dispose();
    _passwordC.dispose();
    _confirmPasswordC.dispose();
    super.dispose();
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _handleRegister() async {
    final name = _nameC.text.trim();
    final email = _emailC.text.trim();
    final password = _passwordC.text.trim();
    final confirm = _confirmPasswordC.text.trim();

    if (name.isEmpty || email.isEmpty || password.isEmpty || confirm.isEmpty) {
      _showError('請完整填寫所有欄位');
      return;
    }
    if (password.length < 6) {
      _showError('密碼請至少 6 碼');
      return;
    }
    if (password != confirm) {
      _showError('兩次輸入的密碼不一致');
      return;
    }

    setState(() => _loading = true);
    try {
      await AuthService.signUpWithEmail(
        email: email,
        password: password,
        userName: name,
      );

      if (!mounted) return;
      final showTutorial = AuthService.consumeNewUserTutorialFlag();

      await precacheImage(
        const AssetImage(InitPage.backgroundAsset),
        context,
      );

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => InitPage(showTutorial: showTutorial),
        ),
        (route) => false,
      );
    } catch (e) {
      _showError('註冊失敗：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    // 💡 建立符合設計規範的統一輸入框樣式
    InputDecoration _buildInputDecoration(String labelText) {
      return InputDecoration(
        labelText: labelText,
        labelStyle: const TextStyle(color: AppColors.bodyText),
        floatingLabelStyle: const TextStyle(color: AppColors.primaryBlue),
        filled: true,
        fillColor: AppColors.cardBackground, // 💡 使用卡片背景色作為填充
        counterStyle: const TextStyle(color: AppColors.bodyText),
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
      resizeToAvoidBottomInset: true, // 保持原有邏輯：讓 Scaffold 幫你騰出鍵盤空間
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                24,
                24,
                24,
                24 + bottomInset,
              ), // 💡 修改為規範的 24 邊距
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 💡 優雅的文字包裝
                    MyText.heroTitle('建立你的Near身份'),
                    const SizedBox(height: 10),
                    const Text(
                      '若您有個資疑慮，也可以使用假的密碼註冊哦！',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.bodyText,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 32),

                    TextField(
                      controller: _nameC,
                      maxLength: 10,
                      style: const TextStyle(color: AppColors.titleText),
                      decoration: _buildInputDecoration('暱稱'),
                    ),
                    const SizedBox(height: 16), // 💡 採用設計規範中的元件間距 (16.0)
                    TextField(
                      controller: _emailC,
                      keyboardType: TextInputType.emailAddress,
                      style: const TextStyle(color: AppColors.titleText),
                      decoration: _buildInputDecoration('Email'),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _passwordC,
                      obscureText: true,
                      style: const TextStyle(color: AppColors.titleText),
                      decoration: _buildInputDecoration('密碼'),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _confirmPasswordC,
                      obscureText: true,
                      style: const TextStyle(color: AppColors.titleText),
                      decoration: _buildInputDecoration('確認密碼'),
                    ),

                    const SizedBox(height: 32),

                    // 💡 按鈕區塊加上科技藍微光 (Glow Shadow)
                    Container(
                      width: double.infinity,
                      height: 56,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16.0),
                        boxShadow: _loading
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
                        onPressed: _loading ? null : _handleRegister,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor:
                              AppColors.backgroundDark, // 💡 高對比反白文字
                          disabledBackgroundColor: AppColors.primaryBlue
                              .withOpacity(0.3),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16.0),
                          ),
                        ),
                        child: _loading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    AppColors.primaryBlue,
                                  ), // 💡 與背景完美契合
                                ),
                              )
                            : const Text(
                                '完成註冊',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 24), // ⬅️ 保持原有元件結構

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          '已經有帳號了？',
                          style: TextStyle(
                            color: AppColors.bodyText,
                            fontSize: 15,
                          ),
                        ),
                        TextButton(
                          onPressed: _loading ? null : widget.onTapToggle,
                          style: TextButton.styleFrom(
                            foregroundColor:
                                AppColors.accentPink, // 💡 採用溫馨粉橘色作為切換連結
                            textStyle: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: const Text('返回登入'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),

                    Center(
                      child: TextButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const TermsPrivacyPage(),
                            ),
                          );
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.bodyText,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            decoration: TextDecoration.underline,
                            decorationThickness: 1,
                          ),
                        ),
                        child: const Text(
                          '服務條款與隱私權政策',
                          style: TextStyle(
                            color: AppColors.bodyText,
                            decoration: TextDecoration.underline,
                            decorationColor: AppColors.bodyText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
