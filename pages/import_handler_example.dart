// No change needed here — this file uses FilePicker.platform which is now
// web-capable (opens native file dialog on web). Keep it as your import logic
// and call it from the UI.
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:qr_sorter/stubs/file_picker.dart';

Future<void> importCsvHandler(
  BuildContext context,
  Future<void> Function(Map<String, dynamic>) addItemCallback,
) async {
  final result = await FilePicker.platform.pickFiles(
    allowMultiple: false,
    type: FileType.custom,
    allowedExtensions: ['csv', 'txt'],
    withData: true,
  );

  if (result == null || result.files.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Import cancelled')));
    return;
  }

  final file = result.files.first;

  final Uint8List? bytes = file.bytes;
  if (bytes == null || bytes.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selected file is empty')));
    return;
  }

  final String csvText;
  try {
    csvText = utf8.decode(bytes);
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to decode file as UTF-8')));
    return;
  }

  final lines = csvText.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  if (lines.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CSV contains no data')));
    return;
  }

  final header = lines.first.split(',').map((s) => s.trim()).toList();
  final hasHeader = header.isNotEmpty &&
      header.any((h) => h.toLowerCase().contains('name') || h.toLowerCase().contains('sku') || h.toLowerCase().contains('id'));
  final dataLines = hasHeader ? lines.sublist(1) : lines;

  int imported = 0;
  for (final line in dataLines) {
    final cols = line.split(',').map((s) => s.trim()).toList();
    if (cols.isEmpty || cols.every((c) => c.isEmpty)) continue;

    final itemMap = <String, dynamic>{
      'name': cols.isNotEmpty ? cols[0] : '',
      'sku': cols.length > 1 ? cols[1] : '',
      'quantity': cols.length > 2 ? int.tryParse(cols[2]) ?? 0 : 0,
    };

    try {
      await addItemCallback(itemMap);
      imported++;
    } catch (e) {
      // ignore individual row failures for now
    }
  }

  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported $imported items')));
}