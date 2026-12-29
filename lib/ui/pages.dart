import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/book.dart';
import '../core/money.dart';
import '../services/files.dart';
import '../state/app.dart';

part 'editor.dart';
part 'reports.dart';
part 'settings.dart';
part 'library.dart';

const green = Color(0xff269779);
const gap = SizedBox(height: 12);
const space = SizedBox(width: 10);

extension Palette on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get soft =>
      Color.alphaBlend(colors.primary.withValues(alpha: .13), colors.surface);
  Color get muted => colors.onSurfaceVariant;
}

Widget heading(String title, {double size = 18, Color? color}) => Text(
  title,
  style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: color),
);
Widget caption(String s) =>
    Text(s, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400));
Widget number(String s, {double size = 20, Color? color}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: Text(
    s,
    maxLines: 1,
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: color,
      letterSpacing: -.5,
    ),
  ),
);
Widget section(String title, {String? more, VoidCallback? onTap}) => Padding(
  padding: const EdgeInsets.only(top: 18, bottom: 9),
  child: Row(
    children: [
      Expanded(child: heading(title)),
      if (more != null) TextButton(onPressed: onTap, child: Text('$more ›')),
    ],
  ),
);
Widget progress(int n, int d, {Color? color}) => ClipRRect(
  borderRadius: BorderRadius.circular(10),
  child: LinearProgressIndicator(
    value: d > 0 ? (n / d).clamp(0, 1) : 0,
    minHeight: 7,
    color: color,
  ),
);
Widget pair(Widget a, Widget b) => Row(
  children: [
    Expanded(child: a),
    space,
    Expanded(child: b),
  ],
);
Widget column(List<Widget> children) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: children,
);
Widget panel(
  BuildContext c,
  Widget child, {
  VoidCallback? tap,
  double padding = 15,
  Color? color,
}) => Material(
  color: color ?? c.colors.surface,
  clipBehavior: Clip.antiAlias,
  borderRadius: BorderRadius.circular(20),
  child: InkWell(
    onTap: tap,
    child: Padding(padding: EdgeInsets.all(padding), child: child),
  ),
);
Widget cell(String title, String value, {VoidCallback? tap, IconData? icon}) =>
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: icon == null ? null : Icon(icon),
      onTap: tap,
      title: Text(title),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 148),
            child: Text(value, overflow: TextOverflow.ellipsis),
          ),
          if (tap != null) const Icon(Icons.chevron_right, size: 18),
        ],
      ),
    );
Widget pills(
  List<String> choices,
  String selected,
  ValueChanged<String> change,
) => SingleChildScrollView(
  scrollDirection: Axis.horizontal,
  child: Row(
    children: [
      for (final v in choices)
        Padding(
          padding: const EdgeInsets.only(right: 7),
          child: ChoiceChip(
            label: Text(v),
            selected: v == selected,
            showCheckmark: false,
            onSelected: (_) => change(v),
          ),
        ),
    ],
  ),
);
Widget empty(String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 12),
  child: Column(
    children: [
      const Icon(Icons.inventory_2_outlined, size: 36),
      gap,
      Text(text, textAlign: TextAlign.center),
    ],
  ),
);
void open(BuildContext c, Widget child) {
  final shell =
      c.findAncestorStateOfType<_ShellState>() ??
      c.findAncestorWidgetOfExactType<_HomeBack>()!.shell;
  Navigator.of(
    c,
  ).push(MaterialPageRoute<void>(builder: (_) => _HomeBack(shell, child)));
}

// Explicit save/delete pops keep their original destination.
class _HomeBack extends StatelessWidget {
  final _ShellState shell;
  final Widget child;
  const _HomeBack(this.shell, this.child);

  void home() {
    shell.go(0);
    Navigator.of(shell.context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) => child is Editor
      ? child
      : PopScope<void>(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) home();
          },
          child: child,
        );
}

void notify(BuildContext c, Object error) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(error is FormatException ? error.message : '$error'),
      ),
    );
}

Future<bool> confirm(
  BuildContext c,
  String title,
  String info, {
  String yes = '确认',
}) async =>
    await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(info)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;
void detail(BuildContext c, Entry e) => open(c, Details(e.id));
void edit(
  BuildContext c,
  String kind, {
  Entry? original,
  Fields initial = const {},
}) => open(c, Editor(kind, original: original, initial: initial));
Future<void> quick(BuildContext c) async {
  final action = await showModalBottomSheet<String>(
    context: c,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (s) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        child: column([
          Center(child: heading('添加记录')),
          gap,
          Row(
            children: [
              for (final item in [
                ('device', Icons.print_outlined, '添加设备'),
                ('roll', Icons.album_outlined, '添加耗材'),
                ('work', Icons.view_in_ar_outlined, '添加作品'),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: panel(
                      s,
                      Column(
                        children: [
                          Icon(item.$2, color: s.colors.primary, size: 30),
                          gap,
                          Text(item.$3),
                        ],
                      ),
                      tap: () => Navigator.pop(s, item.$1),
                      padding: 12,
                      color: s.soft,
                    ),
                  ),
                ),
            ],
          ),
          gap,
          pair(
            FilledButton.tonalIcon(
              onPressed: () => Navigator.pop(s, 'in'),
              icon: const Icon(Icons.south_west, color: green),
              label: const Text('记录收入'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => Navigator.pop(s, 'out'),
              icon: const Icon(Icons.north_east),
              label: const Text('记录支出'),
            ),
          ),
        ]),
      ),
    ),
  );
  if (!c.mounted || action == null) return;
  if (action == 'in' || action == 'out') {
    edit(c, 'cash', initial: {'direction': action});
  } else {
    edit(c, action);
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int index = 0, tab = 1;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  void go(int i, [int? t]) {
    setState(() {
      index = i;
      if (t != null) tab = t;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    const icons = [
      Icons.home_outlined,
      Icons.inventory_2_outlined,
      Icons.add,
      Icons.photo_library_outlined,
      Icons.query_stats,
    ];
    return PopScope<void>(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && index != 0) go(0);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: index,
            children: [
              Home(go),
              Library(tab: tab, onTab: (value) => go(1, value)),
              const SizedBox(),
              const Library(works: true),
              const Reports(),
            ],
          ),
        ),
        bottomNavigationBar: Material(
          color: c.colors.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  for (int i = 0; i < 5; i++)
                    Expanded(
                      child: i == 2
                          ? Center(
                              heightFactor: 1,
                              child: Builder(
                                builder: (context) => IconButton.filled(
                                  tooltip: '添加',
                                  onPressed: () => quick(context),
                                  icon: const Icon(Icons.add, size: 30),
                                  padding: const EdgeInsets.all(11),
                                ),
                              ),
                            )
                          : InkWell(
                              onTap: () => go(i),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    icons[i],
                                    color: index == i
                                        ? c.colors.primary
                                        : c.muted,
                                  ),
                                  Text(
                                    ['首页', '库存', '', '作品', '统计'][i],
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: index == i
                                          ? c.colors.primary
                                          : c.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Home extends ConsumerStatefulWidget {
  final void Function(int, [int?]) go;
  const Home(this.go, {super.key});
  @override
  ConsumerState<Home> createState() => _HomeState();
}

class _HomeState extends ConsumerState<Home> {
  bool visible = true;
  @override
  Widget build(BuildContext context) {
    final c = context,
        b = ref.watch(bookProvider),
        o = b.out,
        i = b.income,
        n = b.countDays;
    final month = todayString().substring(0, 7);
    final monthly = b.bills.where((r) => r.day.startsWith(month));
    final recent =
        b.records.values
            .where(b.visible)
            .where((e) => ['device', 'roll', 'work'].contains(e.kind))
            .toList()
          ..sort((a, b) => b.id.compareTo(a.id));
    String money(int x) => visible ? formatMoney(x) : '••••';
    void ledger([int dir = 0, bool thisMonth = false]) => open(
      c,
      Ledger(
        direction: dir,
        from: thisMonth ? '$month-01' : '',
        to: thisMonth ? todayString() : '',
      ),
    );
    void help() => showDialog<void>(
      context: c,
      builder: (d) => AlertDialog(
        title: const Text('收支怎么算？'),
        content: const Text(
          '从最早一台打印机购入日算起，首尾两天均计入。没有打印机时以最早记录为准，可在设置调整。\n\n净支出 = 支出 − 收入\n日均支出 = 总支出 ÷ 天数\n回血率 = 收入 ÷ 支出\n\n购入线卷记支出，打印只扣余量。每台机器回本单独按关联已售利润计算。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    Widget metric(
      String title,
      String value,
      VoidCallback action, {
      Color? color,
    }) => InkWell(
      onTap: action,
      child: column([
        caption(title),
        const SizedBox(height: 4),
        number(value, size: 17, color: color),
      ]),
    );
    Widget tile(
      IconData icon,
      Color color,
      String title,
      String value,
      String sub,
      VoidCallback action,
    ) => Expanded(
      child: panel(
        c,
        column([
          Row(
            children: [
              Icon(icon, color: color, size: 17),
              const SizedBox(width: 4),
              Flexible(child: caption(title)),
            ],
          ),
          const SizedBox(height: 6),
          number(value),
          caption(sub),
        ]),
        tap: action,
        padding: 11,
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(17, 12, 17, 26),
      children: [
        Row(
          children: [
            Icon(Icons.view_in_ar_rounded, color: c.colors.primary, size: 33),
            space,
            heading('印盒记', size: 23),
            space,
            Flexible(
              child: InkWell(
                onTap: help,
                child: Container(
                  decoration: BoxDecoration(
                    color: c.soft,
                    borderRadius: BorderRadius.circular(26),
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 5,
                    horizontal: 9,
                  ),
                  child: caption('入坑 $n 天'),
                ),
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: '设置',
              onPressed: () => open(c, const SettingsPage()),
              icon: const Icon(Icons.settings_outlined),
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
                  flex: 6,
                  child: column([
                    Row(
                      children: [
                        const Flexible(child: Text('累计净支出')),
                        IconButton(
                          tooltip: '隐藏或显示金额',
                          onPressed: () => setState(() => visible = !visible),
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            visible
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                    InkWell(
                      onTap: ledger,
                      child: number(money(b.net), size: 36),
                    ),
                    const SizedBox(height: 7),
                    InkWell(
                      onTap: help,
                      child: caption(
                        '日均支出 ${money(n == 0 ? 0 : roundDiv(BigInt.from(o), BigInt.from(n)))} ›',
                      ),
                    ),
                  ]),
                ),
                Expanded(
                  flex: 4,
                  child: Image.asset('assets/printer.webp', height: 125),
                ),
              ],
            ),
            gap,
            Row(
              children: [
                Expanded(
                  flex: 4,
                  child: metric('累计投入', money(o), () => ledger(-1)),
                ),
                space,
                Expanded(
                  flex: 4,
                  child: metric('累计收入', money(i), () => ledger(1)),
                ),
                space,
                Expanded(
                  flex: 3,
                  child: metric(
                    '回血率',
                    visible ? formatPercent(i, o) : '—',
                    help,
                    color: c.colors.primary,
                  ),
                ),
              ],
            ),
            gap,
            InkWell(onTap: help, child: progress(visible ? i : 0, o)),
          ]),
          color: c.dark
              ? c.soft
              : Color.alphaBlend(
                  c.colors.primary.withValues(alpha: .15),
                  const Color(0xfffffcf6),
                ),
          padding: 18,
        ),
        gap,
        if (recent.isEmpty) ...[
          FilledButton.icon(
            onPressed: () => edit(c, 'device'),
            icon: const Icon(Icons.add),
            label: const Text('从第一台打印机开始'),
          ),
          gap,
        ],
        Row(
          children: [
            tile(
              Icons.print_outlined,
              c.colors.primary,
              '设备',
              '${b.of("device").where((d) => d.inventoryTab == 0 && !["已出售", "报废"].contains(d.text("state"))).length} 台',
              '查看回本',
              () => widget.go(1, 0),
            ),
            space,
            tile(
              Icons.album_outlined,
              green,
              '耗材',
              '${b.consumables.where((r) => b.left(r) > 0).length} ${b.painting ? '件' : '卷'}',
              '余 ${(sum(b.consumables, b.left) / 1000000).toStringAsFixed(2)} kg',
              () => widget.go(1, 1),
            ),
            space,
            tile(
              Icons.view_in_ar,
              const Color(0xff9075cf),
              '作品',
              '${b.of("work").length} 款',
              '成功 ${sum(b.of("job"), (r) => r.n("ok"))} 件',
              () => widget.go(3),
            ),
          ],
        ),
        gap,
        panel(
          c,
          Row(
            children: [
              InkWell(
                onTap: () => ledger(0, true),
                child: columnMini('${DateTime.now().month} 月', '账单'),
              ),
              space,
              Expanded(
                child: metric(
                  '↗ 支出',
                  money(-sum(monthly.where((e) => e.fen < 0), (e) => e.fen)),
                  () => ledger(-1, true),
                ),
              ),
              space,
              Expanded(
                child: metric(
                  '↙ 收入',
                  money(sum(monthly.where((e) => e.fen > 0), (e) => e.fen)),
                  () => ledger(1, true),
                  color: green,
                ),
              ),
              const Icon(Icons.chevron_right, size: 18),
            ],
          ),
          tap: () => ledger(0, true),
        ),
        section('最近添加', more: '查看全部', onTap: () => open(c, const Recent())),
        if (recent.isEmpty)
          empty('添加设备、耗材和第一件作品后\n它们会出现在这里')
        else
          SizedBox(
            height: 158,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: math.min(12, recent.length),
              separatorBuilder: (_, _) => space,
              itemBuilder: (_, k) {
                final r = recent[k];
                return InkWell(
                  onTap: () => detail(c, r),
                  child: SizedBox(
                    width: 112,
                    child: column([
                      Artwork(r, height: 108),
                      const SizedBox(height: 5),
                      Text(
                        r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      caption(r.tool || r.paint ? r.type : labels[r.kind]!),
                    ]),
                  ),
                );
              },
            ),
          ),
        section('最近收支', more: '全部账单', onTap: ledger),
        if (b.bills.isEmpty)
          empty('还没有收支')
        else
          panel(c, column([for (final x in b.bills.take(4)) billRow(c, x)])),
      ],
    );
  }
}

Widget columnMini(String a, String b) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [heading(a, size: 16), caption(b)],
);

class Recent extends ConsumerWidget {
  const Recent({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final b = ref.watch(bookProvider);
    final all =
        b.records.values
            .where(b.visible)
            .where((e) => ['device', 'roll', 'work'].contains(e.kind))
            .toList()
          ..sort((a, b) => b.id.compareTo(a.id));
    return Scaffold(
      appBar: AppBar(title: const Text('最近添加')),
      body: ListView.builder(
        itemCount: all.length,
        itemBuilder: (_, i) => ListTile(
          title: Text(all[i].name),
          subtitle: Text(all[i].day),
          leading: SizedBox(width: 50, child: Artwork(all[i], height: 50)),
          onTap: () => detail(c, all[i]),
        ),
      ),
    );
  }
}
