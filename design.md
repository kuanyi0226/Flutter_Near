# Near App - Design System Specification

## 1. Design Philosophy (設計理念)

- **Aesthetic**: Premium Dark Tech with Warmth (高質感深色科技與溫馨感交織).
- **Tech Feel**: Achieved through deep, rich dark backgrounds (`#12121A`), neon-leaning blue accents, and subtle glowing shadows.
- **Warmth & Human Touch**: Achieved through soft rounded corners, coral/warm pink accents (`#FF7E67`) for interactions (likes, hearts, notifications), and avoidance of harsh pure black or pure white.

## 2. Color System

All generated Flutter widgets MUST strictly adhere to `AppColors` class. Never hardcode hex colors.

- **Backgrounds**: Use `AppColors.backgroundDark` for Scaffolds.
- **Surfaces/Cards**: Use `AppColors.cardBackground` for Containers, Cards, and BottomSheets.
- **Primary Actions**: Use `AppColors.primaryBlue` for main buttons and tech-driven interactions.
- **Emotional/Warm Actions**: Use `AppColors.accentPink` for emotive elements (hearts, urgent alerts, warm highlights).
- **Text**: `AppColors.titleText` for headers, `AppColors.bodyText` for descriptions.

## 3. Shapes & Components (溫馨感的關鍵)

To balance the coldness of a dark theme, all components must use soft, rounded shapes.

- **Cards & Containers**: Must use `BorderRadius.circular(20.0)`.
- **Buttons**: Must use stadium borders or `BorderRadius.circular(16.0)`. Never use sharp square buttons.
- **Chat Bubbles**: User bubble uses `primaryBlue`, other bubble uses `otherChatBubble`. Both should have `BorderRadius.circular(18.0)`.

## 4. Typography Hierarchy

Use clean, modern sans-serif fonts (e.g., Inter or system default).

- **Headings**: Font weight `bold` or `w700`, color `AppColors.titleText`.
- **Body Text**: Font weight `w400` or `w500`, height `1.5` for readability, color `AppColors.bodyText`.

## 5. Spacing & Layout

- **Screen Padding**: Default horizontal padding is `20.0` or `24.0`.
- **Component Gap**: Use `SizedBox(height: 16.0)` or `SizedBox(height: 24.0)` between major sections.
- **Elevation & Glow**: For premium feel, instead of standard Material elevation, use subtle custom box shadows. For primary buttons, use `AppColors.glowShadow` to create a "tech glow" effect.

## 6. AI Coding Constraints for this App

- Always import and use `AppColors` for ANY color assignment.
- If creating a card, build a `Container` with `color: AppColors.cardBackground` and the specified border radius, rather than the default `Card` widget which might have outdated Material 2 elevation.
- Ensure text contrasts are respected on top of `backgroundDark`.
