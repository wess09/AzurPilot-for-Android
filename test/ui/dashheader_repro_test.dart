import 'package:azurpilot_ui/dashboard_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as p;

// 复现模拟器上 DashHeader title 竖排（单字符断行）的问题。
// 模拟器视口约 546x1200（截图尺寸），dp 尺寸取决于 devicePixelRatio。
void main() {
  testWidgets('DashHeader title renders single-line at emulator size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(546, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      p.PrismApp(
        home: p.Surface(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DashCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DashHeader(
                      icon: Icons.pets_rounded,
                      title: 'Meowfficer Scores (3)',
                      trailing: [
                        DashChip(label: '2026-12-06 15:10:00'),
                        const Icon(Icons.refresh, size: 18),
                        const Icon(Icons.delete_outline, size: 18),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text('disclaimer text'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final textFinder = find.text('Meowfficer Scores (3)');
    expect(textFinder, findsOneWidget);
    final size = tester.getSize(textFinder);
    debugPrint('TITLE SIZE: ${size.width} x ${size.height}');
    // 单字符断行时高度会远超一行（一行约 20px）。
    expect(size.height, lessThan(30),
        reason: 'title 应单行：高度 ${size.height}');

    // 输出渲染树供诊断
    debugDumpApp();
  });
}
