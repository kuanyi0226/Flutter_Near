import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import './materials/app_colors.dart';
import 'firebase_options.dart';
import './screens/auth_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 1. Initialize Firebase (Ensure you have run flutterfire configure)
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  runApp(const NearApp());
}

class NearApp extends StatelessWidget {
  const NearApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'near',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: AppColors.backgroundIvory,
        primaryColor: AppColors.primaryBlue,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.backgroundIvory,
          elevation: 0,
          iconTheme: IconThemeData(color: AppColors.textTitle),
          titleTextStyle: TextStyle(
            color: AppColors.textTitle,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        fontFamily: 'Roboto', // Replace with your preferred font
      ),
      home: const AuthPage(),
    );
  }
}