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
    // FirebaseAuth 內已經有 user，AppData 還沒有 → 從 Firestore 載一次[cite: 25]
    if (FirebaseAuth.instance.currentUser != null &&
        AppData.stationUser == null) {
      await AuthService.loadCurrentUserInfo(); //[cite: 25]
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(), //[cite: 25]
      builder: (context, snapshot) {
        // 連線中 / 初始化中[cite: 25]
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor:
                AppColors.backgroundDark, // 💡 修正為高質感深色背景[cite: 23]
            body: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppColors.primaryBlue,
                ), // 💡 統一採用科技藍指示器[cite: 23]
              ),
            ),
          );
        }

        if (snapshot.hasData) {
          // 已登入 → 確保 AppData.userInfo 有東西[cite: 25]
          return FutureBuilder(
            future: _initUserIfNeeded(), //[cite: 25]
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Scaffold(
                  backgroundColor:
                      AppColors.backgroundDark, // 💡 修正為高質感深色背景[cite: 23]
                  body: Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primaryBlue,
                      ), // 💡 統一採用科技藍指示器[cite: 23]
                    ),
                  ),
                );
              }
              return const HomePage(); //[cite: 25]
            },
          );
        } else {
          // 尚未登入 → 進入登入 / 註冊流程[cite: 25]
          return const LoginOrRegisterPage(); //[cite: 25]
        }
      },
    );
  }
}
