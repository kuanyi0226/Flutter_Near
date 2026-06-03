// lib/widgets/my_text.dart
import 'package:flutter/material.dart';
import '../materials/app_colors.dart';

/// Centralized text widgets to keep typography consistent.
/// Use these instead of raw Text widgets when possible.
class MyText {
  /// Large title on the home screen.
  static Widget heroTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w800,
        color: AppColors.titleText,
        letterSpacing: 0.3,
      ),
    );
  }

  /// Subtitle or tagline under the hero title.
  static Widget subtitle(String text, {TextAlign align = TextAlign.left}) {
    return Text(
      text,
      textAlign: align,
      style: const TextStyle(
        fontSize: 14,
        height: 1.4,
        color: AppColors.bodyText,
      ),
    );
  }

  /// Section title for smaller blocks.
  static Widget sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: AppColors.titleText,
      ),
    );
  }

  /// Small helper text.
  static Widget helper(String text, {TextAlign align = TextAlign.left}) {
    return Text(
      text,
      textAlign: align,
      style: const TextStyle(
        fontSize: 12,
        height: 1.3,
        color: AppColors.bodyText,
      ),
    );
  }
}
