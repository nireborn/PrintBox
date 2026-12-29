import 'dart:convert';
import 'dart:math';
import 'money.dart';

const categories = [
  '3D 打印机',
  'AMS 多色系统',
  '耗材干燥箱',
  '扫描仪',
  '打印板',
  '喷嘴',
  '其他配件',
  '工具',
];
const materials = ['PLA', 'PETG', 'ABS', 'ASA', 'TPU', 'PA', 'PC', 'PVA', '其他'];
const purposes = ['自用', '赠送', '出售', '测试'];
const incomes = ['代打印收入', '建模收入', '其他收入', '作品出售', '二手设备出售', '闲置耗材出售'];
const expenses = [
  '电费',
  '维修',
  '模型购买',
  '包装',
  '运费',
  '其他支出',
  '打印机',
  '耗材',
  '配件',
  '工具',
  '平台手续费',
];
const kinds = [
  'device',
  'roll',
  'work',
  'job',
  'sale',
  'cash',
  'setting',
  'adjust',
];
const labels = {
  'device': '设备',
  'roll': '耗材',
  'work': '作品',
  'job': '打印批次',
  'sale': '出售',
  'cash': '手工账单',
  'setting': '偏好',
  'adjust': '库存变动',
};
final _rand = Random.secure();
String newId() =>
    DateTime.now().microsecondsSinceEpoch.toRadixString(36) +
    List.generate(10, (_) => _rand.nextInt(36).toRadixString(36)).join();
typedef Fields = Map<String, dynamic>;
int sum<T>(Iterable<T> rows, int Function(T) get) =>
    rows.fold<int>(0, (v, x) => v + get(x));
void check(bool valid, String message) {
  if (!valid) throw FormatException(message);
}

class Entry {
  final String id, kind;
  final Fields data;
  Entry(this.kind, Fields values, {String? key})
    : id = key ?? newId(),
      data = Map.unmodifiable(values);
  String text(String key) => data[key] as String? ?? '';
  int n(String key) => data[key] as int? ?? 0;
  String get name => text('name');
  String get day => text('day');
  String get type => text('type');
  int get price => n('price');
  bool get tool => kind == 'device' && type == '工具';
  bool get paint => kind == 'roll' && type == '颜料';
  bool get accessory =>
      kind == 'device' && !tool && categories.indexOf(type) >= 4;
  int get inventoryTab => tool
      ? 3
      : accessory
      ? 2
      : kind == 'roll'
      ? 1
      : 0;
  List<String> get photos => List<String>.from(data['photos'] ?? []);
  List<Fields> get uses => [
    for (final m in data['uses'] ?? []) Map<String, dynamic>.from(m),
  ];
  Entry withFields(Fields changes) =>
      Entry(kind, {...data, ...changes}, key: id);
  Fields toJson() => {'id': id, 'kind': kind, 'data': data};
  factory Entry.fromJson(Fields value) =>
      Entry(value['kind'], value['data'], key: value['id']);
  String get encoded => jsonEncode(data);
}

class Bill {
  final Entry source;
  final String day, category, title;
  final int fen;
  Bill(this.source, this.day, this.category, this.title, this.fen);
}

class Allocation {
  final Entry sale, job;
  final int units, revenue, cost, fees;
  int get profit => revenue - cost - fees;
  Allocation(
    this.sale,
    this.job,
    this.units,
    this.revenue,
    this.cost,
    this.fees,
  );
}

/// 从提交后的业务事实重建所有派生余额。按业务日和稳定标识重放，避免编辑时重复记账。
class Book {
  final Map<String, Entry> records;
  final List<Bill> bills = [];
  final List<Allocation> allocations = [];
  final Map<String, int> balance = {},
      stockValue = {},
      production = {},
      sold = {},
      consumed = {},
      materialCost = {};
  final Map<String, List<Entry>> _groups = {};
  final Map<String, int> _linked = {};
  Book(Iterable<Entry> rows) : records = {for (final r in rows) r.id: r} {
    check(rows.length == records.length, '记录编号重复');
    for (final r in rows) {
      check(
        kinds.contains(r.kind) &&
            RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(r.id),
        '记录类型或编号异常',
      );
      if (r.kind != 'setting') {
        check(
          validDay(r.day) && r.day.compareTo(todayString()) <= 0,
          '请填写有效日期，不能晚于今天',
        );
        check(r.price >= 0 && r.price <= 99999999999, '金额超出范围');
      }
      for (final f in r.photos) {
        check(RegExp(r'^[a-z0-9]{8,64}$').hasMatch(f), '图片编号异常');
      }
      (_groups[r.kind] ??= []).add(r);
    }
    for (final g in _groups.values) {
      g.sort((a, b) => b.id.compareTo(a.id));
    }
    _replay();
  }
  List<Entry> of(String kind) => _groups[kind] ?? const [];
  Entry get(String id, String kind) {
    final r = records[id];
    if (r == null || r.kind != kind)
      throw FormatException('请先处理关联的${labels[kind]}，不能删除或引用不存在的记录');
    return r;
  }

  Entry get settings =>
      records['settings'] ?? Entry('setting', {}, key: 'settings');
  bool get painting => settings.data['painting'] == true;
  bool visible(Entry e) => painting || !e.paint;
  List<Entry> get consumables => of('roll').where(visible).toList();
  List<String> get materialTypes => [...materials, if (painting) '颜料'];
  List<String> options(String key, List<String> defaults) =>
      {...defaults, ...List<String>.from(settings.data[key] ?? [])}.toList();
  int get out => sum(bills.where((b) => b.fen < 0), (b) => -b.fen);
  int get income => sum(bills.where((b) => b.fen > 0), (b) => b.fen);
  int get net => out - income;
  int get countDays {
    if (validDay(settings.text('start')))
      return heldDays(settings.text('start'));
    var dates = of(
      'device',
    ).where((e) => e.type == categories.first).map((e) => e.day).toList();
    if (dates.isEmpty)
      dates = records.values
          .where((r) => r.kind != 'setting')
          .map((e) => e.day)
          .toList();
    dates.sort();
    return dates.isEmpty ? 0 : heldDays(dates.first);
  }

  int left(Entry r) => balance[r.id] ?? 0;
  bool low(Entry r) =>
      left(r) > 0 &&
      left(r) * 100 <=
          r.n('weight') * (settings.data['threshold'] as int? ?? 10);
  List<Entry> jobs(String id) =>
      of('job').where((j) => j.text('work') == id).toList();
  int available(Entry j) => j.n('ok') - (sold[j.id] ?? 0) - j.n('reserved');
  List<Allocation> earnings(String id) => allocations
      .where(
        (a) =>
            a.job.text('work') == id ||
            a.job.text('device') == id ||
            a.sale.id == id,
      )
      .toList();
  String title(Entry r) => r.name.isNotEmpty
      ? r.name
      : records[r.text('work')]?.name ??
            records[r.text('roll')]?.name ??
            r.type;
  void _bill(Entry r, String category, int amount, [String? date]) {
    if (amount != 0)
      bills.add(Bill(r, date ?? r.day, category, title(r), amount));
  }

  void _cost(Entry r, String key, String label) {
    final value = r.n(key);
    check(value >= 0, '费用不能为负');
    if (value == 0) return;
    final link = r.text('${key}Link');
    if (link.isEmpty) {
      _bill(r, label, -value);
    } else {
      final paid = get(link, 'cash');
      check(paid.text('direction') == 'out', '只能分摊手工支出');
      _linked[link] = (_linked[link] ?? 0) + value;
      check(_linked[link]! <= paid.price, '分摊合计超过原账单金额');
    }
  }

  void _replay() {
    for (final r in of('device')) {
      check(r.name.isNotEmpty && r.type.isNotEmpty, '请填写设备名称和分类');
      _bill(
        r,
        r.tool
            ? '工具'
            : r.type == categories.first
            ? '打印机'
            : '配件',
        -r.price,
      );
      if (['已出售', '报废'].contains(r.text('state'))) {
        check(
          validDay(r.text('exit')) &&
              r.text('exit').compareTo(r.day) >= 0 &&
              r.text('exit').compareTo(todayString()) <= 0,
          '请核对处置日期',
        );
        if (r.text('state') == '已出售') {
          check(r.n('resale') >= 0, '请核对设备售价');
          _bill(r, '二手设备出售', r.n('resale'), r.text('exit'));
        }
      }
    }
    for (final r in of('roll')) {
      check(
        r.n('weight') > 0 &&
            r.n('initialLoss') >= 0 &&
            r.n('initialLoss') <= r.n('weight'),
        '净重无效',
      );
      check(
        RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(r.text('color')) &&
            r.name.isNotEmpty,
        '请填写色名和六位 HEX 色号',
      );
      balance[r.id] = r.n('weight') - r.n('initialLoss');
      _bill(r, '耗材', -r.price);
    }
    for (final w in of('work')) {
      check(w.name.isNotEmpty, '请填写作品名');
    }
    for (final r in of('cash')) {
      check(
        r.price > 0 && ['in', 'out'].contains(r.text('direction')),
        '记账金额须大于零',
      );
      if (r.text('work').isNotEmpty) get(r.text('work'), 'work');
      _bill(r, r.type, r.text('direction') == 'in' ? r.price : -r.price);
    }
    final events = [...of('job'), ...of('adjust'), ...of('sale')]
      ..sort((a, b) {
        final c = a.day.compareTo(b.day);
        if (c != 0) return c;
        if ((a.kind == 'sale') != (b.kind == 'sale'))
          return a.kind == 'sale' ? 1 : -1;
        return a.id.compareTo(b.id);
      });
    for (final e in events) {
      if (e.kind == 'adjust') {
        final r = get(e.text('roll'), 'roll');
        check(e.day.compareTo(r.day) >= 0, '变动不能早于购入');
        final next = left(r) + e.n('delta');
        check(
          next >= 0 && next <= r.n('weight') - (consumed[r.id] ?? 0),
          '库存变动越界',
        );
        if (e.type == '转卖') {
          check(e.n('delta') < 0, '转卖数量须为正');
          _bill(e, '闲置耗材出售', e.price);
        }
        balance[r.id] = next;
        continue;
      }
      get(e.text('work'), 'work');
      if (e.kind == 'sale') {
        _sell(e);
        continue;
      }
      final d = get(e.text('device'), 'device');
      check(
        d.type == categories.first && e.day.compareTo(d.day) >= 0,
        '打印机无效或打印早于购机',
      );
      if (['已出售', '报废'].contains(d.text('state'))) {
        check(e.day.compareTo(d.text('exit')) <= 0, '打印晚于设备退出日');
      }
      check(
        e.n('ok') >= 0 &&
            e.n('fail') >= 0 &&
            e.n('ok') + e.n('fail') > 0 &&
            e.n('minutes') >= 0,
        '请核对成功、失败数量与时长',
      );
      check(
        e.n('reserved') >= 0 && e.n('reserved') <= e.n('ok'),
        '自用或赠送不能超过成功数量',
      );
      check(e.uses.isNotEmpty, '请至少选一种耗材');
      int cost = 0;
      for (final row in e.uses) {
        final r = get(row['roll'], 'roll');
        final int mg = row['mg'], waste = row['waste'] ?? 0;
        check(mg > 0 && waste >= 0 && waste <= mg, '用量需大于零，失败损耗不得超过合计');
        check(e.day.compareTo(r.day) >= 0, '${r.name} 的购入晚于打印');
        final weight = r.n('weight'), old = weight - left(r);
        check(old + mg <= weight, '${r.name} 库存不足，还余 ${formatGrams(left(r))}');
        cost +=
            partCost(r.price, old + mg, weight) -
            partCost(r.price, old, weight);
        balance[r.id] = left(r) - mg;
        consumed[r.id] = (consumed[r.id] ?? 0) + mg;
      }
      materialCost[e.id] = cost;
      _cost(e, 'power', '电费');
      _cost(e, 'parts', '配件');
      _cost(e, 'other', '其他支出');
      production[e.id] = cost + e.n('power') + e.n('parts') + e.n('other');
    }
    for (final r in of('roll')) {
      stockValue[r.id] =
          r.price - partCost(r.price, r.n('weight') - left(r), r.n('weight'));
    }
    bills.sort((a, b) => b.day.compareTo(a.day));
  }

  void _sell(Entry s) {
    final candidates =
        jobs(s.text('work'))
            .where(
              (j) =>
                  j.day.compareTo(s.day) <= 0 &&
                  (s.text('job').isEmpty || s.text('job') == j.id),
            )
            .toList()
          ..sort(
            (a, b) =>
                a.day == b.day ? a.id.compareTo(b.id) : a.day.compareTo(b.day),
          );
    int q = s.n('qty');
    check(q > 0 && s.price > 0, '请填写成交金额和数量');
    final fees = s.n('pack') + s.n('ship') + s.n('commission');
    int k = 0;
    for (final j in candidates) {
      final units = min(q - k, available(j));
      if (units == 0) continue;
      final start = sold[j.id] ?? 0, cost = production[j.id]!;
      int split(int value) =>
          partCost(value, k + units, q) - partCost(value, k, q);
      allocations.add(
        Allocation(
          s,
          j,
          units,
          split(s.price),
          partCost(cost, start + units, j.n('ok')) -
              partCost(cost, start, j.n('ok')),
          split(fees),
        ),
      );
      sold[j.id] = start + units;
      k += units;
      if (k == q) break;
    }
    check(k == q, '可售数量不足，请核对批次、日期或先撤销关联销售');
    _bill(s, '作品出售', s.price);
    _cost(s, 'pack', '包装');
    _cost(s, 'ship', '运费');
    _cost(s, 'commission', '平台手续费');
  }
}
