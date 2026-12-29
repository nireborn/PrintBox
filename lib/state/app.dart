import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/book.dart';
import '../data/store.dart';
import '../services/files.dart';

final storeProvider = Provider<Store>((ref) => throw StateError('缺少数据库'));
final bookProvider = NotifierProvider<Journal, Book>(Journal.new);
final initialProvider = Provider<Book>((ref) => Book([]));
final photoProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, id) => ref.watch(storeProvider).image(id),
);

class Journal extends Notifier<Book> {
  @override
  Book build() => ref.watch(initialProvider);
  Store get db => ref.read(storeProvider);
  bool _busy = false;
  Future<void> change({
    List<Entry> save = const [],
    List<String> remove = const [],
    Map<String, Uint8List> images = const {},
    bool replace = false,
    Book? base,
  }) async {
    check(!_busy, '上一项操作正在保存');
    if (base != null) check(identical(base, state), '数据已更改，请返回并重新打开');
    _busy = true;
    try {
      state = await db.commit(
        save: save,
        remove: remove,
        media: images,
        replace: replace,
      );
      if (replace) ref.invalidate(photoProvider);
    } finally {
      _busy = false;
    }
  }

  Future<void> preferences(Fields values) =>
      change(save: [state.settings.withFields(values)]);
  Future<Uint8List> backup() => db.transaction(
    () async => Portable.backup(await db.readBook(), await db.images()),
  );
  Future<void> restore(Snapshot snapshot) => change(
    save: snapshot.book.records.values.toList(),
    images: snapshot.images,
    replace: true,
  );
}
