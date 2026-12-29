import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import '../core/book.dart';

/// Drift 管理原生 SQLite 连接、迁移与写事务。事实表使用带类型的文档，派生表可以从事实完整重建。
class Store extends GeneratedDatabase {
  Store(QueryExecutor executor) : super(executor);
  Store.file(File file) : this(NativeDatabase(file));
  Store.memory() : this(NativeDatabase.memory());
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      for (final sql in schema) {
        await customStatement(sql);
      }
    },
    beforeOpen: (d) async {
      await customStatement('PRAGMA foreign_keys=ON');
      await customStatement('PRAGMA secure_delete=ON');
    },
  );
  static const schema = [
    'CREATE TABLE records(id TEXT PRIMARY KEY NOT NULL, kind TEXT NOT NULL, payload TEXT NOT NULL)',
    'CREATE INDEX record_type ON records(kind,id)',
    'CREATE TABLE images(id TEXT PRIMARY KEY NOT NULL, content BLOB NOT NULL)',
    'CREATE TABLE ledger(source TEXT REFERENCES records(id) ON DELETE CASCADE, day TEXT NOT NULL, category TEXT NOT NULL, amount_fen INTEGER NOT NULL CHECK(amount_fen<>0))',
    'CREATE INDEX ledger_day ON ledger(day,category)',
    'CREATE TABLE stock(roll TEXT PRIMARY KEY REFERENCES records(id) ON DELETE CASCADE, remaining_mg INTEGER NOT NULL CHECK(remaining_mg>=0), value_fen INTEGER NOT NULL CHECK(value_fen>=0))',
    'CREATE TABLE allocations(sale TEXT REFERENCES records(id) ON DELETE CASCADE, job TEXT REFERENCES records(id) ON DELETE CASCADE, units INTEGER NOT NULL CHECK(units>0), revenue_fen INTEGER NOT NULL, cost_fen INTEGER NOT NULL, fees_fen INTEGER NOT NULL, PRIMARY KEY(sale,job))',
    'CREATE TABLE meta(revision INTEGER NOT NULL)',
    'INSERT INTO meta VALUES(0)',
  ];
  Future<int> revision() async => (await customSelect(
    'SELECT revision FROM meta',
  ).getSingle()).read<int>('revision');
  Future<Book> readBook() async {
    final data = await customSelect('SELECT * FROM records').get();
    return Book([
      for (final r in data)
        Entry(
          r.read<String>('kind'),
          jsonDecode(r.read<String>('payload')),
          key: r.read<String>('id'),
        ),
    ]);
  }

  Future<Uint8List> image(String id) async => (await customSelect(
    'SELECT content FROM images WHERE id=?',
    variables: [Variable.withString(id)],
  ).getSingle()).read<Uint8List>('content');
  Future<Map<String, Uint8List>> images() async => {
    for (final r in await customSelect('SELECT * FROM images').get())
      r.read<String>('id'): r.read<Uint8List>('content'),
  };

  Future<Book> commit({
    List<Entry> save = const [],
    List<String> remove = const [],
    Map<String, Uint8List> media = const {},
    bool replace = false,
    int? expected,
  }) => transaction(() async {
    if (expected != null)
      check(expected == await revision(), '数据已经更新，请重新打开后再保存');
    final before = await readBook();
    if (replace) {
      await customStatement('DELETE FROM records');
      await customStatement('DELETE FROM images');
    }
    for (final id in remove) {
      await customStatement('DELETE FROM records WHERE id=?', [id]);
    }
    for (final r in save) {
      check(
        replace ||
            before.records[r.id] == null ||
            before.records[r.id]!.kind == r.kind,
        '不允许修改记录类型',
      );
      await customStatement(
        'INSERT INTO records VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload',
        [r.id, r.kind, r.encoded],
      );
    }
    for (final item in media.entries) {
      await customStatement('INSERT INTO images VALUES(?,?)', [
        item.key,
        item.value,
      ]);
    }
    // 校验所有历史前缀及关联。抛错时，之前的修改也由 SQLite 回滚。
    final after = await readBook();
    final requiredImages = after.records.values.expand((e) => e.photos).toSet();
    final ids = (await customSelect(
      'SELECT id FROM images',
    ).get()).map((r) => r.read<String>('id')).toSet();
    check(ids.containsAll(requiredImages), '引用的照片不完整');
    for (final id in ids.difference(requiredImages)) {
      await customStatement('DELETE FROM images WHERE id=?', [id]);
    }
    await customStatement('DELETE FROM ledger');
    await customStatement('DELETE FROM stock');
    await customStatement('DELETE FROM allocations');
    await batch((b) {
      for (final l in after.bills) {
        b.customStatement('INSERT INTO ledger VALUES(?,?,?,?)', [
          l.source.id,
          l.day,
          l.category,
          l.fen,
        ]);
      }
      for (final r in after.of('roll')) {
        b.customStatement('INSERT INTO stock VALUES(?,?,?)', [
          r.id,
          after.left(r),
          after.stockValue[r.id],
        ]);
      }
      for (final a in after.allocations) {
        b.customStatement('INSERT INTO allocations VALUES(?,?,?,?,?,?)', [
          a.sale.id,
          a.job.id,
          a.units,
          a.revenue,
          a.cost,
          a.fees,
        ]);
      }
    });
    await customStatement('UPDATE meta SET revision=revision+1');
    return after;
  });
}
