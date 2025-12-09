// HomePage - preserved features, LIST replaced with reactive ItemsList when not
// in selection mode. Selection-mode still uses the original _items list so
// existing selection behavior remains intact.

import 'dart:typed_data';
import 'dart:convert';

// Web helper for opening a print page (only used on web).
// ignore: avoid_web_libraries_in_flutter
import 'package:qr_sorter/utils/web_helper_stub.dart'
    if (dart.library.html) 'package:qr_sorter/utils/web_helper_web.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:qr_sorter/models/item.dart';
import 'package:qr_sorter/pages/add_item_page.dart';
import 'package:qr_sorter/pages/scan_page.dart';
import 'package:qr_sorter/pages/export_import_page.dart';
import 'package:qr_sorter/services/db_service.dart';
import 'package:qr_sorter/widgets/qr_display.dart';
import 'package:qr_sorter/utils/storage_persistent.dart';
import 'package:qr_sorter/widgets/item_icon.dart';
import 'package:qr_sorter/pages/groups_page.dart';
import 'package:qr_sorter/widgets/items_list.dart';

// Hive used by ItemsList and debug dump
import 'package:hive/hive.dart';

// Printing & PDF widgets
import 'package:printing/printing.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';

// Keep qr_flutter for on-screen QrDisplay widget (UI)
import 'package:qr_flutter/qr_flutter.dart';

// Barcode for SVG generation and vector PDF
import 'package:barcode/barcode.dart';

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final DBService db = DBService();

  List<Item> _items = [];

  // Selection mode state
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  // ICON PALETTE
  static final List<IconData> _iconPalette = [
    Icons.qr_code,
    Icons.inventory,
    Icons.folder,
    Icons.home,
    Icons.work,
    Icons.build,
    Icons.devices,
    Icons.label,
    Icons.devices_other,
    Icons.check_circle,
  ];

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  void _loadItems() {
    setState(() {
      _items = db.getItems();
    });
  }

  Future<bool?> _confirmDelete(BuildContext context, Item item) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Zmazať predmet'),
        content: Text('Zmazať "${item.title}"? Táto akcia je nevratná.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Ukončiť')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Zmazať')),
        ],
      ),
    );
  }

  List<Item> get _selectedItems =>
      _items.where((it) => _selectedIds.contains(it.id)).toList();

  void _enterSelectionMode({String? selectId}) {
    setState(() {
      _selectionMode = true;
      if (selectId != null) _selectedIds.add(selectId);
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedIds.length == _items.length) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(_items.map((e) => e.id));
      }
    });
  }

  void _toggleSelection(Item item) {
    setState(() {
      if (_selectedIds.contains(item.id)) {
        _selectedIds.remove(item.id);
      } else {
        _selectedIds.add(item.id);
      }
    });
  }

  // Apply an icon to a single item and save via db
  Future<void> _applyIconToItem(Item item, IconData icon) async {
    final updated = item.copyWith(
        iconCodePoint: icon.codePoint, iconFontFamily: icon.fontFamily);
    await db.addItem(updated);
    _loadItems();
  }

  // Bulk apply icon to currently selected items
  Future<void> _applyIconToSelected(IconData icon) async {
    final selected = _selectedItems;
    for (final it in selected) {
      final updated = it.copyWith(
          iconCodePoint: icon.codePoint, iconFontFamily: icon.fontFamily);
      await db.addItem(updated);
    }
    _loadItems();
    _exitSelectionMode();
  }

  // Show icon picker dialog (reusable)
  Future<IconData?> _showIconPicker(
      {required BuildContext context, IconData? initial}) {
    IconData? picked = initial;
    return showDialog<IconData>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Zvoľte ikonu'),
        content: SizedBox(
          width: double.maxFinite,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _iconPalette.map((ic) {
              final selected = picked?.codePoint == ic.codePoint;
              return GestureDetector(
                onTap: () {
                  picked = ic;
                  Navigator.of(ctx).pop(ic);
                },
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.purple.withOpacity(.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: selected
                        ? Border.all(color: Colors.purple, width: 1.5)
                        : null,
                  ),
                  child: Icon(ic, size: 32, color: Colors.black87),
                ),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Ukončiť'))
        ],
      ),
    );
  }

  // Generate QR PNG bytes locally using QrPainter (not used for native vector PDF).
  Future<Uint8List> _generateQrPngBytes(String data, {int size = 400}) async {
    final painter = QrPainter(
      data: data,
      version: QrVersions.auto,
      gapless: true,
      color: const Color(0xFF000000),
      embeddedImageStyle: null,
    );
    final bd = await painter.toImageData(size.toDouble());
    if (bd == null) throw Exception('Generovanie QR zlyhalo');
    return bd.buffer.asUint8List();
  }

  // === Item dialog ===
  void _showItemDialog(Item item) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Item dialog',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder:
          (BuildContext ctx, Animation<double> anim1, Animation<double> anim2) {
        final mq = MediaQuery.of(ctx);
        final double maxWidth = mq.size.width * 0.9;
        final double dialogWidth = maxWidth.clamp(280.0, 700.0);
        final double maxHeight = mq.size.height * 0.9;

        return SafeArea(
          child: Builder(builder: (innerCtx) {
            return Center(
              child: Material(
                color: Theme.of(innerCtx).dialogBackgroundColor,
                elevation: 24,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: dialogWidth, maxHeight: maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                  child: Text(item.title,
                                      style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600))),
                              IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () =>
                                      Navigator.of(innerCtx).pop()),
                            ]),
                        const SizedBox(height: 8),
                        if ((item.description).isNotEmpty) ...[
                          Text(item.description),
                          const SizedBox(height: 12),
                        ],
                        SizedBox(
                          width: 200,
                          height: 200,
                          child: Center(
                            child: Builder(builder: (_) {
                              try {
                                final data = item.qrData.isNotEmpty
                                    ? item.qrData
                                    : item.inventoryNumber;
                                return QrDisplay(data: data, size: 180);
                              } catch (e, st) {
                                debugPrint('Chyba zobrazeniaQR: $e\n$st');
                                return const Icon(Icons.broken_image,
                                    size: 64, color: Colors.red);
                              }
                            }),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(item.inventoryNumber,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.black54)),
                        const SizedBox(height: 16),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: dialogWidth),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  TextButton(
                                      onPressed: () =>
                                          Navigator.of(innerCtx).pop(),
                                      child: const Text('Ukončiť')),
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: () async {
                                      Navigator.of(innerCtx).pop();
                                      await _printSingle(item);
                                    },
                                    child: const Text('Tlač'),
                                  ),
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: () async {
                                      Navigator.of(innerCtx).pop();
                                      await _editItemDialog(item);
                                    },
                                    child: const Text('Upraviť'),
                                  ),
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: () async {
                                      final confirmed = await _confirmDelete(context, item);
                                      if (confirmed == true) {
                                        try {
                                          await db.deleteItem(item.id);
                                          _loadItems();
                                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Zmazané "${item.title}"')));
                                        } catch (e) {
                                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Zmazanie zlyhalo: $e')));
                                        }
                                      }
                                      Navigator.of(innerCtx).pop();
                                    },
                                    child: const Text('Vymazať', style: TextStyle(color: Colors.red)),
                                  ),
                                ]),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
      transitionBuilder: (ctx, anim1, anim2, child) {
        return FadeTransition(
            opacity: CurvedAnimation(parent: anim1, curve: Curves.easeOut),
            child: child);
      },
    );
  }

  // Print multiple selected items (quantity applies to each selected item).
  Future<void> _printSelected() async {
    final selected = _selectedItems;
    if (selected.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Nie sú vybrané žiadne predmety')));
      }
      return;
    }

    final qty = await showDialog<int>(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController(text: '1');
        return AlertDialog(
          title: const Text('Tlač QR kódu'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'Koľko kópií chcete vytlačiť?'),
            const SizedBox(height: 12),
            TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Množstvo', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            Text('Vybraté predmety: ${selected.length}'),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: const Text('Ukončiť')),
            TextButton(
              onPressed: () {
                final v = int.tryParse(controller.text.trim()) ?? 1;
                Navigator.of(ctx).pop(v > 0 ? v : 1);
              },
              child: const Text('Print'),
            ),
          ],
        );
      },
    );

    if (!mounted) return;
    if (qty == null || qty <= 0) return;

    await _printMultiple(selected, qty);
    _exitSelectionMode();
  }

  // === REPLACED PRINT METHOD: use v30 approach ===
  Future<void> _printMultiple(List<Item> items, int copiesPerItem) async {
    try {
      final List<String> expandedData = <String>[];
      final List<Item> expandedItems = <Item>[];

      for (final it in items) {
        final data = it.qrData.isNotEmpty ? it.qrData : it.inventoryNumber;
        for (int i = 0; i < copiesPerItem; i++) {
          expandedData.add(data);
          expandedItems.add(it);
        }
      }

      if (expandedItems.isEmpty) return;

      if (kIsWeb) {
        try {
          const double svgSizePx = 800.0;
          const HtmlEscape esc = HtmlEscape(HtmlEscapeMode.element);

          final StringBuffer labels = StringBuffer();
          for (int i = 0; i < expandedItems.length; i++) {
            final String qrData = expandedData[i];
            final String titleEsc = esc.convert(expandedItems[i].title);
            final String invEsc = esc.convert(expandedItems[i].inventoryNumber);
            final String qrSvg = Barcode.qrCode().toSvg(qrData,
                width: svgSizePx, height: svgSizePx, drawText: false);

            labels.write('''
<div class="label">
  <div class="qr-wrapper">
    $qrSvg
  </div>
  <div class="title">$titleEsc</div>
  <div class="inv">$invEsc</div>
</div>
''');
          }

          final String htmlPage = '''
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<title>Print labels</title>
<style>
  @media print {
    @page { size: A4; margin: 8mm; }
    body { margin: 0; padding: 8mm; -webkit-print-color-adjust: exact; }
  }
  body {
    font-family: Arial, sans-serif;
    margin: 0;
    padding: 8mm;
    background: #fff;
    -webkit-print-color-adjust: exact;
  }
  .page { width: 210mm; }
  .label {
    width: 50mm;
    height: 30mm;
    box-sizing: border-box;
    border: 0.2mm solid #000;
    display: inline-block;
    margin: 2mm;
    padding: 2mm;
    text-align: center;
    vertical-align: top;
    overflow: hidden;
  }
  .qr-wrapper {
    width: 44mm;
    height: 18mm;
    display: flex;
    align-items: center;
    justify-content: center;
    margin: 0 auto 4px;
  }
  .qr-wrapper svg {
    width: 100%;
    height: 100%;
    display: block;
  }
  .title { font-size: 9px; line-height: 1; margin-top: 1px; }
  .inv { font-size: 8px; line-height: 1; color: #333; }
</style>
</head>
<body>
  <div class="page">
    ${labels.toString()}
  </div>
  <script>
    window.onload = function() {
      setTimeout(function() {
        window.focus();
        try { window.print(); } catch(e) {}
      }, 250);
    };
  </script>
</body>
</html>
''';

          openHtmlPage(htmlPage);
          return;
        } catch (e, st) {
          debugPrint('Web HTML zlyhalo, tlačím v PDF: $e\n$st');
        }
      }

      final doc = pw.Document();

      const double stickerWidthMm = 50.0;
      const double stickerHeightMm = 30.0;
      const PdfPageFormat pageFormat = PdfPageFormat.a4;
      final double pageWidth = pageFormat.width;
      final double pageHeight = pageFormat.height;
      const double stickerW = stickerWidthMm * PdfPageFormat.mm;
      const double stickerH = stickerHeightMm * PdfPageFormat.mm;

      final int perRow = (pageWidth / stickerW).floor().clamp(1, 100);
      final int perCol = (pageHeight / stickerH).floor().clamp(1, 100);
      final int perPage = perRow * perCol;

      int remaining = expandedItems.length;
      int pageStart = 0;
      while (remaining > 0) {
        final int thisPageCount = remaining >= perPage ? perPage : remaining;

        doc.addPage(
          pw.Page(
            pageFormat: pageFormat,
            build: (context) {
              final rows = <pw.Widget>[];
              int placed = 0;
              for (int r = 0; r < perCol; r++) {
                final children = <pw.Widget>[];
                for (int c = 0; c < perRow; c++) {
                  if (placed < thisPageCount) {
                    final int index = pageStart + placed;
                    final Item cur = expandedItems[index];
                    final String data = cur.qrData.isNotEmpty
                        ? cur.qrData
                        : cur.inventoryNumber;
                    children.add(
                      pw.Container(
                        width: stickerW,
                        height: stickerH,
                        padding: const pw.EdgeInsets.all(4),
                        child: pw.Column(
                          mainAxisAlignment: pw.MainAxisAlignment.center,
                          children: [
                            pw.Container(
                              width: stickerW - 12,
                              height: stickerW - 12,
                              child: pw.BarcodeWidget(
                                barcode: pw.Barcode.qrCode(),
                                data: data,
                                drawText: false,
                                color: PdfColors.black,
                              ),
                            ),
                            pw.SizedBox(height: 3 * PdfPageFormat.mm),
                            pw.Text(cur.title,
                                style: const pw.TextStyle(fontSize: 9),
                                textAlign: pw.TextAlign.center),
                            pw.Text(cur.inventoryNumber,
                                style: const pw.TextStyle(fontSize: 8),
                                textAlign: pw.TextAlign.center),
                          ],
                        ),
                        decoration: pw.BoxDecoration(
                            border: pw.Border.all(
                                color: PdfColors.black, width: .2)),
                      ),
                    );
                    placed++;
                  } else {
                    children
                        .add(pw.Container(width: stickerW, height: stickerH));
                  }
                }
                rows.add(pw.Row(
                    children: children,
                    mainAxisAlignment: pw.MainAxisAlignment.center));
              }
              return pw.Column(children: rows);
            },
          ),
        );

        remaining -= thisPageCount;
        pageStart += thisPageCount;
      }

      final pdfBytes = await doc.save();
      await Printing.layoutPdf(onLayout: (PdfPageFormat _) async => pdfBytes);
    } catch (e, st) {
      debugPrint('Tlač zlyhala: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Tlač zlyhala: $e')));
      }
    }
  }
  // === END PRINT METHOD ===

  Future<void> _printSingle(Item item) async {
    await _printMultiple([item], 1);
  }

  Future<void> _editItemDialog(Item item) async {
    final titleCtrl = TextEditingController(text: item.title);
    final descCtrl = TextEditingController(text: item.description);
    final qrCtrl = TextEditingController(text: item.qrData);
    final categoryCtrl = TextEditingController(text: item.category);
    final departmentCtrl = TextEditingController(text: item.location);
    final inventoryCtrl = TextEditingController(text: item.inventoryNumber);

    AssetStatus currentStatus = item.status;
    int currentIcon = item.iconCodePoint;
    String? currentFont = item.iconFontFamily;

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Upraviť predmet'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Názov'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Title required' : null),
              const SizedBox(height: 8),
              TextFormField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Popis')),
              const SizedBox(height: 8),
              TextFormField(controller: qrCtrl, decoration: const InputDecoration(labelText: 'QR data')),
              const SizedBox(height: 8),
              TextFormField(controller: categoryCtrl, decoration: const InputDecoration(labelText: 'Skupina')),
              const SizedBox(height: 8),
              TextFormField(controller: inventoryCtrl, decoration: const InputDecoration(labelText: 'Inventárne číslo')),
              const SizedBox(height: 8),
              TextFormField(controller: departmentCtrl, decoration: const InputDecoration(labelText: 'Oddelenie / Zodpovedný prac.')),
              const SizedBox(height: 12),
              Row(children: [
                const Text('Icon:'),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () async {
                    final chosen = await _showIconPicker(context: context, initial: IconData(currentIcon, fontFamily: currentFont));
                    if (chosen != null) {
                      currentIcon = chosen.codePoint;
                      currentFont = chosen.fontFamily;
                    }
                  },
                  child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(6)), child: Icon(IconData(currentIcon, fontFamily: currentFont), size: 28)),
                ),
              ]),
              const SizedBox(height: 12),
              DropdownButtonFormField<AssetStatus>(
                  initialValue: currentStatus,
                  decoration: const InputDecoration(labelText: 'stav'),
                  items: AssetStatus.values.map((s) {
                    final name = s.toString().split('.').last;
                    return DropdownMenuItem(value: s, child: Text(name));
                  }).toList(),
                  onChanged: (v) {
                    if (v != null) currentStatus = v;
                  }),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Ukončiť')),
          TextButton(
            onPressed: () async {
              if (formKey.currentState?.validate() ?? true) {
                final updated = item.copyWith(
                  title: titleCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  qrData: qrCtrl.text.trim(),
                  category: categoryCtrl.text.trim(),
                  inventoryNumber: inventoryCtrl.text.trim(),
                  location: departmentCtrl.text.trim(),
                  status: currentStatus,
                  iconCodePoint: currentIcon,
                  iconFontFamily: currentFont,
                );
                await db.addItem(updated);
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Uložiť'),
          ),
        ],
      ),
    );

    if (result == true) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Predmet upravený')));
    }
  }

   // Wrapper callback used by ItemsList when user presses Edit
  void _onEdit(Item item, int index) {
    debugPrint('HOME: _onEdit called for id=${item.id}'); // temporary debug to confirm tap works
    _showItemDialog(item);
  }

  // Wrapper callback used by ItemsList when user presses Delete
  Future<void> _onDelete(Item item, int index) async {
    final confirmed = await _confirmDelete(context, item);
    if (confirmed != true) return;
    try {
      await db.deleteItem(item.id);
      _loadItems();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Zmazané "${item.title}"')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Zmazanie zlyhalo: $e')));
    }
  }

  Future<void> _openExportImport() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ExportImportPage()));
    _loadItems();
  }

  Future<void> _dumpBox() async {
    try {
      final box = Hive.box<Item>('Predmety');
      debugPrint('HOME dump: items_box length=${box.length}');
      for (var i = 0; i < box.length; i++) {
        final v = box.getAt(i);
        debugPrint('HOME dump: idx=$i value=$v (type=${v.runtimeType})');
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Dumped items_box to console')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Dump failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep backward-compatible _items for selection mode and other logic:
    _items = db.getItems();

    return Scaffold(
      backgroundColor: const Color(0xFFFBF6F9),
      appBar: AppBar(
        title: const Text('Inventár'),
        elevation: 0.5,
        actions: [
          IconButton(
              icon: const Icon(Icons.import_export),
              tooltip: 'Export / Import',
              onPressed: () async {
                await _openExportImport();
              },
            ),

            // Print selected (show only when multiple items selected)
            if (_selectedIds.length > 1)
              IconButton(
                icon: const Icon(Icons.print),
                tooltip: 'Vytlačiť vybraté (${_selectedIds.length})',
                onPressed: () async {
                  // _printSelected already prompts for copies and prints the selected items
                  await _printSelected();
                },
              ),

            // Delete selected (appears only when we have selected items).
            if (_selectedIds.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.delete_forever),
                tooltip: 'Vymazať vybraté (${_selectedIds.length})',
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Chcete zmazať vybraný predmet?'),
                      content: Text(
                          'Vymazať ${_selectedIds.length} vybrané predmet(y)? Táto akcia je nevratná.'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('Ukončiť')),
                        TextButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text('Vymazať', style: TextStyle(color: Colors.red))),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    try {
                      for (final id in _selectedIds.toList()) {
                        await db.deleteItem(id);
                      }
                      _selectedIds.clear();
                      _loadItems();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Mazanie úspežné')));
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Mazanie zlyhalo: $e')));
                      }
                    }
                  }
                },
              ),

            IconButton(
              tooltip: 'Skupiny/ Oddelenia',
              icon: const Icon(Icons.folder_open),
              onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const GroupsPage()))
                  .then((_) => setState(() {})),
            ),
            IconButton(
              tooltip: 'Debug',
              icon: const Icon(Icons.bug_report_outlined),
              onPressed: _dumpBox,
            ),
          ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Expanded(
                child: _items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.inbox, size: 48, color: Colors.black26),
                              SizedBox(height: 12),
                              Text('Dáta prázdne', style: TextStyle(fontSize: 18)),
                              SizedBox(height: 8),
                              Text('Stalčte + na pridanie', style: TextStyle(color: Colors.black45)),
                            ],
                          ),
                        ),
                      )
                    : _selectionMode
                        ? ListView.separated(
                            itemCount: _items.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final Item it = _items[i];
                              final bool selected = _selectedIds.contains(it.id);
                              return Card(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                elevation: 2,
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                                  leading: SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: Center(child: Checkbox(value: selected, onChanged: (_) => _toggleSelection(it))),
                                  ),
                                  title: Text(it.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  subtitle: Text(it.category.isEmpty ? it.description : '${it.description} • ${it.category}'),
                                  trailing: Icon(it.sorted ? Icons.check_circle : Icons.qr_code, color: it.sorted ? Colors.green : Colors.grey),
                                  onTap: () {
                                    _toggleSelection(it);
                                  },
                                  onLongPress: () {
                                    _enterSelectionMode(selectId: it.id);
                                  },
                                ),
                              );
                            },
                          )
                        : ItemsList(
                            onEdit: (item, index) => _onEdit(item, index),
                            onDelete: (item, index) => _onDelete(item, index),
                            selectedIds: _selectedIds,
                            onToggleSelect: (item) {
                              setState(() {
                                if (_selectedIds.contains(item.id)) {
                                  _selectedIds.remove(item.id);
                                } else {
                                  _selectedIds.add(item.id);
                                }
                              });
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            heroTag: 'skener',
            tooltip: 'Skener',
            mini: true,
            child: const Icon(Icons.qr_code_scanner),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const ScanPage()));
              _loadItems();
            },
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'Pridať',
            tooltip: 'Pridať',
            child: const Icon(Icons.add),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const AddItemPage()));
              _loadItems();
            },
          ),
        ],
      ),
    );
  }
}