part of 'pages.dart';

Widget billRow(BuildContext c, Bill x) => ListTile(
  contentPadding: EdgeInsets.zero,
  onTap: () => detail(c, x.source),
  leading: CircleAvatar(
    backgroundColor: x.fen > 0 ? green.withValues(alpha: .11) : c.soft,
    child: Icon(
      x.fen > 0 ? Icons.south_west : Icons.north_east,
      color: x.fen > 0 ? green : c.colors.primary,
    ),
  ),
  title: Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis),
  subtitle: Text(
    '${x.day} · ${x.category} · ${x.source.kind == "cash" ? "手记" : "关联"}',
    style: const TextStyle(fontSize: 11),
  ),
  trailing: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 120),
    child: number(
      '${x.fen > 0 ? "+" : ""}${formatMoney(x.fen)}',
      size: 15,
      color: x.fen > 0 ? green : null,
    ),
  ),
);

class Ledger extends ConsumerStatefulWidget {
  final int direction;
  final String from, to, category, source;
  const Ledger({
    this.direction = 0,
    this.from = '',
    this.to = '',
    this.category = '',
    this.source = '',
    super.key,
  });
  @override
  ConsumerState<Ledger> createState() => _LedgerState();
}

class _LedgerState extends ConsumerState<Ledger> {
  late int dir = widget.direction;
  late String cat = widget.category.isEmpty ? '全部' : widget.category;
  String origin = '全部来源';
  late String start = widget.from, end = widget.to;
  @override
  Widget build(BuildContext context) {
    final c = context, b = ref.watch(bookProvider);
    final rows = b.bills
        .where(
          (x) =>
              (dir == 0 || x.fen * dir > 0) &&
              (start.isEmpty || x.day.compareTo(start) >= 0) &&
              (end.isEmpty || x.day.compareTo(end) <= 0) &&
              (origin == '全部来源' ||
                  (origin == '手记') == (x.source.kind == 'cash')) &&
              (widget.source.isEmpty ||
                  x.source.id == widget.source ||
                  x.source.text('work') == widget.source),
        )
        .toList();
    final filtered = rows
        .where((x) => cat == '全部' || cat == x.category)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('收支明细'),
        actions: [
          IconButton(
            onPressed: () async {
              final r = await dates(c);
              if (r != null)
                setState(() {
                  start = ymd(r.start);
                  end = ymd(r.end);
                });
            },
            icon: const Icon(Icons.date_range),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 17),
          itemCount: filtered.length + 1,
          itemBuilder: (_, i) => i > 0
              ? billRow(c, filtered[i - 1])
              : column([
                  if (start.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() => start = end = ''),
                      child: Text('$start 至 $end　×'),
                    ),
                  pills(
                    ['全部', '收入', '支出'],
                    dir == 0
                        ? '全部'
                        : dir > 0
                        ? '收入'
                        : '支出',
                    (v) => setState(() {
                      dir = v == '收入'
                          ? 1
                          : v == '支出'
                          ? -1
                          : 0;
                      cat = '全部';
                    }),
                  ),
                  pills(
                    ['全部来源', '手记', '关联'],
                    origin,
                    (v) => setState(() {
                      origin = v;
                      cat = '全部';
                    }),
                  ),
                  pills(
                    {'全部', ...rows.map((x) => x.category), cat}.toList(),
                    cat,
                    (v) => setState(() => cat = v),
                  ),
                  section(
                    '${filtered.length} 笔 · 净现金流 ${formatMoney(sum(filtered, (x) => x.fen))}',
                  ),
                  if (filtered.isEmpty) empty('这段时间没有对应账单'),
                ]),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: pair(
            FilledButton.tonal(
              onPressed: () => edit(c, 'cash', initial: {'direction': 'out'}),
              child: const Text('记支出'),
            ),
            FilledButton(
              onPressed: () => edit(c, 'cash', initial: {'direction': 'in'}),
              child: const Text('记收入'),
            ),
          ),
        ),
      ),
    );
  }
}

String ymd(DateTime v) => v.toIso8601String().substring(0, 10);
Future<DateTimeRange?> dates(BuildContext c) => showDateRangePicker(
  context: c,
  firstDate: DateTime(1970),
  lastDate: DateTime.now(),
  saveText: '应用',
);

class Reports extends ConsumerStatefulWidget {
  const Reports({super.key});
  @override
  ConsumerState<Reports> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<Reports> {
  String range = '全部', group = '支出分类', ranking = '耗材';
  DateTime anchor = DateTime.now();
  DateTimeRange? picked;
  void shift(int sign) => setState(
    () => anchor = range == '年度'
        ? DateTime(anchor.year + sign)
        : DateTime(anchor.year, anchor.month + sign),
  );
  @override
  Widget build(BuildContext context) {
    final c = context, b = ref.watch(bookProvider);
    String start = '', end = todayString();
    if (range == '年度') {
      start = '${anchor.year}-01-01';
      end = '${anchor.year}-12-31';
    }
    if (range == '月度') {
      start = ymd(DateTime(anchor.year, anchor.month));
      end = ymd(DateTime(anchor.year, anchor.month + 1, 0));
    }
    if (range == '自定义' && picked != null) {
      start = ymd(picked!.start);
      end = ymd(picked!.end);
    }
    bool inside(String v) => v.compareTo(start) >= 0 && v.compareTo(end) <= 0;
    final bills = b.bills.where((x) => inside(x.day)).toList();
    final jobs = b.of('job').where((j) => inside(j.day));
    final i = sum(bills.where((x) => x.fen > 0), (x) => x.fen),
        o = -sum(bills.where((x) => x.fen < 0), (x) => x.fen);
    void drill([int dir = 0, String cat = '']) =>
        open(c, Ledger(direction: dir, from: start, to: end, category: cat));
    final cats = <String, int>{}, ranks = <String, int>{};
    void add(String k, int v) => ranks[k] = (ranks[k] ?? 0) + v;
    for (final x in bills) {
      if ((x.fen > 0) == (group == '收入来源'))
        cats[x.category] = (cats[x.category] ?? 0) + x.fen.abs();
      if (ranking == '品牌' &&
          x.fen < 0 &&
          ['device', 'roll'].contains(x.source.kind))
        add(x.source.text('brand'), -x.fen);
    }
    if (ranking == '销售' || ranking == '利润') {
      for (final a in b.allocations.where((a) => inside(a.sale.day))) {
        add(a.job.text('work'), ranking == '销售' ? a.revenue : a.profit);
      }
    }
    for (final j in jobs) {
      if (ranking == '耗材') {
        for (final u in j.uses) {
          add(u['roll'], u['mg']);
        }
      }
      if (ranking == '设备') add(j.text('device'), j.n('minutes'));
    }
    final ordered = ranks.keys.toList()
      ..sort((x, y) => ranks[y]!.compareTo(ranks[x]!));
    final keys = cats.keys.toList()
      ..sort((x, y) => cats[y]!.compareTo(cats[x]!));
    final colors = [
      c.colors.primary,
      const Color(0xffeaba62),
      green,
      const Color(0xff9683d0),
      const Color(0xff599ed3),
      const Color(0xffe797a1),
      const Color(0xff8f9291),
    ];
    final trend = <String, List<int>>{};
    if (bills.isNotEmpty) {
      final first = DateTime.parse(start.isEmpty ? bills.last.day : start),
          last = DateTime.parse(end);
      final byDay = first.year == last.year && first.month == last.month;
      for (
        DateTime d = byDay ? first : DateTime(first.year, first.month);
        !d.isAfter(last);
        d = byDay
            ? DateTime(d.year, d.month, d.day + 1)
            : DateTime(d.year, d.month + 1)
      ) {
        trend[ymd(d).substring(0, byDay ? 10 : 7)] = [0, 0];
      }
      for (final x in bills) {
        trend[x.day.substring(0, byDay ? 10 : 7)]![x.fen > 0 ? 1 : 0] += x.fen
            .abs();
      }
    }
    final ok = sum(jobs, (j) => j.n('ok')),
        fail = sum(jobs, (j) => j.n('fail'));
    return ListView(
      padding: const EdgeInsets.fromLTRB(17, 14, 17, 26),
      children: [
        Row(
          children: [
            Expanded(child: heading('统计', size: 25)),
            TextButton.icon(
              onPressed: drill,
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('账单'),
            ),
          ],
        ),
        gap,
        pills(['全部', '年度', '月度', '自定义'], range, (v) async {
          if (v == '自定义') {
            final t = await dates(c);
            if (t == null || !mounted) return;
            picked = t;
          }
          setState(() {
            range = v;
            anchor = DateTime.now();
          });
        }),
        if (range != '全部')
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (range != '自定义')
                IconButton(
                  onPressed:
                      anchor.year > 1970 || range == '月度' && anchor.month > 1
                      ? () => shift(-1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
              Flexible(child: caption('$start 至 $end')),
              if (range != '自定义')
                IconButton(
                  onPressed: end.compareTo(todayString()) < 0
                      ? () => shift(1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
            ],
          ),
        gap,
        panel(
          c,
          column([
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: drill,
                    child: column([
                      caption('净现金流（元）  ›'),
                      number(formatMoney(i - o, symbol: false), size: 28),
                    ]),
                  ),
                ),
                columnMini(formatPercent(i, o), '回血率'),
              ],
            ),
            gap,
            progress(i, o),
            gap,
            pair(
              InkWell(
                onTap: () => drill(-1),
                child: column([caption('↗ 支出'), number(formatMoney(o))]),
              ),
              InkWell(
                onTap: () => drill(1),
                child: column([
                  caption('↙ 收入'),
                  number(formatMoney(i), color: green),
                ]),
              ),
            ),
          ]),
        ),
        gap,
        panel(
          c,
          column([
            Row(
              children: [
                Expanded(child: heading('收支趋势', size: 16)),
                Text('● 支出　', style: TextStyle(color: c.colors.primary)),
                const Text('● 收入', style: TextStyle(color: green)),
              ],
            ),
            gap,
            if (trend.isEmpty)
              empty('暂无收支')
            else ...[
              SizedBox(
                height: 144,
                child: CustomPaint(
                  painter: _Plot(
                    trend.values.toList(),
                    c.colors.primary,
                    c.muted,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: caption(trend.keys.first),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: caption(trend.keys.elementAt(trend.length ~/ 2)),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: caption(trend.keys.last),
                    ),
                  ),
                ],
              ),
            ],
          ]),
        ),
        gap,
        panel(
          c,
          column([
            pills(['支出分类', '收入来源'], group, (s) => setState(() => group = s)),
            gap,
            if (keys.isEmpty)
              empty('暂无记录')
            else
              Row(
                children: [
                  SizedBox.square(
                    dimension: 100,
                    child: CustomPaint(
                      painter: _Ring([for (final k in keys) cats[k]!], colors),
                    ),
                  ),
                  space,
                  Expanded(
                    child: column([
                      for (int j = 0; j < keys.length; j++)
                        InkWell(
                          onTap: () => drill(0, keys[j]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 10,
                                  color: colors[j % colors.length],
                                ),
                                const SizedBox(width: 4),
                                Expanded(child: caption(keys[j])),
                                Flexible(
                                  child: number(
                                    formatMoney(cats[keys[j]]!),
                                    size: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ]),
                  ),
                ],
              ),
          ]),
        ),
        section('打印表现'),
        panel(
          c,
          column([
            cell('打印成功率', formatPercent(ok, ok + fail)),
            cell('成功 / 失败', '$ok / $fail 件'),
            cell(
              '整批失败损失',
              formatMoney(
                sum(
                  jobs.where((j) => j.n('ok') == 0),
                  (j) => b.production[j.id]!,
                ),
              ),
            ),
          ]),
        ),
        section('排行榜'),
        pills(
          ['耗材', '品牌', '设备', '销售', '利润'],
          ranking,
          (v) => setState(() => ranking = v),
        ),
        gap,
        panel(
          c,
          column([
            caption(
              {
                '耗材': '实际消耗 · 含失败',
                '品牌': '购买金额',
                '设备': '使用时长',
                '销售': '已收成交额',
                '利润': '已售净利润',
              }[ranking]!,
            ),
            if (ranks.isEmpty) empty('暂无数据'),
            for (final k in ordered)
              cell(
                ranking == '品牌' ? k : b.records[k]!.name,
                ranking == '耗材'
                    ? formatGrams(ranks[k]!)
                    : ranking == '设备'
                    ? '${ranks[k]} 分钟'
                    : formatMoney(ranks[k]!),
                tap: ranking == '品牌' ? null : () => detail(c, b.records[k]!),
              ),
          ]),
        ),
      ],
    );
  }
}

class _Plot extends CustomPainter {
  final List<List<int>> data;
  final Color accent, muted;
  _Plot(this.data, this.accent, this.muted);
  @override
  void paint(Canvas canvas, Size s) {
    final peak = data.expand((x) => x).fold<int>(1, math.max);
    for (final v in [0, .5, 1]) {
      final y = (s.height - 20) * (1 - v) + 9;
      final text = TextPainter(
        text: TextSpan(
          text: (peak * v / 100).toStringAsFixed(0),
          style: TextStyle(color: muted, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(0, y - 6));
      canvas.drawLine(
        Offset(43, y),
        Offset(s.width, y),
        Paint()..color = muted.withValues(alpha: .16),
      );
    }
    for (int j = 0; j < 2; j++) {
      final pen = Paint()
        ..strokeWidth = 2
        ..color = j == 0 ? accent : green;
      Offset? prev;
      for (int i = 0; i < data.length; i++) {
        final pt = Offset(
          44 + (s.width - 48) * i / math.max(1, data.length - 1),
          9 + (s.height - 20) * (1 - data[i][j] / peak),
        );
        if (prev != null) canvas.drawLine(prev, pt, pen);
        if (data.length < 45) canvas.drawCircle(pt, 3, pen);
        prev = pt;
      }
    }
  }

  @override
  bool shouldRepaint(_Plot old) => true;
}

class _Ring extends CustomPainter {
  final List<int> values;
  final List<Color> colors;
  _Ring(this.values, this.colors);
  @override
  void paint(Canvas canvas, Size size) {
    final total = sum(values, (x) => x);
    double angle = -math.pi / 2;
    for (int j = 0; j < values.length; j++) {
      final sweep = 2 * math.pi * values[j] / total;
      canvas.drawArc(
        (Offset.zero & size).deflate(9),
        angle,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16
          ..color = colors[j % colors.length],
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_Ring old) => true;
}
