import 'package:flutter/material.dart';

import '../../classes/rv/rv_component.dart';
import '../../materials/avatar_info.dart';
import '../avatar_projection_widget.dart';

LinearGradient _avatarProjectionOpacityGradient() => LinearGradient(
  begin: Alignment.bottomCenter,
  end: Alignment.topCenter,
  // Fade in linearly through the lower third, then keep the projection clear
  // above that point so background furniture cannot wash it out.
  stops: const [0, .1, .2, 1 / 3, 1],
  colors: [
    Colors.white.withValues(alpha: .15),
    Colors.white.withValues(alpha: .2),
    Colors.white.withValues(alpha: .4),
    Colors.white.withValues(alpha: .85),
    Colors.white.withValues(alpha: .85),
  ],
);

/// 英靈投影儀的底座使用 PNG；螢幕與英靈投影維持 Flutter 動態繪製。
class RVAvatarProjectorArt extends StatelessWidget {
  final RVComponent component;

  const RVAvatarProjectorArt({super.key, required this.component});

  @override
  Widget build(BuildContext context) {
    final avatarId = component.avatarId;
    final avatar = avatarId == null ? null : AvatarDictionary.get(avatarId);
    final theme = avatar?.color ?? Colors.white;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final baseHeight = width * (51 / 256);
        final screenBottom = (baseHeight * .62).clamp(0.0, height);
        final screenHeight = (height - screenBottom - height * .025).clamp(
          0.0,
          height,
        );
        final projectionWidth = width * 1.02;
        final projectionHeight = screenHeight * 1.1;
        return Stack(
          alignment: Alignment.bottomCenter,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: width * .075,
              right: width * .075,
              top: height * .025,
              bottom: screenBottom,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      key: const ValueKey('rv-avatar-projector-screen-surface'),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(width * .035),
                        border: Border.all(
                          color: theme.withValues(
                            alpha: avatar == null ? .32 : .52,
                          ),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .18),
                            blurRadius: 6,
                            spreadRadius: .5,
                            offset: const Offset(0, 3),
                          ),
                          BoxShadow(
                            color: Colors.white.withValues(alpha: .14),
                            blurRadius: 1,
                            offset: const Offset(0, -1),
                          ),
                        ],
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            theme.withValues(alpha: .25),
                            theme.withValues(alpha: .55),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (avatar != null)
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(width * .03),
                        child: Transform.translate(
                          offset: Offset(0, screenHeight * .04),
                          transformHitTests: false,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: OverflowBox(
                              alignment: Alignment.bottomCenter,
                              maxWidth: double.infinity,
                              maxHeight: double.infinity,
                              child: SizedBox(
                                key: const ValueKey(
                                  'rv-avatar-projection-viewport',
                                ),
                                width: projectionWidth,
                                height: projectionHeight,
                                child: component.avatarEffectEnabled
                                    ? ShaderMask(
                                        key: const ValueKey(
                                          'rv-avatar-projection-effect',
                                        ),
                                        blendMode: BlendMode.dstIn,
                                        shaderCallback: (bounds) =>
                                            _avatarProjectionOpacityGradient()
                                                .createShader(bounds),
                                        child: AvatarProjectionWidget(
                                          imagePath: avatar.imagePath,
                                          themeColor: avatar.color,
                                          width: projectionWidth,
                                          height: projectionHeight,
                                          showSparks: true,
                                        ),
                                      )
                                    : ShaderMask(
                                        key: const ValueKey(
                                          'rv-avatar-projection-static',
                                        ),
                                        blendMode: BlendMode.dstIn,
                                        shaderCallback: (bounds) =>
                                            _avatarProjectionOpacityGradient()
                                                .createShader(bounds),
                                        child: Image.asset(
                                          avatar.imagePath,
                                          width: projectionWidth,
                                          height: projectionHeight,
                                          fit: BoxFit.contain,
                                          alignment: Alignment.center,
                                          excludeFromSemantics: true,
                                          errorBuilder: (_, _, _) => Icon(
                                            Icons.person_outline,
                                            color: avatar.color.withValues(
                                              alpha: .6,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: baseHeight,
              child: Image.asset(
                component.info.imagePath!,
                fit: BoxFit.contain,
                alignment: Alignment.bottomCenter,
                excludeFromSemantics: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => Icon(
                  Icons.view_in_ar_outlined,
                  color: theme.withValues(alpha: .6),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
