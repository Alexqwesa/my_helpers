import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_helpers_flutter/features/directional_tooltip.dart';
import 'package:my_helpers_flutter/material_compat.dart';

void main() {
  testWidgets('uses the theme height unless a minimum height is supplied', (
    tester,
  ) async {
    Future<void> showTooltip({double? height}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            tooltipTheme: const TooltipThemeData(
              constraints: BoxConstraints(minHeight: 72),
            ),
          ),
          home: Center(
            child: DirectionalTooltip(
              message: 'Details',
              height: height,
              triggerMode: TooltipTriggerMode.tap,
              child: const SizedBox.square(dimension: 80),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DirectionalTooltip));
      await tester.pumpAndSettle();
    }

    await showTooltip();
    final bubble = find.ancestor(
      of: find.text('Details', findRichText: true),
      matching: find.byType(DecoratedBox),
    );
    expect(tester.getSize(bubble.first).height, 72);
    await tester.pumpWidget(const SizedBox.shrink());
    await showTooltip(height: 96);
    expect(tester.getSize(bubble.first).height, 96);
  });

  testWidgets('moves the tooltip away from vertical pointer movement', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: DirectionalTooltip(
            message: 'Details',
            child: SizedBox.square(dimension: 80),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    final center = tester.getCenter(find.byType(DirectionalTooltip));
    await mouse.addPointer();
    await mouse.moveTo(center);
    await mouse.moveTo(center + const Offset(0, 10));
    await tester.pump();
    expect(tester.widget<Tooltip>(find.byType(Tooltip)).preferBelow, isFalse);
    await mouse.moveTo(center);
    await tester.pump();
    expect(tester.widget<Tooltip>(find.byType(Tooltip)).preferBelow, isTrue);
  });
}
