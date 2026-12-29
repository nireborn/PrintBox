part of 'pages.dart';

Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  String? note,
}) async {
  String text = initial;
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(helperText: note, helperMaxLines: 3),
        onChanged: (s) => text = s,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消')),
        FilledButton(
          onPressed: () => Navigator.pop(c, text.trim()),
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool busy = false;
  Journal get journal => ref.read(bookProvider.notifier);
  Future<void> guard(Future<void> Function() fn) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await fn();
    } catch (e) {
      if (mounted) notify(context, '操作未完成，原账本已保留。$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export(String format) async {
    final b = ref.read(bookProvider);
    final data = format == 'pbx'
        ? await journal.backup()
        : format == 'xlsx'
        ? Portable.excel(b)
        : Portable.csv(b);
    if (format == 'pbx')
      check(data.length <= 128 * 1024 * 1024, '备份体积超过当前 128 MB 上限');
    final saved = await PhoneFiles.save(
      'PrintBox-${todayString()}.$format',
      data,
    );
    if (mounted && saved) notify(context, '文件已保存');
  }

  Future<void> restore() async {
    final bytes = await PhoneFiles.pick();
    if (bytes == null) return;
    final snap = Portable.restore(bytes);
    if (!mounted) return;
    if (await confirm(
      context,
      '恢复本地备份？',
      '备份包含 ${snap.book.records.length} 条记录（含设置）、${snap.images.length} 张照片。\n\n将替换本机当前账本及照片，建议先保存当前备份。',
      yes: '覆盖恢复',
    )) {
      await journal.restore(snap);
      if (mounted) notify(context, '已恢复账本和照片');
    }
  }

  Future<void> clear() async {
    if (!await confirm(context, '清空全部记录与照片？', '此操作无法撤销，请先导出完整备份。', yes: '继续') ||
        !mounted)
      return;
    if (await askText(context, '输入「清空」再次确认') != '清空') return;
    await journal.change(replace: true);
    if (mounted) notify(context, '已清空');
  }

  @override
  Widget build(BuildContext context) {
    final c = context, b = ref.watch(bookProvider), s = b.settings;
    void set(String k, dynamic v) => guard(() => journal.preferences({k: v}));
    final int rate = s.data['rate'] ?? 58;
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.all(17),
            children: [
              if (busy) const LinearProgressIndicator(),
              panel(
                c,
                column([
                  drop(
                    '外观',
                    s.text('mode').isEmpty ? '跟随系统' : s.text('mode'),
                    ['跟随系统', '浅色', '深色'],
                    (v) => set('mode', v),
                  ),
                  gap,
                  Row(
                    children: [
                      const Expanded(child: Text('主题色')),
                      for (final color in [
                        0xfff66a27,
                        0xff22896e,
                        0xff8070ca,
                        0xff2975ba,
                      ])
                        IconButton(
                          onPressed: () => set('theme', color),
                          icon: Icon(
                            (s.n('theme') == 0 ? 0xfff66a27 : s.n('theme')) ==
                                    color
                                ? Icons.check_circle
                                : Icons.circle,
                            color: Color(color),
                          ),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('开启上色'),
                    subtitle: const Text('在耗材中显示颜料，关闭后保留记录和账单'),
                    value: b.painting,
                    onChanged: (v) => set('painting', v),
                  ),
                  cell(
                    '默认电价',
                    '${formatMoney(rate)} / 度',
                    tap: () => guard(() async {
                      final v = await askText(
                        c,
                        '每度电（元）',
                        initial: inputYuan(rate),
                      );
                      if (v == null) return;
                      check(parseYuan(v) != null, '请输入有效电价');
                      await journal.preferences({'rate': parseYuan(v)});
                    }),
                  ),
                  cell(
                    '低库存提醒',
                    '${s.data["threshold"] ?? 10}%',
                    tap: () => guard(() async {
                      final v = await askText(
                        c,
                        '低于或等于此百分比提醒',
                        initial: '${s.data["threshold"] ?? 10}',
                      );
                      if (v == null) return;
                      final t = int.tryParse(v);
                      check(t != null && t >= 0 && t <= 100, '请输入 0–100');
                      await journal.preferences({'threshold': t});
                    }),
                  ),
                  cell(
                    '入坑日期',
                    s.text('start').isEmpty ? '自动' : s.text('start'),
                    tap: () async {
                      final d = await showDatePicker(
                        context: c,
                        firstDate: DateTime(1970),
                        lastDate: DateTime.now(),
                      );
                      if (d != null && mounted) set('start', ymd(d));
                    },
                  ),
                  if (s.text('start').isNotEmpty)
                    TextButton(
                      onPressed: () => set('start', ''),
                      child: const Text('恢复自动起算'),
                    ),
                ]),
              ),
              section('分类与品牌'),
              panel(
                c,
                column([
                  for (final x in {
                    'brands': '品牌',
                    'materials': '材质',
                    'incomes': '收入分类',
                    'expenses': '支出分类',
                  }.entries)
                    cell(
                      x.value,
                      '自定义 ${b.options(x.key, []).length} 项',
                      tap: () => open(c, OptionsPage(x.key, x.value)),
                    ),
                ]),
              ),
              section('本地数据'),
              panel(
                c,
                column([
                  cell(
                    '导出 Excel',
                    '多表 .xlsx',
                    icon: Icons.table_view_outlined,
                    tap: () => guard(() => export('xlsx')),
                  ),
                  cell(
                    '导出 CSV',
                    '多表 .zip',
                    icon: Icons.download_outlined,
                    tap: () => guard(() => export('zip')),
                  ),
                  cell(
                    '完整备份',
                    '含原图 .pbx',
                    icon: Icons.archive_outlined,
                    tap: () => guard(() => export('pbx')),
                  ),
                  cell(
                    '恢复备份',
                    '选择文件',
                    icon: Icons.unarchive_outlined,
                    tap: () => guard(restore),
                  ),
                  caption('数据只存本机。备份未加密，请选择可信位置。当前备份上限 128 MB。卸载前请先备份。'),
                  gap,
                  TextButton(
                    onPressed: () => guard(clear),
                    child: const Text(
                      '清空全部数据',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ]),
              ),
              gap,
              Center(
                child: TextButton(
                  onPressed: () => showLicensePage(
                    context: c,
                    applicationName: '印盒记',
                    applicationVersion: '1.0.0',
                  ),
                  child: const Text('印盒记 · PrintBox 1.0.0'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OptionsPage extends ConsumerWidget {
  final String field, title;
  const OptionsPage(this.field, this.title, {super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final b = ref.watch(bookProvider);
    final items = b.options(field, []);
    final fixed = switch (field) {
      'materials' => b.materialTypes,
      'expenses' => expenses,
      'incomes' => incomes,
      _ => <String>[],
    };
    Future<void> update(String? old, {bool remove = false}) async {
      try {
        final next = remove
            ? null
            : await askText(
                c,
                '${old == null ? "添加" : "重命名"}$title',
                initial: old ?? '',
              );
        if (!remove && (next == null || next == old)) return;
        if (!remove)
          check(
            next!.isNotEmpty &&
                !(field == 'materials' && next == '颜料') &&
                !fixed.contains(next) &&
                !items.contains(next),
            '名称为空或已存在',
          );
        final values = [...items];
        if (old != null) values.remove(old);
        if (next != null) values.add(next);
        await ref.read(bookProvider.notifier).preferences({field: values});
      } catch (e) {
        if (c.mounted) notify(c, e);
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          FilledButton.tonalIcon(
            onPressed: () => update(null),
            icon: const Icon(Icons.add),
            label: Text('添加$title'),
          ),
          gap,
          caption('自定义项用于新记录。改名或移除不会改写历史记录。'),
          for (final v in items)
            ListTile(
              title: Text(v),
              onTap: () => update(v),
              trailing: IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => update(v, remove: true),
              ),
            ),
          if (fixed.isNotEmpty) section('内置分类'),
          for (final v in fixed) ListTile(title: Text(v)),
        ],
      ),
    );
  }
}
