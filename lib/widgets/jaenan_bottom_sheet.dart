import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// 통합 바텀시트 래퍼
///
/// 드래그 핸들, SafeArea, 일관된 패딩과 모서리 반경을 제공합니다.
Future<T?> showJaenanBottomSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    // isScrollControlled prevents content clipping on small devices by
    // allowing the sheet to grow beyond 9/16 of the screen height.
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(JRadius.xl),
      ),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: JSpacing.sm),
          Container(
            // Material Design drag handle: 40×4 dp (M3 specification)
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(JRadius.xs),
            ),
          ),
          const SizedBox(height: JSpacing.md),
          // Scroll instead of overflowing when the content is taller than
          // the screen (large text, landscape). Clamping physics keeps short
          // content from claiming the drag, so drag-to-dismiss still works.
          Flexible(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: builder(ctx),
            ),
          ),
          const SizedBox(height: JSpacing.sm),
        ],
      ),
    ),
  );
}
