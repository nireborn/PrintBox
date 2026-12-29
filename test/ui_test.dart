import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printbox/main.dart';
import 'package:printbox/core/book.dart';
import 'package:printbox/data/store.dart';
import 'package:printbox/state/app.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('$width 宽度的主页面、库存与设置', (t) async {
      final db = Store.memory();
      addTearDown(db.close);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width == 320 ? 568 : 844);
      addTearDown(t.view.reset);
      const day = '2025-10-03';
      final b = await db.commit(
        save: [
          Entry('device', {
            'day': day,
            'name': '打印机',
            'type': '3D 打印机',
            'price': 268800,
            'state': '在用',
          }, key: 'p'),
          Entry('roll', {
            'day': day,
            'name': '柿子橙',
            'type': 'PLA',
            'brand': '拓竹',
            'price': 6000,
            'color': '#FF7733',
            'weight': 1000000,
          }, key: 'r'),
          Entry('work', {'day': day, 'name': '小恐龙', 'type': '出售'}, key: 'w'),
          Entry('job', {
            'day': day,
            'device': 'p',
            'work': 'w',
            'ok': 2,
            'fail': 1,
            'power': 100,
            'uses': [
              {'roll': 'r', 'mg': 100000, 'waste': 3000},
            ],
          }, key: 'j'),
          Entry('sale', {
            'day': day,
            'work': 'w',
            'price': 3000,
            'qty': 1,
          }, key: 's'),
        ],
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            storeProvider.overrideWithValue(db),
            initialProvider.overrideWithValue(b),
          ],
          child: const PrintBox(),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('印盒记'), findsOneWidget);
      for (final name in ['库存', '作品', '统计', '首页']) {
        await t.tap(find.text(name).last);
        await t.pumpAndSettle();
      }
      await t.tap(find.byTooltip('设置'));
      await t.pumpAndSettle();
      expect(find.text('默认电价'), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('添加'));
      await t.pumpAndSettle();
      await t.tap(find.text('添加作品'));
      await t.pumpAndSettle();
      expect(find.text('作品名称'), findsOneWidget);
    });
  }
}
