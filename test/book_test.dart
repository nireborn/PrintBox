import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:printbox/core/book.dart';
import 'package:printbox/core/money.dart';
import 'package:printbox/data/store.dart';
import 'package:printbox/services/files.dart';

void main() {
  Entry make(String kind, String id, Fields values) =>
      Entry(kind, {'day': '2025-04-11', ...values}, key: id);
  final printer = make('device', 'd', {
    'type': '3D 打印机',
    'name': '第一台',
    'price': 0,
  });
  final roll = make('roll', 'r', {
    'name': '柿橙',
    'weight': 1000000,
    'color': '#ff702e',
    'price': 6000,
  });
  final work = make('work', 'w', {'name': '小恐龙'});
  final job = make('job', 'j', {
    'work': 'w',
    'device': 'd',
    'ok': 1,
    'power': 100,
    'uses': [
      {'roll': 'r', 'mg': 100000},
    ],
  });
  final sale = make('sale', 's', {'work': 'w', 'qty': 1, 'price': 3000});
  final base = [printer, roll, work, job, sale];

  test('十进制文本无浮点误差', () {
    expect(parseYuan('0.29'), 29);
    expect(parseYuan('1000.09'), 100009);
    expect(parseYuan('0.001'), isNull);
    expect(gramsToMg('0.001'), 1);
    expect(formatMoney(-1234567), '-¥12,345.67');
    expect(formatPercent(0, 0), '—');
    expect(formatPercent(200, 100), '200.0%');
    expect(validDay('2025-02-29'), false);
    expect(heldDays('2024-02-28', '2024-03-01'), 3);
  });
  test('现金与库存与利润分离，材料不重复记支出', () {
    final b = Book(base);
    expect(
      [
        b.out,
        b.income,
        b.net,
        b.stockValue['r'],
        b.balance['r'],
        b.production['j'],
        b.earnings('d').single.profit,
      ],
      [6100, 3000, 3100, 5400, 900000, 700, 2300],
    );
    expect(b.bills.length, 3);
  });
  test('购价、克数更正联动已售成本', () {
    final b = Book([
      printer,
      work,
      roll.withFields({'price': 8000}),
      job.withFields({
        'uses': [
          {'roll': 'r', 'mg': 200000},
        ],
      }),
      sale,
    ]);
    expect(
      [b.out, b.stockValue['r'], b.allocations.single.profit],
      [8100, 6400, 1300],
    );
  });
  test('按先后分次结转，100 分分摊为 33、34、33', () {
    final b = Book([
      printer,
      work,
      roll.withFields({'price': 0}),
      job.withFields({'ok': 3}),
      for (final k in ['a', 'b', 'c']) make('sale', k, sale.data),
    ]);
    expect(b.allocations.map((a) => a.cost), [33, 34, 33]);
    expect(sum(b.allocations, (a) => a.cost), 100);
  });
  test('多机跨批销售与手续费，残值不重复算作机器净收益', () {
    final b = Book([
      printer.withFields({
        'price': 60000,
        'state': '已出售',
        'exit': '2025-04-12',
        'resale': 12000,
      }),
      make('device', 'd2', printer.data),
      work,
      roll,
      job,
      make('job', 'j2', {...job.data, 'device': 'd2'}),
      sale.withFields({
        'price': 6001,
        'qty': 2,
        'commission': 101,
        'pack': 200,
        'ship': 400,
      }),
    ]);
    expect(b.income, 18001);
    expect(b.out, 66901);
    expect(b.earnings('d').single.profit, 1950);
    expect(sum(b.allocations, (a) => a.profit), 3900);
    expect(sum(b.allocations, (a) => a.fees), 701);
  });
  test('失败克数包含在实际合计，整批失败不可售', () {
    final r2 = make('roll', 'r2', roll.data);
    final failed = job.withFields({
      'ok': 0,
      'fail': 2,
      'uses': [
        {'roll': 'r', 'mg': 50000, 'waste': 50000},
        {'roll': 'r2', 'mg': 10000, 'waste': 10000},
      ],
    });
    final b = Book([printer, work, roll, r2, failed]);
    expect(
      [b.left(roll), b.left(r2), b.production['j']],
      [950000, 990000, 460],
    );
    expect(() => Book([...b.records.values, sale]), throwsFormatException);
  });
  test('人工已付费用按额度分摊，超额阻止', () {
    final paid = make('cash', 'p', {
      'type': '电费',
      'direction': 'out',
      'price': 120,
    });
    final j = job.withFields({'powerLink': 'p'});
    final b = Book([printer, work, roll, paid, j, sale]);
    expect(b.out, 6120);
    expect(b.allocations.single.profit, 2300);
    expect(
      () => Book([...b.records.values, make('job', 'j2', j.data)]),
      throwsFormatException,
    );
  });
  test('更正购入、打印与销售日期必须满足时序', () {
    expect(
      () => Book([
        printer,
        work,
        roll,
        job,
        sale.withFields({'day': '2025-04-10'}),
      ]),
      throwsFormatException,
    );
    expect(
      () => Book([
        printer,
        work,
        roll.withFields({'day': '2025-04-12'}),
        job,
      ]),
      throwsFormatException,
    );
  });
  group('真实 SQLite 事务', () {
    late Store db;
    setUp(() async {
      db = Store.memory();
      await db.commit(save: base);
    });
    tearDown(() async {
      await db.close();
    });
    test('重复提交不重复记账，撤销销售不恢复材料，删除打印才回补', () async {
      await db.commit(save: base);
      expect(
        (await db.customSelect('SELECT count(*) AS n FROM ledger').getSingle())
            .read<int>('n'),
        3,
      );
      final b = await db.commit(remove: ['s']);
      expect([b.left(roll), b.available(job), b.income], [900000, 1, 0]);
      final c = await db.commit(remove: ['j']);
      expect([c.left(roll), c.out], [1000000, 6000]);
    });
    test('超扣、超卖、依赖冲突、修订冲突、缺图时原数据不变', () async {
      final rev = await db.revision();
      await expectLater(
        db.commit(
          save: [
            job.withFields({
              'uses': [
                {'roll': 'r', 'mg': 1000001},
              ],
            }),
          ],
        ),
        throwsFormatException,
      );
      await expectLater(
        db.commit(
          save: [
            sale.withFields({'qty': 2}),
          ],
        ),
        throwsFormatException,
      );
      await expectLater(db.commit(remove: ['j']), throwsFormatException);
      await expectLater(db.commit(remove: ['r']), throwsFormatException);
      await expectLater(db.commit(expected: rev - 1), throwsFormatException);
      await expectLater(
        db.commit(
          replace: true,
          save: [
            work.withFields({
              'photos': ['aaaabbbb'],
            }),
          ],
        ),
        throwsFormatException,
      );
      expect(await db.revision(), rev);
      expect((await db.readBook()).net, 3100);
    });
    test('含照片备份、清空、恢复、导出和坏包检测', () async {
      final pic = Uint8List.fromList([1, 2, 3, 4]);
      final b = await db.commit(
        save: [
          work.withFields({
            'photos': ['aaaabbbb'],
          }),
        ],
        media: {'aaaabbbb': pic},
      );
      final zipped = Portable.backup(b, await db.images());
      final snap = Portable.restore(zipped);
      expect(snap.images['aaaabbbb'], pic);
      expect(Portable.excel(b).length, greaterThan(100));
      expect(Portable.csv(b).length, greaterThan(100));
      await db.commit(replace: true);
      expect((await db.images()).isEmpty, true);
      final restored = await db.commit(
        save: snap.book.records.values.toList(),
        media: snap.images,
        replace: true,
      );
      expect(restored.net, 3100);
      expect(await db.image('aaaabbbb'), pic);
      expect(() => Portable.restore(Uint8List(7)), throwsA(anything));
    });
  });
}
