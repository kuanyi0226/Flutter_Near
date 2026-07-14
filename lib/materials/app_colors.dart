import 'package:flutter/material.dart';

/// Central place for app color definitions for Near Appt.
/// Design System: Premium Dark Tech with Warmth
class AppColors {
  // ==========================================
  // 1. 核心背景與表面顏色 (深邃、科技感)
  // ==========================================
  /// 帶有微暖色調的深色背景，取代純黑，提升高級感
  static const Color backgroundDark = Color(0xFF12121A);

  /// 卡片與表面材質顏色，比背景稍微亮一點以凸顯層次
  static const Color cardBackground = Color(0xFF1E1E28);

  // ==========================================
  // 2. 主題與點綴色 (科技感 vs 溫馨感)
  // ==========================================
  /// 科技藍 (Tech Blue)：用於主要按鈕、強調的科技元素、活躍狀態
  static const Color primaryBlue = Color(0xFF4D94FF);

  /// 溫馨暖橘/粉 (Warm Coral)：用於愛心、通知、具有人情味的互動設計
  static const Color accentPink = Color(0xFFFF7E67);
  static const Color heartbeatPink = Color(0xFFFF7E67); // 保持與 accentPink 一致或微調

  // ==========================================
  // 3. 文字顏色 (高對比與易讀性)
  // ==========================================
  /// 標題與主要文字：柔和的珍珠白，避免純白刺眼
  static const Color titleText = Color(0xFFF0F2F5);
  static const Color textTitle = Color(0xFFF0F2F5); // 兼容原命名

  /// 內文與次要文字：帶有科技灰藍調的淺灰色
  static const Color bodyText = Color(0xFFA0AAB2);
  static const Color textBody = Color(0xFFA0AAB2); // 兼容原命名

  // ==========================================
  // 4. 特殊元件與陰影
  // ==========================================
  /// 其他人的對話框顏色：在深色背景中需要有辨識度但不過於突兀
  static const Color otherChatBubble = Color(0xFF2A2A35);

  /// 質感陰影：深色模式下的陰影，或是帶有一點主色調的「科技微光 (Glow)」
  static const Color softShadow = Color(0x33000000); // 更深的黑陰影用於深色模式
  static const Color glowShadow = Color(0x264D94FF); // 帶有科技藍的微光陰影
}
