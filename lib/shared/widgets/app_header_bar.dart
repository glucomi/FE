import 'package:flutter/material.dart';
import 'package:glucomi/design_system/tokens/app_tokens.dart';
import 'package:glucomi/shared/widgets/app_icons.dart';

class AppHeaderBar extends StatelessWidget {
  const AppHeaderBar({
    super.key,
    this.title = '',
    this.onBack,
    this.iconLeft,
    this.iconRight1,
    this.iconRight2,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? iconLeft;
  final Widget? iconRight1;
  final Widget? iconRight2;

  /// 뒤로가기 터치 영역 여백 (24 + 10*2 = 44)
  static const double _hitPadding = 10;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppSpacing.controlHeightXl,
      color: AppColors.neutralsBackground,
      foregroundDecoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.borderDefault,
            width: AppTokens.borderWidthDefault,
          ),
        ),
      ),
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (iconLeft != null)
            Positioned(left: AppSpacing.spacing4, child: iconLeft!)
          else if (onBack != null)
            // 아이콘은 24px 그대로(왼쪽 16), 누르는 영역만 44x44 로 넓힘
            Positioned(
              left: AppSpacing.spacing4 - _hitPadding,
              child: Semantics(
                button: true,
                label: '뒤로가기',
                child: GestureDetector(
                  key: const ValueKey('header-back'),
                  onTap: onBack,
                  behavior: HitTestBehavior.opaque,
                  child: const SizedBox(
                    width: 24 + _hitPadding * 2,
                    height: 24 + _hitPadding * 2,
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: AppChevronLeft(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          SizedBox(
            width: 200,
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.headingH2.copyWith(
                color: AppColors.foregroundPrimary,
              ),
            ),
          ),
          Positioned(
            right: AppSpacing.spacing4,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?iconRight1,
                if (iconRight1 != null && iconRight2 != null)
                  const SizedBox(width: AppSpacing.spacing2),
                ?iconRight2,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
