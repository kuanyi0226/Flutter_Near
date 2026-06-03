// lib/screens/auth_page.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../services/auth_service.dart';
import '../home_page.dart';
import 'login_or_register_page.dart';

class AuthPage extends StatelessWidget {
  const AuthPage({super.key});

  Future<void> _initUserIfNeeded() async {
    // FirebaseAuth 內已經有 user，AppData 還沒有 → 從 Firestore 載一次
    if (FirebaseAuth.instance.currentUser != null &&
        AppData.stationUser == null) {
      await AuthService.loadCurrentUserInfo();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // 連線中 / 初始化中
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: AppColors.backgroundIvory,
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasData) {
          // 已登入 → 確保 AppData.userInfo 有東西
          return FutureBuilder(
            future: _initUserIfNeeded(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Scaffold(
                  backgroundColor: AppColors.backgroundIvory,
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              return const HomePage();
            },
          );
        } else {
          // 尚未登入 → 進入登入 / 註冊流程
          return const LoginOrRegisterPage();
        }
      },
    );
  }
}
