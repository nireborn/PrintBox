part of 'pages.dart';

Color pigment(Entry e) =>
    Color(0xff000000 | int.parse(e.text('color').substring(1), radix: 16));

class Artwork extends ConsumerWidget {
  final Entry record;
  final double height;
  final int index;
  const Artwork(this.record, {this.height = 120, this.index = 0, super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final e = record;
    Widget fallback() => Icon(
      e.tool
          ? Icons.handyman_outlined
          : e.accessory
          ? Icons.build_outlined
          : Icons.view_in_ar_outlined,
      color: c.colors.primary,
      size: math.min(46, height * .7),
    );
    Widget image;
    if (e.photos.isNotEmpty) {
      image = ref
          .watch(photoProvider(e.photos[index]))
          .when(
            data: (data) => Image.memory(
              data,
              fit: BoxFit.cover,
              cacheWidth: height > 200 ? 1200 : 520,
              errorBuilder: (_, _, _) => fallback(),
            ),
            error: (_, _) => fallback(),
            loading: () => const Center(child: CircularProgressIndicator()),
          );
    } else if (e.paint) {
      image = Icon(
        Icons.palette,
        color: pigment(e),
        shadows: const [Shadow(color: Colors.black26, blurRadius: 4)],
        size: height * .68,
      );
    } else if (e.kind == 'roll') {
      final p = pigment(e);
      List<double> channel(double v) => [v, 1 - v, 0, 0, 0];
      image = ColorFiltered(
        colorFilter: ColorFilter.matrix([
          ...channel(p.r),
          ...channel(p.g),
          ...channel(p.b),
          0,
          0,
          0,
          1,
          0,
        ]),
        child: Image.asset('assets/spool.webp', fit: BoxFit.contain),
      );
    } else if (e.kind == 'device' && e.inventoryTab == 0) {
      image = Image.asset('assets/printer.webp', fit: BoxFit.contain);
    } else {
      image = fallback();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        height: height,
        color: e.photos.isEmpty && e.kind == 'work' ? c.soft : null,
        child: image,
      ),
    );
  }
}

class Library extends ConsumerStatefulWidget {
  final bool works;
  final int tab;
  final ValueChanged<int>? onTab;
  const Library({this.onTab, this.works = false, this.tab = 1, super.key});
  @override
  ConsumerState<Library> createState() => _LibraryState();
}

class _LibraryState extends ConsumerState<Library> {
  int get tab => widget.tab;
  @override
  void didUpdateWidget(Library oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != tab) clear();
  }

  bool search = false, grid = true, showPaint = false;
  String filter = '全部',
      query = '',
      sort = '最近添加',
      brand = '全部',
      color = '全部',
      state = '全部';
  int? minMg, maxMg;
  void clear() {
    filter = brand = color = state = '全部';
    query = '';
    search = false;
    minMg = maxMg = null;
    sort = '最近添加';
  }

  Future<void> selectFilters(Iterable<Entry> all) async {
    final r = tab == 1 && !widget.works;
    final sorts = [
      '最近添加',
      '最近日期',
      if (!widget.works) ...['价格从高到低', '品牌'],
      if (r) ...['材质', '颜色', '余量从少到多', '余量从多到少'],
    ];
    var s = sort, br = brand, cl = color, st = state;
    final lo = TextEditingController(
          text: minMg == null ? '' : formatGrams(minMg!, unit: false),
        ),
        hi = TextEditingController(
          text: maxMg == null ? '' : formatGrams(maxMg!, unit: false),
        );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, refresh) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18,
              18 + MediaQuery.viewInsetsOf(c).bottom,
            ),
            child: column([
              heading('筛选与排序'),
              gap,
              drop('排序', s, sorts, (v) => refresh(() => s = v)),
              gap,
              if (!widget.works) ...[
                drop(
                  '品牌',
                  br,
                  {
                    '全部',
                    ...all
                        .map((x) => x.text('brand'))
                        .where((e) => e.isNotEmpty),
                  }.toList(),
                  (v) => refresh(() => br = v),
                ),
                gap,
              ],
              if (r) ...[
                drop(
                  '颜色',
                  cl,
                  {'全部', ...all.map((x) => x.name)}.toList(),
                  (v) => refresh(() => cl = v),
                ),
                gap,
                pair(
                  TextField(
                    controller: lo,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '至少余 g'),
                  ),
                  TextField(
                    controller: hi,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '最多余 g'),
                  ),
                ),
                gap,
              ] else if (!widget.works) ...[
                drop('状态', st, [
                  '全部',
                  '在用',
                  '闲置',
                  '已出售',
                  '报废',
                ], (v) => refresh(() => st = v)),
                gap,
              ],
              pair(
                TextButton(
                  onPressed: () {
                    setState(clear);
                    Navigator.pop(c);
                  },
                  child: const Text('清空筛选'),
                ),
                FilledButton(
                  onPressed: () {
                    int? grams(String v) => v.trim().isEmpty
                        ? null
                        : v.trim() == '0'
                        ? 0
                        : gramsToMg(v);
                    try {
                      final l = grams(lo.text), h = grams(hi.text);
                      check(l == null || h == null || l <= h, '请核对重量范围');
                      setState(() {
                        sort = s;
                        brand = br;
                        color = cl;
                        state = st;
                        minMg = l;
                        maxMg = h;
                      });
                      Navigator.pop(c);
                    } catch (e) {
                      notify(c, e);
                    }
                  },
                  child: const Text('应用'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bookProvider.select((b) => b.painting), (_, enabled) {
      if (!enabled && !widget.works) {
        setState(() {
          showPaint = false;
          if (tab == 1) clear();
        });
      }
    });
    final b = ref.watch(bookProvider), w = widget.works, c = context;
    final r = !w && tab == 1;
    final paint = r && b.painting && showPaint;
    final all = b
        .of(
          w
              ? 'work'
              : r
              ? 'roll'
              : 'device',
        )
        .where((e) => w || e.inventoryTab == tab && e.paint == paint);
    final choices = {
      '全部',
      if (w) ...purposes else if (r) ...['低库存', '已用尽'],
      if (!paint) ...all.map((e) => e.type),
    }.toList();
    final rows = all
        .where(
          (e) =>
              (filter == '全部' ||
                  filter == e.type ||
                  filter == '低库存' && b.low(e) ||
                  filter == '已用尽' && b.left(e) == 0) &&
              (state == '全部' || e.text('state') == state) &&
              (brand == '全部' || e.text('brand') == brand) &&
              (color == '全部' || e.name == color) &&
              (minMg == null || b.left(e) >= minMg!) &&
              (maxMg == null || b.left(e) <= maxMg!) &&
              [
                e.name,
                e.type,
                e.text('brand'),
                e.text('model'),
                e.text('color'),
                e.text('location'),
                e.text('note'),
              ].join(' ').toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    rows.sort(
      (x, y) => switch (sort) {
        '品牌' => x.text('brand').compareTo(y.text('brand')),
        '颜色' => x.name.compareTo(y.name),
        '材质' => x.type.compareTo(y.type),
        '最近日期' => y.day.compareTo(x.day),
        '价格从高到低' => y.price.compareTo(x.price),
        '余量从少到多' => b.left(x).compareTo(b.left(y)),
        '余量从多到少' => b.left(y).compareTo(b.left(x)),
        _ => y.id.compareTo(x.id),
      },
    );
    void add() => edit(
      c,
      w
          ? 'work'
          : r
          ? 'roll'
          : 'device',
      initial: {
        if (!w && tab == 2) 'type': '喷嘴',
        if (!w && tab == 3) 'type': '工具',
        if (paint) 'type': '颜料',
      },
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(17, 13, 17, 28),
      children: [
        Row(
          children: [
            Expanded(child: heading(w ? '作品集' : '我的库存', size: 25)),
            IconButton(
              tooltip: '搜索',
              onPressed: () => setState(() {
                query = '';
                search = !search;
              }),
              icon: const Icon(Icons.search),
            ),
            if (w)
              IconButton(
                tooltip: '切换布局',
                onPressed: () => setState(() => grid = !grid),
                icon: Icon(grid ? Icons.list : Icons.grid_view),
              ),
            IconButton(
              tooltip: '筛选排序',
              onPressed: () => selectFilters(all),
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        gap,
        if (search) ...[
          TextField(
            autofocus: true,
            onChanged: (v) => setState(() => query = v),
            decoration: const InputDecoration(labelText: '搜索名称、品牌、型号、材质…'),
          ),
          gap,
        ],
        if (!w) ...[
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('设备')),
              ButtonSegment(value: 1, label: Text('耗材')),
              ButtonSegment(value: 2, label: Text('配件')),
              ButtonSegment(value: 3, label: Text('工具')),
            ],
            selected: {tab},
            onSelectionChanged: (v) => widget.onTab?.call(v.first),
          ),
          gap,
        ],
        if (r && b.painting) ...[
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('材料')),
              ButtonSegment(value: true, label: Text('颜料')),
            ],
            selected: {showPaint},
            onSelectionChanged: (v) => setState(() {
              showPaint = v.first;
              clear();
            }),
          ),
          gap,
        ],
        pills(choices, filter, (v) => setState(() => filter = v)),
        Row(
          children: [
            Expanded(
              child: caption(
                r
                    ? '${rows.length} ${paint ? '件' : '卷'} · 剩余 ${formatGrams(sum(rows, b.left))}'
                    : w
                    ? '${rows.length} 款 · ${sum(rows, (e) => sum(b.jobs(e.id), (j) => j.n("ok")))} 件成功'
                    : '共 ${rows.length} 件',
              ),
            ),
            TextButton.icon(
              onPressed: add,
              icon: const Icon(Icons.add, size: 17),
              label: Text(
                w
                    ? '添加作品'
                    : r
                    ? (paint
                          ? '添加颜料'
                          : b.painting
                          ? '添加材料'
                          : '添加耗材')
                    : tab == 3
                    ? '添加工具'
                    : tab == 2
                    ? '添加配件'
                    : '添加设备',
              ),
            ),
          ],
        ),
        if (rows.isEmpty) ...[
          empty(all.isEmpty ? '从第一条记录开始收藏' : '没有匹配的记录'),
          if (all.isNotEmpty)
            TextButton(
              onPressed: () => setState(clear),
              child: const Text('清除筛选'),
            ),
        ] else if (grid && (w || r))
          LayoutBuilder(
            builder: (_, constraints) {
              final width = (constraints.maxWidth - 12) / 2;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final e in rows)
                    SizedBox(
                      width: width,
                      child: panel(
                        c,
                        r
                            ? column([
                                Row(
                                  children: [
                                    Expanded(
                                      child: caption(
                                        '${e.text("brand")} · ${e.type}',
                                      ),
                                    ),
                                    if (b.low(e) || b.left(e) == 0)
                                      Text(
                                        b.low(e) ? '低库存' : '用尽',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: c.colors.primary,
                                        ),
                                      ),
                                  ],
                                ),
                                gap,
                                Artwork(e, height: width * .63),
                                gap,
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 6,
                                      backgroundColor: pigment(e),
                                    ),
                                    space,
                                    Expanded(
                                      child: Text(
                                        e.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                gap,
                                progress(
                                  b.left(e),
                                  e.n('weight'),
                                  color: pigment(e),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    Expanded(
                                      child: number(
                                        formatGrams(b.left(e)),
                                        size: 14,
                                      ),
                                    ),
                                    caption(
                                      formatPercent(b.left(e), e.n('weight')),
                                    ),
                                  ],
                                ),
                              ])
                            : column([
                                Artwork(e, height: width),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: column([
                                    Text(
                                      e.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    caption(
                                      '${e.type} · ${sum(b.jobs(e.id), (j) => j.n("ok"))} 件',
                                    ),
                                  ]),
                                ),
                              ]),
                        tap: () => detail(c, e),
                        padding: r ? 12 : 0,
                      ),
                    ),
                ],
              );
            },
          )
        else
          for (final e in rows) ...[
            panel(
              c,
              column([
                Row(
                  children: [
                    SizedBox(width: 82, child: Artwork(e, height: 84)),
                    space,
                    Expanded(
                      child: column([
                        heading(e.name, size: 16),
                        caption(
                          w
                              ? '${e.type} · ${e.day}'
                              : '${e.type} · ${e.text("state")}',
                        ),
                        if (!w) ...[
                          gap,
                          number(formatMoney(e.price), size: 17),
                        ],
                      ]),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                if (!w && e.type == categories.first) ...[
                  gap,
                  caption(
                    '净收益回本 ${formatPercent(sum(b.earnings(e.id), (a) => a.profit), e.price)}',
                  ),
                  progress(sum(b.earnings(e.id), (a) => a.profit), e.price),
                ],
              ]),
              tap: () => detail(c, e),
            ),
            gap,
          ],
      ],
    );
  }
}

class Details extends ConsumerWidget {
  final String id;
  const Details(this.id, {super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final b = ref.watch(bookProvider), e = b.records[id];
    if (e == null) return Scaffold(appBar: AppBar(), body: empty('该条记录已删除'));
    final assets = b.earnings(id),
        earned = sum(assets, (a) => a.profit),
        jobs = b.jobs(id);
    final d = e.kind == 'device', r = e.kind == 'roll', w = e.kind == 'work';
    final days = heldDays(
      e.day,
      d && ['已出售', '报废'].contains(e.text('state')) ? e.text('exit') : null,
    );
    Widget linked(Entry x) => cell(
      '${x.day} · ${b.title(x)}',
      x.kind == 'job'
          ? '成功 ${x.n("ok")} 件'
          : x.kind == 'adjust'
          ? formatGrams(x.n('delta'))
          : formatMoney(x.price),
      tap: () => detail(c, x),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(b.title(e)),
        actions: [
          IconButton(
            tooltip: '编辑',
            onPressed: () => edit(c, e.kind, original: e),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(17),
        children: [
          if (d || r || w || e.photos.isNotEmpty) ...[
            SizedBox(
              height: 254,
              child: PageView.builder(
                itemCount: math.max(1, e.photos.length),
                itemBuilder: (_, i) =>
                    InteractiveViewer(child: Artwork(e, height: 254, index: i)),
              ),
            ),
            if (e.photos.length > 1)
              Center(child: caption('左右滑动 · 共 ${e.photos.length} 张')),
            gap,
          ],
          panel(
            c,
            column([
              heading(b.title(e)),
              caption('${e.day}　${e.type}'),
              if (!w && e.kind != 'job')
                cell(d || r ? '购买价格' : '金额', formatMoney(e.price)),
              for (final k in {
                'brand': '品牌',
                'model': '型号',
                'state': '状态',
                'channel': '渠道',
                'source': '模型来源',
                'url': '模型链接',
                'location': '存放位置',
                'opened': '是否开封',
                'color': '色号',
                'note': '备注',
              }.entries)
                if (e.text(k.key).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: SelectableText('${k.value}　${e.text(k.key)}'),
                  ),
              if (d) ...[
                cell('持有天数', '$days 天'),
                cell(
                  '日均成本',
                  formatMoney(
                    roundDiv(BigInt.from(e.price), BigInt.from(days)),
                  ),
                ),
                cell('额定功率', '${e.n("watts")} W'),
                if (e.text('state') == '已出售')
                  cell(e.text('exit'), formatMoney(e.n('resale'))),
                if (e.type == categories.first) ...[
                  cell('关联作品收入', formatMoney(sum(assets, (a) => a.revenue))),
                  cell('已售净收益', formatMoney(earned)),
                  cell('回本进度', formatPercent(earned, e.price)),
                  progress(earned, e.price),
                  gap,
                  caption('已售净收益 ÷ 买价。扣除已售生产成本和销售费用，未扣除机器买价、折旧或残值。整批失败单列损耗。'),
                ],
              ],
              if (r) ...[
                cell(
                  '剩余 / 初始',
                  '${formatGrams(b.left(e))} / ${formatGrams(e.n("weight"))}',
                ),
                progress(b.left(e), e.n('weight'), color: pigment(e)),
                cell(
                  e.paint ? '上色消耗' : '打印消耗',
                  formatGrams(b.consumed[id] ?? 0),
                ),
                cell(
                  '每克成本',
                  '¥${(e.price * 10 / e.n("weight")).toStringAsFixed(4)}',
                ),
                cell('剩余价值', formatMoney(b.stockValue[id]!)),
              ],
              if (w) ...[
                cell(
                  '成功 / 失败',
                  '${sum(jobs, (j) => j.n("ok"))} / ${sum(jobs, (j) => j.n("fail"))} 件',
                ),
                cell('可售件数', '${sum(jobs, b.available)} 件'),
                cell(
                  '生产总成本',
                  formatMoney(sum(jobs, (j) => b.production[j.id]!)),
                ),
                cell('已售收入', formatMoney(sum(assets, (a) => a.revenue))),
                cell('已售利润', formatMoney(earned)),
              ],
              if (e.text('work').isNotEmpty)
                cell(
                  '关联作品',
                  b.get(e.text('work'), 'work').name,
                  tap: () => detail(c, b.get(e.text('work'), 'work')),
                ),
              if (e.kind == 'job') ...[
                cell(
                  '打印机',
                  b.get(e.text('device'), 'device').name,
                  tap: () => detail(c, b.get(e.text('device'), 'device')),
                ),
                cell('打印时长', '${e.n("minutes")} 分钟'),
                cell('成功 / 失败', '${e.n("ok")} / ${e.n("fail")} 件'),
                for (final m in e.uses)
                  cell(
                    '${b.get(m["roll"], "roll").name} · 损耗 ${formatGrams(m["waste"] ?? 0)}',
                    formatGrams(m['mg']),
                    tap: () => detail(c, b.get(m['roll'], 'roll')),
                  ),
                cell('材料', formatMoney(b.materialCost[id]!)),
                cell('电费', formatMoney(e.n('power'))),
                cell('配件与其他', formatMoney(e.n('parts') + e.n('other'))),
                cell(
                  e.n('ok') == 0 ? '整批失败损失' : '生产成本',
                  formatMoney(b.production[id]!),
                ),
              ],
              if (e.kind == 'sale') ...[
                cell('售出数量', '${e.n("qty")} 件'),
                cell('已售生产成本', formatMoney(sum(assets, (a) => a.cost))),
                cell('销售费用', formatMoney(sum(assets, (a) => a.fees))),
                cell('利润', formatMoney(earned)),
                for (final a in assets) linked(a.job),
              ],
              if (e.kind == 'adjust') cell('重量变化', formatGrams(e.n('delta'))),
            ]),
          ),
          if (w || d || r) ...[
            section('关联记录'),
            for (final x
                in b.records.values
                    .where(
                      (x) =>
                          x.kind != 'setting' &&
                          (x.text('work') == id ||
                              x.text('device') == id ||
                              x.text('roll') == id ||
                              x.uses.any((m) => m['roll'] == id)),
                    )
                    .toList()
                  ..sort((a, b) => b.day.compareTo(a.day)))
              linked(x),
          ],
          if (d || r || w || e.kind == 'sale' || e.kind == 'job')
            cell('相关现金账单', '查看', tap: () => open(c, Ledger(source: id))),
        ],
      ),
      bottomNavigationBar: w || r || d && e.type == categories.first
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: w
                    ? pair(
                        FilledButton.tonal(
                          onPressed: () =>
                              edit(c, 'job', initial: {'work': id}),
                          child: const Text('追加打印'),
                        ),
                        FilledButton(
                          onPressed: () =>
                              edit(c, 'sale', initial: {'work': id}),
                          child: const Text('记录出售'),
                        ),
                      )
                    : r
                    ? pair(
                        FilledButton.tonal(
                          onPressed: () =>
                              edit(c, 'adjust', initial: {'roll': id}),
                          child: const Text('盘点 / 转卖'),
                        ),
                        FilledButton(
                          onPressed: () =>
                              edit(c, 'work', initial: {'roll': id}),
                          child: Text(e.paint ? '用于作品' : '用这卷打印'),
                        ),
                      )
                    : FilledButton(
                        onPressed: () =>
                            edit(c, 'work', initial: {'device': id}),
                        child: const Text('记录打印'),
                      ),
              ),
            )
          : null,
    );
  }
}
