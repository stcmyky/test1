import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:qr_sorter/models/item.dart';
import 'package:hive/hive.dart';
import 'package:qr_sorter/services/db_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import 'package:qr_sorter/utils/download_helper_io.dart'
    if (dart.library.html) 'package:qr_sorter/utils/download_helper_web.dart' as web_dl;

class ExportImportPage extends StatefulWidget {
  const ExportImportPage({Key? key}) : super(key: key);

  @override
  State<ExportImportPage> createState() => _ExportImportPageState();
}

class _ExportImportPageState extends State<ExportImportPage> {
  final DBService db = DBService();
  int _importedCount = 0;

  String _stripQuotes(dynamic v) {
    if (v == null) return '';
    var s = v.toString().trim();
    if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
      s = s.substring(1, s.length - 1);
    }
    return s;
  }

  String _normalizeKey(String k) {
    var s = k.toLowerCase().trim();
    const map = {
      'á': 'a', 'ä': 'a', 'â': 'a', 'à': 'a',
      'č': 'c', 'ď': 'd', 'é': 'e', 'ě': 'e', 'è': 'e',
      'í': 'i', 'ĺ': 'l', 'ľ': 'l', 'ň': 'n',
      'ó': 'o', 'ô': 'o', 'ŕ': 'r', 'ř': 'r',
      'š': 's', 'ś': 's', 'ť': 't', 'ú': 'u',
      'ù': 'u', 'ů': 'u', 'ý': 'y', 'ž': 'z', 'ß': 'ss'
    };
    for (final e in map.entries) s = s.replaceAll(e.key, e.value);
    s = s.replaceAll(RegExp(r'[\s_\-]'), '');
    return s;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Export / Import')),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 24),
            const Text('Možnosti exportu', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Center(child: ElevatedButton(onPressed: _exportCsv, child: const Text('Export do CSV'))),
            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 24),
            const Text('Import', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              onPressed: _importCsvStrict,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                child: Text('Import CSV'),
              ),
            ),
            const SizedBox(height: 12),
            Text('Importované: $_importedCount'),
            const SizedBox(height: 24),
            ElevatedButton(onPressed: _debugDumpBox, child: const Text('odoslanie debug do konzoly')),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  String _escapeCsv(String s) {
    if (s.isEmpty) return '';
    final mustQuote = s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r');
    if (!mustQuote) return s;
    return '"${s.replaceAll('"', '""')}"';
  }

  List<List<String>> _parseCsvRows(String content) {
    final rows = <List<String>>[];
    final sb = StringBuffer();
    final row = <String>[];
    bool inQuotes = false;
    int i = 0;

    String flushCell() {
      final cell = sb.toString();
      sb.clear();
      return cell;
    }

    while (i < content.length) {
      final ch = content[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < content.length && content[i + 1] == '"') {
          sb.write('"');
          i += 2;
          continue;
        } else {
          inQuotes = !inQuotes;
          i++;
          continue;
        }
      }
      if (!inQuotes && ch == ',') {
        row.add(flushCell());
        i++;
        continue;
      }
      if (!inQuotes && ch == '\r') {
        i++;
        continue;
      }
      if (!inQuotes && ch == '\n') {
        row.add(flushCell());
        rows.add(List<String>.from(row));
        row.clear();
        i++;
        continue;
      }
      sb.write(ch);
      i++;
    }

    row.add(flushCell());
    if (row.isNotEmpty) rows.add(List<String>.from(row));
    return rows;
  }

  Future<void> _exportCsv() async {
    try {
      final box = Hive.box<Item>('items_box');

      final headers = [
        'id', 'title', 'description', 'qrData', 'category', 'inventoryNumber',
        'dateOfPurchase', 'price', 'location', 'status', 'note', 'createdAt', 'iconCodePoint', 'iconFontFamily'
      ];

      final rows = <List<String>>[];
      for (var i = 0; i < box.length; i++) {
        final v = box.getAt(i) as Item;
        final m = v.toJson();
        final row = headers.map((h) => _escapeCsv((m[h] ?? '').toString())).toList();
        rows.add(row);
      }

      final sb = StringBuffer();
      sb.writeln(headers.join(','));
      for (final r in rows) sb.writeln(r.join(','));
      final csvString = sb.toString();

      if (kIsWeb) {
        final bytes = Uint8List.fromList(utf8.encode(csvString));
        final filename = 'qr_sorter_export_${DateTime.now().toIso8601String()}.csv';
        await web_dl.downloadBytes(bytes, 'text/csv', filename);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CSV download started')));
      } else {
        await Share.share(csvString, subject: 'QR Sorter export ${DateTime.now().toIso8601String()}');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Export shared')));
      }
    } catch (e, st) {
      debugPrint('ERROR export: $e\n$st');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _importCsvStrict() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      if (file.bytes == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to read file contents (no bytes available)')));
        return;
      }
      final content = utf8.decode(file.bytes!);
      final rows = _parseCsvRows(content);
      if (rows.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Imported file is empty')));
        return;
      }
      final header = rows.first.map((h) => h.toString()).toList();
      int added = 0;
      for (final cols in rows.skip(1)) {
        final allEmpty = cols.every((c) => c.toString().trim().isEmpty);
        if (allEmpty) continue;
        final map = <String, dynamic>{};
        for (var i = 0; i < header.length && i < cols.length; i++) map[header[i]] = cols[i];
        await _addItemFromMap(map);
        added++;
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Import complete')));
      setState(() {});
    } catch (e, st) {
      debugPrint('ERROR import: $e\n$st');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
    }
  }

  Future<void> _addItemFromMap(Map<String, dynamic> itemMap) async {
    try {
      debugPrint('DEBUG import: original itemMap: $itemMap');

      final numericKeys = itemMap.keys.every((k) => int.tryParse(k.toString()) != null);
      if (numericKeys) {
        final headers = ['id','title','description','qrData','category','inventoryNumber','dateOfPurchase','price','location','status','note','createdAt','iconCodePoint','iconFontFamily'];
        final pairs = <MapEntry<int, dynamic>>[];
        for (final k in itemMap.keys) pairs.add(MapEntry(int.parse(k.toString()), itemMap[k]));
        pairs.sort((a,b) => a.key.compareTo(b.key));
        final remapped = <String, dynamic>{};
        for (var i=0;i<pairs.length && i<headers.length;i++) remapped[headers[i].toLowerCase()] = pairs[i].value;
        itemMap = remapped;
      }

      final normalized = <String, dynamic>{};
      for (final k in itemMap.keys) normalized[_normalizeKey(k.toString())] = itemMap[k];

      String getStr(List<String> aliases) {
        for (final a in aliases) {
          final val = normalized[_normalizeKey(a)];
          if (val != null) return _stripQuotes(val);
        }
        return '';
      }

      Object? getRaw(List<String> aliases) {
        for (final a in aliases) {
          final val = normalized[_normalizeKey(a)];
          if (val != null) return val;
        }
        return null;
      }

      final idRaw = getStr(['id','Id','ID','ident','identifikator']);
      final id = idRaw.isNotEmpty ? idRaw : DateTime.now().microsecondsSinceEpoch.toString();

      String title = getStr(['title','name','nazov','názov','label']);
      String description = getStr(['description','desc','note','popis']);
      String category = getStr(['category','cat','kategoria','kategoria','kategória']);
      String qrData = getStr(['qrData','qr','qrcode','qr_data','qrkod','qr_kod','kod']);
      String inventoryNumber = getStr(['inventoryNumber','inventory_no','inventory','sku','inv','cislo']);

      final sortedRaw = getRaw(['sorted']);
      final sorted = (sortedRaw is bool) ? sortedRaw : (sortedRaw?.toString().toLowerCase() == 'true');

      final status = _parseStatus(getRaw(['status']));
      final createdAt = _parseDateTime(getRaw(['createdAt','created_at']));
      final dateOfPurchase = _parseDateTime(getRaw(['dateOfPurchase','date_of_purchase']));
      final price = _parseDouble(getRaw(['price','cena']));
      final location = getStr(['location','place','miesto','miestnost']);
      final note = getStr(['note','notes']);

      final iconCodePoint = _parseInt(getRaw(['iconCodePoint','icon_code_point','icon','iconcp'])) ?? 0;
      final iconFontFamilyRaw = getStr(['iconFontFamily','icon_font_family']);
      final iconFontFamily = iconFontFamilyRaw.isEmpty ? null : iconFontFamilyRaw;

      final titleIsLongDigits = RegExp(r'^\d{12,}$').hasMatch(title);
      final invHasLetters = RegExp(r'[A-Za-z]').hasMatch(inventoryNumber);
      if ((title.isEmpty && inventoryNumber.isNotEmpty) || (titleIsLongDigits && invHasLetters)) {
        final tmp = title;
        title = inventoryNumber;
        inventoryNumber = tmp;
      }

      if (inventoryNumber.isNotEmpty && !inventoryNumber.startsWith('INV-') && RegExp(r'^\d+$').hasMatch(inventoryNumber)) {
        inventoryNumber = 'INV-$inventoryNumber';
      }

      final item = Item(
        id: id,
        title: title,
        description: description,
        category: category,
        qrData: qrData,
        inventoryNumber: inventoryNumber,
        sorted: sorted ?? false,
        status: status,
        createdAt: createdAt,
        dateOfPurchase: dateOfPurchase,
        price: price,
        location: location,
        note: note,
        iconCodePoint: iconCodePoint == 0 ? 0 : iconCodePoint,
        iconFontFamily: iconFontFamily,
      );

      final Box<Item> box = Hive.box<Item>('items_box');
      int? existingIndex;
      for (var i = 0; i < box.length; i++) {
        final v = box.getAt(i);
        if (v != null && v.id == item.id) {
          existingIndex = i;
          break;
        }
      }

      if (existingIndex != null) {
        await box.putAt(existingIndex, item);
      } else {
        await box.put(item.id, item);
      }

      _importedCount++;
    } catch (e, st) {
      debugPrint('ERROR import: $e\n$st');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to save imported item: $e')));
    }
  }

  DateTime? _parseDateTime(Object? v) {
    if (v == null) return null;
    if (v is DateTime) return v;
    try {
      return DateTime.parse(v.toString());
    } catch (_) {
      return null;
    }
  }

  double? _parseDouble(Object? v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  int? _parseInt(Object? v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  AssetStatus _parseStatus(Object? v) {
    if (v == null) return AssetStatus.available;
    if (v is AssetStatus) return v;
    final idx = _parseInt(v) ?? 0;
    if (idx >= 0 && idx < AssetStatus.values.length) return AssetStatus.values[idx];
    return AssetStatus.available;
  }

  Future<void> _debugDumpBox() async {
    try {
      final box = Hive.box<Item>('items_box');
      debugPrint('DEBUG dump: items_box length=${box.length}');
      for (var i = 0; i < box.length; i++) debugPrint('idx=$i value=${box.getAt(i)}');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('odoslané do konzoly')));
    } catch (e, st) {
      debugPrint('ERROR dump: $e\n$st');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Zlyhanie: $e')));
    }
  }

  void _onExportDocPressed() {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Export DOC ')));
  }

  void _onExportPdfPressed() {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Export PDF ')));
  }
}