part of 'pages.dart';

Widget drop(
  String label,
  String value,
  List<String> choices,
  ValueChanged<String> change, {
  Map<String, String>? names,
}) => DropdownButtonFormField<String>(
  key: ValueKey('$label/$value'),
  initialValue: choices.contains(value) ? value : null,
  isExpanded: true,
  decoration: InputDecoration(labelText: label),
  items: [
    for (final k in choices.toSet())
      DropdownMenuItem(
        value: k,
        child: Text(names?[k] ?? k, overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: (v) {
    if (v != null) change(v);
  },
);

class Editor extends ConsumerStatefulWidget {
  final String kind;
  final Entry? original;
  final Fields initial;
  const Editor(this.kind, {super.key, this.original, this.initial = const {}});
  @override
  ConsumerState<Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<Editor> {
  late final Book b = ref.read(bookProvider);
  late final Entry? original = widget.original;
  late final String kind = widget.kind;
  late final Fields f = {...widget.initial, ...?original?.data};
  final controls = <String, TextEditingController>{};
  final media = <String, Uint8List>{};
  late final List<String> photos = original?.photos ?? [];
  final List<Fields> usage = [];
  bool busy = false, firstRun = false, dirty = false;
  String message = '';
  String str(String key) => f[key] as String? ?? '';
  String val(String k) => controls[k]?.text.trim() ?? str(k);
  String get day => str('day');
  bool get income => str('direction') == 'in';
  List<Entry> get printers =>
      b.of('device').where((d) => d.type == categories.first).toList();
  bool get tool => kind == 'device' && str('type') == '工具';
  bool _weightEdited = false;
  bool get paint => kind == 'roll' && str('type') == '颜料';
  List<Entry> get rolls => b
      .of('roll')
      .where(
        (r) =>
            b.visible(r) ||
            (original?.uses.any((u) => u['roll'] == r.id) ?? false),
      )
      .toList();
  bool get hasRun => kind == 'job' || kind == 'work' && firstRun;
  @override
  void initState() {
    super.initState();
    f['day'] ??= todayString();
    f['state'] ??= '在用';
    f['exit'] ??= todayString();
    f['opened'] ??= '未开封';
    f['color'] ??= '#FF7733';
    f['direction'] ??= 'out';
    f['type'] ??= switch (kind) {
      'device' => categories.first,
      'roll' => 'PLA',
      'work' => '自用',
      'adjust' => '盘亏',
      'cash' => income ? incomes.first : expenses.first,
      _ => '',
    };
    if (kind == 'work' || kind == 'job') {
      f['device'] ??= printers.firstOrNull?.id ?? '';
      firstRun =
          kind == 'work' &&
          original == null &&
          printers.isNotEmpty &&
          rolls.isNotEmpty;
      for (final u in original?.uses ?? <Fields>[]) {
        usage.add({
          'roll': u['roll'],
          'mg': formatGrams(u['mg'], unit: false),
          'waste': formatGrams(u['waste'] ?? 0, unit: false),
        });
      }
      if (usage.isEmpty && rolls.isNotEmpty)
        usage.add({
          'roll': f['roll'] ?? rolls.first.id,
          'mg': '',
          'waste': '0',
        });
    }
    f['job'] ??= '';
    f['work'] ??= '';
    if (kind == 'roll' && original != null) {
      f['remaining'] = original!.n('weight') - original!.n('initialLoss');
    }
    if (kind == 'adjust' && original != null)
      f['amountMg'] = original!.n('delta').abs();
  }

  @override
  void dispose() {
    for (final v in controls.values) {
      v.dispose();
    }
    super.dispose();
  }

  void set(String k, dynamic v) {
    setState(() {
      dirty = true;
      if (kind == 'roll' &&
          k == 'type' &&
          !_weightEdited &&
          original == null &&
          (v == '颜料') != paint) {
        final weight = controls['weight'];
        if (weight != null && weight.text == (paint ? '' : '1000')) {
          weight.text = paint ? '1000' : '';
        }
      }
      f[k] = v;
    });
  }

  TextEditingController ctrl(
    String key, {
    String initial = '',
    String mode = 'text',
  }) => controls.putIfAbsent(key, () {
    final value = f[key];
    return TextEditingController(
      text: value == null
          ? initial
          : mode == 'fen'
          ? inputYuan(value)
          : mode == 'mg'
          ? formatGrams(value, unit: false)
          : value.toString(),
    );
  });
  Widget field(
    String key,
    String label, {
    String initial = '',
    String mode = 'text',
    bool multi = false,
    VoidCallback? onChange,
  }) {
    return TextField(
      controller: ctrl(key, initial: initial, mode: mode),
      onChanged: (_) {
        if (!dirty) setState(() => dirty = true);
        onChange?.call();
      },
      minLines: multi ? 2 : 1,
      maxLines: multi ? 4 : 1,
      keyboardType: mode == 'text'
          ? (multi ? TextInputType.multiline : TextInputType.text)
          : const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      textInputAction: multi ? TextInputAction.newline : TextInputAction.next,
    );
  }

  Widget cost(String key, String label) => field(key, '$label（元）', mode: 'fen');
  Widget choice(
    String k,
    String title,
    List<String> list, {
    Map<String, String>? names,
  }) => drop(title, str(k), list, (v) => set(k, v), names: names);
  Widget date(String key, String title) => ListTile(
    tileColor: context.colors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    leading: const Icon(Icons.calendar_month_outlined),
    title: Text(title),
    trailing: Text(str(key)),
    onTap: () async {
      final t = await showDatePicker(
        context: context,
        initialDate: DateTime.parse(str(key)),
        firstDate: DateTime(1970),
        lastDate: DateTime.now(),
      );
      if (t != null) set(key, t.toIso8601String().substring(0, 10));
    },
  );
  Future<void> addPhoto() async {
    try {
      final data = await PhoneFiles.pick(photo: true);
      if (data != null && mounted) {
        final k = newId();
        setState(() {
          dirty = true;
          media[k] = data;
          photos.add(k);
        });
      }
    } catch (e) {
      if (mounted) notify(context, e);
    }
  }

  Widget photoEditor() => Wrap(
    spacing: 9,
    runSpacing: 8,
    children: [
      for (final id in photos)
        GestureDetector(
          onTap: () => setState(() {
            dirty = true;
            photos.remove(id);
            photos.insert(0, id);
          }),
          child: Stack(
            children: [
              SizedBox(
                width: 82,
                height: 82,
                child: media[id] != null
                    ? Image.memory(media[id]!, fit: BoxFit.cover)
                    : Artwork(
                        original!,
                        height: 82,
                        index: original!.photos.indexOf(id),
                      ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() {
                    dirty = true;
                    photos.remove(id);
                    media.remove(id);
                  }),
                  icon: const Icon(Icons.close, size: 16),
                ),
              ),
            ],
          ),
        ),
      if (photos.length < 12)
        OutlinedButton.icon(
          onPressed: addPhoto,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(photos.isEmpty ? '添加照片' : '继续添加 · 点图设封面'),
        ),
    ],
  );
  Widget payment(String key, String label) {
    final choices = {
      for (final x in b.of('cash').where((e) => e.text('direction') == 'out'))
        x.id: '${x.day} ${x.type} ${formatMoney(x.price)}',
    };
    return column([
      cost(key, label),
      if (choices.isNotEmpty) ...[
        const SizedBox(height: 5),
        choice(
          '${key}Link',
          '$label来源',
          ['', ...choices.keys],
          names: {'': '本次实付', ...choices},
        ),
      ],
    ]);
  }

  List<Widget> printFields() {
    if (rolls.isEmpty || printers.isEmpty) return [empty('请先在库存里添加打印机和耗材')];
    final names = {
      for (final r in rolls)
        r.id: '${r.name} · ${r.type} · 余 ${formatGrams(b.left(r))}',
    };
    return [
      choice(
        'device',
        '使用的打印机',
        printers.map((e) => e.id).toList(),
        names: {for (final d in printers) d.id: d.name},
      ),
      for (final u in usage)
        Container(
          key: ObjectKey(u),
          child: column([
            Row(
              children: [
                Expanded(
                  child: drop(
                    '耗材',
                    u['roll'],
                    names.keys.toList(),
                    (v) => setState(() {
                      dirty = true;
                      u['roll'] = v;
                    }),
                    names: names,
                  ),
                ),
                if (usage.length > 1)
                  IconButton(
                    onPressed: () => setState(() {
                      dirty = true;
                      usage.remove(u);
                    }),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
              ],
            ),
            gap,
            pair(forUse(u, 'mg', '总用量 g'), forUse(u, 'waste', '其中失败 g')),
          ]),
        ),
      OutlinedButton.icon(
        onPressed: () => setState(
          () => usage.add({'roll': rolls.first.id, 'mg': '', 'waste': '0'}),
        ),
        icon: const Icon(Icons.add),
        label: const Text('再加一种'),
      ),
      pair(
        field('ok', '成功件数', mode: 'int', initial: '1'),
        field('fail', '失败件数', mode: 'int', initial: '0'),
      ),
      pair(
        field('minutes', '打印分钟', mode: 'int', initial: '60'),
        field('reserved', '自用 / 赠送件数', mode: 'int', initial: '0'),
      ),
      caption('总用量包含失败和支撑。已留用的成品不参与出售。'),
      payment('power', '电费'),
      TextButton.icon(
        onPressed: () {
          try {
            final int rate = b.settings.data['rate'] ?? 58;
            final estimate = roundDiv(
              BigInt.from(b.get(str('device'), 'device').n('watts')) *
                  BigInt.from(integer('minutes')) *
                  BigInt.from(rate),
              BigInt.from(60000),
            );
            showDialog<void>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('估算电费'),
                content: Text(
                  '额定功率 × 时长 × 电价，约 ${formatMoney(estimate)}。请核对实际费用，确认后入账。',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () {
                      ctrl('power').text = inputYuan(estimate);
                      dirty = true;
                      Navigator.pop(c);
                    },
                    child: const Text('确认填入'),
                  ),
                ],
              ),
            );
          } catch (e) {
            notify(context, e);
          }
        },
        icon: const Icon(Icons.bolt),
        label: const Text('根据功率与默认电价估算'),
      ),
      payment('parts', '配件成本'),
      payment('other', '其他成本'),
      caption('已有账单请选择分摊来源，避免重复记账。'),
    ];
  }

  Widget forUse(Fields u, String key, String label) => TextFormField(
    initialValue: u[key],
    decoration: InputDecoration(labelText: label),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: (s) {
      if (!dirty) setState(() => dirty = true);
      u[key] = s;
    },
  );
  List<Widget> fields() {
    final isNew = original == null;
    final brands = b.options(
      'brands',
      b.records.values
          .map((e) => e.text('brand'))
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList(),
    );
    final jobs = b.jobs(str('work'));
    return [
      if (kind != 'job') photoEditor(),
      if (['device', 'work', 'roll'].contains(kind))
        field(
          'name',
          kind == 'roll'
              ? '颜色名称'
              : tool
              ? '工具名称'
              : '${labels[kind]}名称',
        ),
      date('day', switch (kind) {
        'device' || 'roll' => '购买日期',
        'work' || 'job' => '制作日期',
        'sale' => '收款日期',
        _ => '交易日期',
      }),
      if (kind == 'work') ...[
        choice('type', '作品用途', purposes),
        field('source', '模型来源'),
        field('url', '模型链接'),
        if (isNew)
          SwitchListTile(
            title: const Text('同时记录首批打印'),
            subtitle: const Text('关闭后仅保存作品档案'),
            value: firstRun,
            onChanged: (v) => setState(() => firstRun = v),
          ),
      ],
      if (hasRun) ...printFields(),
      if (kind == 'device' || kind == 'roll') ...[
        choice(
          'type',
          kind == 'roll' ? '材质' : '分类',
          kind == 'roll'
              ? b
                    .options('materials', b.materialTypes)
                    .where(
                      (m) => m != '颜料' || b.painting || original?.paint == true,
                    )
                    .toList()
              : categories,
        ),
        field('brand', '品牌'),
        if (brands.isNotEmpty)
          pills(brands, '', (v) {
            ctrl('brand').text = v;
            dirty = true;
          }),
        if (kind == 'device') ...[
          field('model', '型号'),
          field('watts', '额定功率 W', mode: 'int'),
          choice('state', '状态', ['在用', '闲置', '已出售', '报废']),
          if (['已出售', '报废'].contains(str('state'))) date('exit', '退出日期'),
          if (str('state') == '已出售') cost('resale', '出售价格'),
        ] else ...[
          field('color', '颜色 HEX · #RRGGBB', onChange: () => setState(() {})),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final hex in [
                'FF7733',
                'F4E7CE',
                '82C7AE',
                'B398E5',
                '659BD4',
                '404245',
                'D94857',
                'F8CE44',
                'FFFFFF',
                '00827A',
                'C5986C',
                '777777',
              ])
                InkWell(
                  onTap: () => setState(() {
                    dirty = true;
                    ctrl('color').text = '#$hex';
                  }),
                  child: CircleAvatar(
                    radius: 17,
                    backgroundColor: Color(int.parse('FF$hex', radix: 16)),
                    child: val('color').toUpperCase() == '#$hex'
                        ? const Icon(Icons.check, color: Colors.black54)
                        : null,
                  ),
                ),
            ],
          ),
          pair(
            field(
              'weight',
              '初始净重 g',
              mode: 'mg',
              initial: paint ? '' : '1000',
              onChange: () => _weightEdited = true,
            ),
            field('remaining', '入库余重 g', mode: 'mg'),
          ),
          caption('余重留空代表全新未用。编辑入库余重仅校正购入时的状态。'),
          choice('opened', '开封状态', ['未开封', '已开封']),
          field('location', '存放位置'),
        ],
        cost('price', '单件买价'),
        if (isNew) field('count', '数量 · 分件建档', mode: 'int', initial: '1'),
        field('channel', '购买渠道'),
        caption('按单件分别建档，同时生成对应的现金支出。'),
      ],
      if (kind == 'adjust') ...[
        choice('type', '变动类型', ['盘亏', '盘盈', '转卖']),
        field('amountMg', '变动克数（正数）', mode: 'mg'),
        if (str('type') == '转卖') ...[
          cost('price', '成交价'),
          field('channel', '平台'),
        ],
      ],
      if (kind == 'sale') ...[
        choice(
          'job',
          '成品批次',
          ['', ...jobs.map((e) => e.id)],
          names: {
            '': '自动按先进先出分配',
            for (final j in jobs)
              j.id:
                  '${j.day} · ${b.get(j.text("device"), "device").name} · 可售 ${b.available(j)}',
          },
        ),
        field('qty', '售出件数', initial: '1', mode: 'int'),
        cost('price', '扣费前成交总额'),
        field('channel', '交易平台'),
        payment('pack', '包装费'),
        payment('ship', '运费'),
        payment('commission', '平台手续费'),
        caption('仅记录已收款的销售。原批次修改时将重新计算利润。'),
      ],
      if (kind == 'cash') ...[
        cost('price', income ? '收入金额' : '支出金额'),
        choice(
          'type',
          '分类',
          b.options(
            income ? 'incomes' : 'expenses',
            income ? incomes : expenses,
          ),
        ),
        field('channel', '交易平台'),
        choice(
          'work',
          '关联作品',
          ['', ...b.of('work').map((w) => w.id)],
          names: {'': '无', for (final w in b.of('work')) w.id: w.name},
        ),
        caption('手工补账不改变库存、成品或利润。购入请从设备或耗材添加，售出请从作品详情记录。'),
      ],
      field('note', '备注（选填）', multi: true),
    ];
  }

  int integer(String key, {int fallback = 0}) {
    final s = val(key);
    if (s.isEmpty) return fallback;
    final n = int.tryParse(s);
    check(n != null && n >= 0 && n <= 10000000, '请输入非负整数');
    return n!;
  }

  int fen(String key) {
    final raw = val(key);
    if (raw.isEmpty) return 0;
    final n = parseYuan(raw);
    check(n != null, '金额须为正数或零，最多两位小数');
    return n!;
  }

  Fields run(String work) {
    check(rolls.isNotEmpty && printers.isNotEmpty, '请先添加打印机和耗材');
    final merged = <String, Fields>{};
    for (final u in usage) {
      final mg = gramsToMg(u['mg']), raw = (u['waste'] as String).trim();
      final waste = raw.isEmpty || RegExp(r'^0+(\.0+)?$').hasMatch(raw)
          ? 0
          : gramsToMg(raw);
      check(waste <= mg, '失败用量不能超过总用量');
      final item = merged.putIfAbsent(
        u['roll'],
        () => {'roll': u['roll'], 'mg': 0, 'waste': 0},
      );
      item['mg'] += mg;
      item['waste'] += waste;
    }
    return {
      'work': work,
      'device': str('device'),
      'day': day,
      'uses': merged.values.toList(),
      for (final k in ['ok', 'fail', 'reserved', 'minutes']) k: integer(k),
      for (final k in ['parts', 'power', 'other']) k: fen(k),
      for (final k in ['partsLink', 'powerLink', 'otherLink']) k: str(k),
      'note': val('note'),
    };
  }

  List<Entry> buildEntries() {
    final v = <String, dynamic>{
      'day': day,
      'type': str('type'),
      'photos': photos,
      'note': val('note'),
    };
    int count = 1;
    if (kind == 'device' || kind == 'roll') {
      count = integer('count', fallback: 1);
      check(count >= 1 && count <= 100, '一次可添加 1–100 件');
      check(val('price').isNotEmpty, '请填写买价，赠品填 0');
      v.addAll({
        'group': original?.text('group') ?? newId(),
        'name': val('name'),
        'brand': val('brand').isEmpty ? '未知' : val('brand'),
        'channel': val('channel'),
        'price': fen('price'),
      });
      if (kind == 'device') {
        if (str('state') == '已出售') check(val('resale').isNotEmpty, '请填写出售价格');
        v.addAll({
          'model': val('model'),
          'state': str('state'),
          'watts': integer('watts'),
          'exit': str('exit'),
          'resale': str('state') == '已出售' ? fen('resale') : 0,
        });
      } else {
        final weight = gramsToMg(val('weight')), remaining = val('remaining');
        v.addAll({
          'weight': weight,
          'initialLoss':
              weight -
              (remaining.isEmpty
                  ? weight
                  : remaining == '0'
                  ? 0
                  : gramsToMg(remaining)),
          'location': val('location'),
          'color': val('color').toUpperCase(),
          'opened': str('opened'),
        });
      }
    } else if (kind == 'work') {
      v.addAll({
        'name': val('name'),
        'source': val('source'),
        'url': val('url'),
      });
    } else if (kind == 'job') {
      v.addAll(run(str('work')));
    } else if (kind == 'cash') {
      v.addAll({
        'price': fen('price'),
        'work': str('work'),
        'direction': str('direction'),
        'channel': val('channel'),
      });
    } else if (kind == 'sale') {
      v.addAll({
        'price': fen('price'),
        'work': str('work'),
        'job': str('job'),
        'qty': integer('qty'),
        'channel': val('channel'),
        for (final k in ['pack', 'ship', 'commission']) k: fen(k),
        for (final k in ['packLink', 'shipLink', 'commissionLink']) k: str(k),
      });
    } else if (kind == 'adjust') {
      v.addAll({
        'price': str('type') == '转卖' ? fen('price') : 0,
        'roll': str('roll'),
        'channel': val('channel'),
        'delta': gramsToMg(val('amountMg')) * (str('type') == '盘盈' ? 1 : -1),
      });
    }
    final items = [
      for (int i = 0; i < count; i++) Entry(kind, v, key: original?.id),
    ];
    if (kind == 'work' && firstRun)
      items.add(Entry('job', run(items.first.id)));
    return items;
  }

  Future<void> submit({bool remove = false}) async {
    if (busy) return;
    if (remove &&
        !await confirm(
          context,
          '确认删除？',
          '自动生成的收支会一并撤销。删除打印会恢复线材，撤销销售仅恢复可售件数。有冲突的关联将阻止删除。',
          yes: '确认删除',
        ))
      return;
    if (!mounted) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final save = remove ? <Entry>[] : buildEntries();
      if (!remove &&
          kind == 'cash' &&
          original == null &&
          b.bills.any((x) => x.day == day && x.fen.abs() == save.first.price) &&
          !await confirm(context, '有同日同金额的流水', '请核实是否重复入账。', yes: '仍然记账'))
        return;
      if (!mounted) return;
      await ref
          .read(bookProvider.notifier)
          .change(
            save: save,
            remove: remove ? [original!.id] : [],
            images: remove ? {} : media,
            base: b,
          );
      if (mounted) {
        final nav = Navigator.of(context);
        dirty = false;
        nav.pop();
        if (remove && nav.canPop()) nav.pop();
      }
    } catch (e) {
      if (mounted)
        setState(
          () => message = e is FormatException ? e.message : '保存失败，已保留原记录。$e',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || busy) return;
      if (dirty && !await confirm(context, '放弃修改？', '尚未保存的内容将丢失。')) return;
      if (mounted) context.findAncestorWidgetOfExactType<_HomeBack>()!.home();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          '${original != null ? "编辑" : "添加"}${kind == "cash"
              ? (income ? "收入" : "支出")
              : tool
              ? '工具'
              : paint
              ? '颜料'
              : labels[kind]}',
        ),
        actions: [
          if (original != null)
            IconButton(
              tooltip: '删除',
              onPressed: busy ? null : () => submit(remove: true),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(17),
        child: column([
          for (final item in fields()) ...[item, gap],
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: column([
            if (message.isNotEmpty)
              Text(message, style: TextStyle(color: context.colors.error)),
            FilledButton(
              onPressed: busy ? null : () => submit(),
              child: Text(
                busy
                    ? '正在保存…'
                    : kind == 'sale'
                    ? '确认已收款'
                    : '保存记录',
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}
