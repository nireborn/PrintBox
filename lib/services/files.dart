import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import '../core/book.dart';

class PhoneFiles {
  static const bridge = MethodChannel('cn.printbox.journal/files');
  static Future<String> root() async =>
      (await bridge.invokeMethod<String>('root'))!;
  static Future<Uint8List?> pick({bool photo = false}) =>
      bridge.invokeMethod<Uint8List>(photo ? 'photo' : 'open');
  static Future<bool> save(String name, Uint8List bytes) async =>
      await bridge.invokeMethod<bool>('save', {'name': name, 'bytes': bytes}) ??
      false;
}

typedef Snapshot = ({Book book, Map<String, Uint8List> images});

class Portable {
  static void write(Archive a, String name, List<int> bytes) =>
      a.addFile(ArchiveFile(name, bytes.length, bytes));
  static Uint8List zip(Archive a) => Uint8List.fromList(ZipEncoder().encode(a));
  static Uint8List backup(Book book, Map<String, Uint8List> images) {
    final a = Archive();
    final data = {
      'records.json': utf8.encode(jsonEncode(book.records.values.toList())),
      for (final f in images.entries) 'images/${f.key}': f.value,
    };
    final manifest = {
      'format': 'printbox',
      'version': 1,
      'created': DateTime.now().toIso8601String(),
      'files': {
        for (final f in data.entries) f.key: sha256.convert(f.value).toString(),
      },
    };
    write(a, 'manifest.json', utf8.encode(jsonEncode(manifest)));
    for (final f in data.entries) {
      write(a, f.key, f.value);
    }
    return zip(a);
  }

  static Snapshot restore(Uint8List bytes) {
    check(
      bytes.isNotEmpty && bytes.length <= 128 * 1024 * 1024,
      '备份为空或超过 128 MB',
    );
    final archive = ZipDecoder().decodeBytes(bytes);
    check(
      archive.length <= 10002 &&
          sum(archive.files, (e) => e.size) <= 192 * 1024 * 1024,
      '解压后体积过大',
    );
    final files = <String, Uint8List>{};
    for (final f in archive) {
      check(
        f.isFile &&
            !files.containsKey(f.name) &&
            RegExp(
              r'^(manifest\.json|records\.json|images/[a-z0-9]{8,64})$',
            ).hasMatch(f.name),
        '无效或重复的文件',
      );
      files[f.name] = f.content;
    }
    final Fields manifest = jsonDecode(
      utf8.decode(files.remove('manifest.json')!),
    );
    check(
      manifest['format'] == 'printbox' && manifest['version'] == 1,
      '不支持的备份版本',
    );
    final Fields digests = manifest['files'];
    check(digests.length == files.length, '缺少文件');
    for (final f in files.entries) {
      check(sha256.convert(f.value).toString() == digests[f.key], '备份校验失败');
    }
    final List rows = jsonDecode(utf8.decode(files.remove('records.json')!));
    final book = Book([for (final r in rows) Entry.fromJson(r)]);
    final images = {for (final f in files.entries) f.key.substring(7): f.value};
    final refs = book.records.values.expand((e) => e.photos).toSet();
    check(
      refs.length == images.length && refs.containsAll(images.keys),
      '照片清单不匹配',
    );
    return (book: book, images: images);
  }

  static Map<String, List<List<Object>>> tables(Book b) {
    final sheets = <String, List<List<Object>>>{
      '收支': [
        ['日期', '来源编号', '名称', '分类', '金额（分）', '平台', '备注'],
        for (final x in b.bills)
          [
            x.day,
            x.source.id,
            x.title,
            x.category,
            x.fen,
            x.source.text('channel'),
            x.source.text('note'),
          ],
      ],
      '存量': [
        ['线卷编号', '色名', '初始毫克', '剩余毫克', '余值分'],
        for (final r in b.of('roll'))
          [r.id, r.name, r.n('weight'), b.left(r), b.stockValue[r.id]!],
      ],
      '耗用': [
        ['打印批次', '线卷', '消耗毫克', '其中失败毫克'],
        for (final j in b.of('job'))
          for (final m in j.uses) [j.id, m['roll'], m['mg'], m['waste'] ?? 0],
      ],
      '已售分摊': [
        ['销售编号', '打印批次', '数量', '成交分', '成本分', '费用分', '利润分'],
        for (final a in b.allocations)
          [a.sale.id, a.job.id, a.units, a.revenue, a.cost, a.fees, a.profit],
      ],
    };
    for (final kind in kinds.where((e) => e != 'setting')) {
      final rows = b.of(kind);
      final keys = <String>{for (final r in rows) ...r.data.keys}.toList();
      sheets[labels[kind]!] = [
        ['编号', ...keys.map((k) => _headers[k] ?? k)],
        for (final r in rows)
          [
            r.id,
            for (final k in keys)
              r.data[k] is int
                  ? r.n(k)
                  : r.data[k] is List
                  ? jsonEncode(r.data[k])
                  : (r.data[k] ?? '').toString(),
          ],
      ];
    }
    return sheets;
  }

  static const _headers = {
    'day': '日期',
    'name': '名称',
    'brand': '品牌',
    'type': '类型',
    'channel': '渠道',
    'price': '金额分',
    'note': '备注',
    'photos': '图片编号',
    'color': '色号',
    'weight': '初始毫克',
    'initialLoss': '期初耗用毫克',
    'power': '电费分',
    'other': '其他分',
    'parts': '配件分',
    'ok': '成功',
    'fail': '失败',
    'device': '设备编号',
    'work': '作品编号',
    'job': '批次编号',
    'uses': '用量',
    'pack': '包装分',
    'ship': '运费分',
    'commission': '平台费分',
    'qty': '数量',
    'direction': '方向',
    'state': '状态',
    'exit': '退出日',
    'watts': '功率瓦',
    'resale': '转售价分',
    'minutes': '分钟',
    'reserved': '留用件数',
    'source': '模型来源',
    'url': '链接',
    'model': '型号',
    'location': '位置',
    'opened': '开封',
    'roll': '卷号',
    'delta': '变动毫克',
    'group': '购入组',
  };
  static Uint8List csv(Book b) {
    String cell(Object x) {
      if (x is int) return x.toString();
      final text = x.toString().replaceAll('"', '""');
      return '"${RegExp(r'^\s*[=+@-]').hasMatch(text) ? "'" : ""}$text"';
    }

    final a = Archive();
    tables(b).forEach(
      (name, rows) => write(
        a,
        '$name.csv',
        utf8.encode(
          '\ufeff${rows.map((r) => r.map(cell).join(',')).join('\r\n')}',
        ),
      ),
    );
    return zip(a);
  }

  static Uint8List excel(Book b) {
    final a = Archive();
    final sheets = tables(b);
    const xml = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main',
        rel =
            'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
    void put(String path, String s) =>
        write(a, path, utf8.encode('<?xml version="1.0" encoding="UTF-8"?>$s'));
    String rels(List<String> rs) =>
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">${rs.join()}</Relationships>';
    put(
      '_rels/.rels',
      rels([
        '<Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/>',
      ]),
    );
    final links = <String>[], types = <String>[], names = <String>[];
    int i = 0;
    String cell(Object x) => x is int
        ? '<c><v>$x</v></c>'
        : '<c t="inlineStr"><is><t xml:space="preserve">${const HtmlEscape().convert(x.toString().replaceAll(RegExp(r"[\x00-\x08\x0B\x0C\x0E-\x1F]"), ""))}</t></is></c>';
    sheets.forEach((name, rows) {
      i++;
      names.add('<sheet name="$name" sheetId="$i" r:id="rId$i"/>');
      links.add(
        '<Relationship Id="rId$i" Type="$rel/worksheet" Target="worksheets/sheet$i.xml"/>',
      );
      types.add(
        '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
      );
      put(
        'xl/worksheets/sheet$i.xml',
        '<worksheet xmlns="$xml"><cols><col min="1" max="50" width="22" customWidth="1"/></cols><sheetData>${rows.map((r) => "<row>${r.map(cell).join()}</row>").join()}</sheetData></worksheet>',
      );
    });
    put(
      'xl/workbook.xml',
      '<workbook xmlns="$xml" xmlns:r="$rel"><sheets>${names.join()}</sheets></workbook>',
    );
    put('xl/_rels/workbook.xml.rels', rels(links));
    put(
      '[Content_Types].xml',
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>${types.join()}</Types>',
    );
    return zip(a);
  }
}
