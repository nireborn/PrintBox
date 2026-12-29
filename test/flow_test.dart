import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printbox/core/book.dart';
import 'package:printbox/data/store.dart';
import 'package:printbox/main.dart';
import 'package:printbox/state/app.dart';

void main() {
  testWidgets('工具分区、上色开关和单次返回首页', (t) async {
    final db = Store.memory();
    addTearDown(db.close);
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [storeProvider.overrideWithValue(db)],
        child: const PrintBox(),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final item = find.text(label).last;
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
    }

    Future<void> fill(String label, String value) async {
      await t.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label,
        ),
        value,
      );
      await t.pumpAndSettle();
    }

    Future<void> back() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('印盒记'), findsOneWidget);
    }

    Future<void> toggle() async {
      await t.tap(find.byTooltip('设置'));
      await t.pumpAndSettle();
      await tap('开启上色');
      await back();
    }

    await tap('库存');
    expect(find.text('颜料'), findsNothing);
    await tap('工具');
    await tap('添加工具');
    await fill('工具名称', '斜口钳');
    await fill('单件买价（元）', '15');
    await tap('保存记录');
    expect(find.text('斜口钳'), findsOneWidget);
    await tap('配件');
    expect(find.text('斜口钳'), findsNothing);
    await tap('设备');
    expect(find.text('斜口钳'), findsNothing);
    await tap('工具');
    await tap('斜口钳');
    await t.tap(find.byTooltip('编辑'));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('印盒记'), findsOneWidget);
    await toggle();
    await tap('库存');
    await tap('耗材');
    expect(
      t.getCenter(find.text('材料')).dy,
      lessThan(t.getCenter(find.text('全部')).dy),
    );
    await tap('添加材料');
    await fill('颜色名称', '白色线材');
    await fill('单件买价（元）', '0');
    await tap('保存记录');
    expect(find.text('白色线材'), findsOneWidget);
    await tap('颜料');
    expect(find.text('白色线材'), findsNothing);
    expect(find.text('颜料'), findsOneWidget);
    await tap('添加颜料');
    await fill('颜色名称', '钴蓝');
    await fill('初始净重 g', '30');
    await fill('单件买价（元）', '8');
    await tap('保存记录');
    expect(find.text('钴蓝'), findsOneWidget);
    await tap('低库存');
    expect(find.text('钴蓝'), findsNothing);
    expect(find.text('添加颜料'), findsOneWidget);
    await tap('材料');
    expect(find.text('白色线材'), findsOneWidget);
    expect(find.text('钴蓝'), findsNothing);
    await back();
    await toggle();
    await tap('库存');
    expect(find.text('钴蓝'), findsNothing);
    expect(find.text('颜料'), findsNothing);
    expect(find.text('材料'), findsNothing);
    await back();
    final book = await db.readBook();
    expect(book.out, 2300);
    expect(book.of('roll').where((e) => e.paint).single.name, '钴蓝');
    expect(book.consumables.single.name, '白色线材');
    await toggle();
    await tap('库存');
    await tap('颜料');
    expect(find.text('钴蓝'), findsOneWidget);
    await back();
    for (final label in ['统计', '作品']) {
      await tap(label);
      await back();
    }
  });
  testWidgets('空账本走购机、购料、打印、销售完整界面', (t) async {
    final db = Store.memory();
    addTearDown(db.close);
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          storeProvider.overrideWithValue(db),
          initialProvider.overrideWithValue(Book([])),
        ],
        child: const PrintBox(),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await t.ensureVisible(finder);
      await t.pumpAndSettle();
      await t.tap(finder);
      await t.pumpAndSettle();
    }

    Future<void> fill(String label, String text) async {
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      await t.ensureVisible(field);
      await t.enterText(field, text);
      await t.pumpAndSettle();
    }

    Future<void> add(String label) async {
      await tap(find.byTooltip('添加'));
      await tap(find.text(label));
    }

    Future<void> save() async {
      await tap(find.text('保存记录'));
      await t.pumpAndSettle();
      expect(find.text('保存记录'), findsNothing);
    }

    await add('添加设备');
    await fill('设备名称', '首台');
    await fill('单件买价（元）', '0');
    await save();
    await add('添加耗材');
    await fill('颜色名称', '橙');
    await fill('单件买价（元）', '60');
    await save();
    await add('添加作品');
    await fill('作品名称', '实测件');
    await fill('总用量 g', '100');
    await fill('电费（元）', '1');
    await save();
    await tap(find.text('作品').last);
    await tap(find.text('实测件'));
    await tap(find.text('记录出售'));
    await fill('扣费前成交总额（元）', '30');
    await tap(find.text('确认已收款'));
    expect(find.text('¥23.00'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await tap(find.text('首页'));
    expect(find.text('¥31.00'), findsOneWidget);
  });
}
