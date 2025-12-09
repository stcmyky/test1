import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_sorter/models/item.dart';
import 'package:qr_sorter/services/db_service.dart';
import 'package:qr_sorter/widgets/qr_display.dart';
import 'package:qr_sorter/utils/qr_payload.dart';

class AddItemPage extends StatefulWidget {

  final Map<String, String>? initialData;

  const AddItemPage({super.key, this.initialData});

  @override
  State<AddItemPage> createState() => _AddItemPageState();
}

class _AddItemPageState extends State<AddItemPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _qrDataCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _inventoryCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  DateTime? _dateOfPurchase;
  AssetStatus _status = AssetStatus.vacant;

  @override
  void initState() {
    super.initState();

    // Auto-generate an inventory number by default
    final generated = 'INV-${DateTime.now().millisecondsSinceEpoch}';

    // If initialData provided (e.g. from QR scan), prefill the controllers.
    final init = widget.initialData;
    if (init != null) {
      _titleCtrl.text = init['Názov'] ?? '';
      _descriptionCtrl.text = init['popis'] ?? '';
      _qrDataCtrl.text = init['qrData'] ?? '';
      _categoryCtrl.text = init['Kategória'] ?? '';
      _inventoryCtrl.text =
          init['inventárne číslo']?.isNotEmpty == true ? init['inventárne číslo']! : generated;
      _priceCtrl.text = init['cena'] ?? '';
      _locationCtrl.text = init['Umiestnenie'] ?? '';
      _noteCtrl.text = init['poznámka'] ?? '';

      // parse date if provided (ISO)
      final dRaw = init['dátum nákupu'];
      if (dRaw != null && dRaw.isNotEmpty) {
        try {
          _dateOfPurchase = DateTime.parse(dRaw);
        } catch (_) {
          _dateOfPurchase = null;
        }
      }

      // parse status index if present
      final statusRaw = init['stav'];
      if (statusRaw != null && statusRaw.isNotEmpty) {
        final idx = int.tryParse(statusRaw);
        if (idx != null && idx >= 0 && idx < AssetStatus.values.length) {
          _status = AssetStatus.values[idx];
        }
      }
    } else {
      _inventoryCtrl.text = generated;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descriptionCtrl.dispose();
    _qrDataCtrl.dispose();
    _categoryCtrl.dispose();
    _inventoryCtrl.dispose();
    _priceCtrl.dispose();
    _locationCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfPurchase ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
    );
    if (picked != null) {
      setState(() {
        _dateOfPurchase = picked;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final title = _titleCtrl.text.trim();
    final description = _descriptionCtrl.text.trim();
    // Note: we'll compute and store the canonical JSON payload into qrData
    final category = _categoryCtrl.text.trim();
    final inventoryNumber = _inventoryCtrl.text.trim();
    final price =
        _priceCtrl.text.isEmpty ? null : double.tryParse(_priceCtrl.text);
    final location = _locationCtrl.text.trim();
    final note = _noteCtrl.text.trim();

    // Build a temporary Item (without qrData) to generate the JSON payload consistently
    final tempItem = Item(
      id: id,
      title: title,
      description: description,
      qrData: '', // will be overwritten by payload
      category: category,
      sorted: false,
      createdAt: DateTime.now(),
      inventoryNumber: inventoryNumber,
      dateOfPurchase: _dateOfPurchase,
      price: price,
      location: location,
      status: _status,
      note: note,
      iconCodePoint: 0,
      iconFontFamily: null,
    );

    // Generate the JSON payload and store it into item's qrData so previews, exports and saved QR match
    final canonicalQrPayload = itemToQrPayload(tempItem);
    // Optionally update the QR data text field so the UI shows the canonical payload
    _qrDataCtrl.text = canonicalQrPayload;

    // Now create the final item with the canonical qrData
    final item = tempItem.copyWith(qrData: canonicalQrPayload);

    try {
      await DBService().addItem(item);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Uložené')));
        Navigator.of(context).pop(true); // indicate saved
      }
    } catch (e) {
      debugPrint('Uloženie zlyhalo: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Uloženie zlyhalo: $e')));
      }
    }
  }

  String _formatDate(DateTime? d) {
    if (d == null) return 'Nenastavné';
    return DateFormat.yMMMd().format(d);
  }

  String _assetStatusLabel(AssetStatus s) {
    switch (s) {
      case AssetStatus.available:
        return 'Dostupné';
      case AssetStatus.reserved:
        return 'Rezervované';
      case AssetStatus.inService:
        return 'V používaní';
      case AssetStatus.broken:
        return 'V oprave';
      case AssetStatus.vacant:
        return 'Voľné';
      case AssetStatus.loaned:
        return 'Vypožičané';
      case AssetStatus.damaged:
        return 'Poškodené';
      case AssetStatus.writtenOff:
        return 'Odpísané';
      default:
        return s.toString().split('.').last;
    }
  }

  // Build a lightweight Item object from the current form state for QR preview
  Item _previewItemFromForm() {
    final price = _priceCtrl.text.isEmpty ? null : double.tryParse(_priceCtrl.text);
    return Item(
      id: 'Zobrazenie',
      title: _titleCtrl.text.trim(),
      description: _descriptionCtrl.text.trim(),
      qrData: _qrDataCtrl.text.trim(),
      category: _categoryCtrl.text.trim(),
      sorted: false,
      createdAt: DateTime.now(),
      inventoryNumber: _inventoryCtrl.text.trim(),
      dateOfPurchase: _dateOfPurchase,
      price: price,
      location: _locationCtrl.text.trim(),
      status: _status,
      note: _noteCtrl.text.trim(),
      iconCodePoint: 0,
      iconFontFamily: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewItem = _previewItemFromForm();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pridať'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // QR preview (updates when relevant form fields change)
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('QR zobrazenie', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: 160,
                      height: 160,
                      child: Center(
                        child: QrDisplay(
                          data: itemToQrPayload(previewItem),
                          size: 140,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),

              // Title (required)
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                    labelText: 'Názov', border: OutlineInputBorder()),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Prosím vložte názov'
                    : null,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Description
              TextFormField(
                controller: _descriptionCtrl,
                decoration: const InputDecoration(
                    labelText: 'Popis', border: OutlineInputBorder()),
                minLines: 1,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // QR data (optional) - now will reflect the canonical JSON payload on save
              TextFormField(
                controller: _qrDataCtrl,
                decoration: const InputDecoration(
                    labelText: 'QR data', border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Category
              TextFormField(
                controller: _categoryCtrl,
                decoration: const InputDecoration(
                    labelText: 'Kategória', border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Inventory number (auto-generated but editable)
              TextFormField(
                controller: _inventoryCtrl,
                decoration: const InputDecoration(
                    labelText: 'Inventárne číslo',
                    border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Date of purchase
              Row(
                children: [
                  Expanded(
                    child: InputDecorator(
                      decoration: const InputDecoration(
                          labelText: 'Dátum nákupu',
                          border: OutlineInputBorder()),
                      child: Row(
                        children: [
                          Expanded(child: Text(_formatDate(_dateOfPurchase))),
                          TextButton(
                            onPressed: _pickDate,
                            child: const Text('Zvoľte'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Price
              TextFormField(
                controller: _priceCtrl,
                decoration: const InputDecoration(
                    labelText: 'Cena',
                    prefixText: '\€',
                    border: OutlineInputBorder()),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: (v) {
                  if (v == null || v.isEmpty) return null;
                  return double.tryParse(v) == null
                      ? 'Vložený údaj je nesprávny'
                      : null;
                },
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Location / Department / Responsible
              TextFormField(
                controller: _locationCtrl,
                decoration: const InputDecoration(
                    labelText: 'Oddelenie / Miestnosť / Zodpovedný',
                    border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Status dropdown
              DropdownButtonFormField<AssetStatus>(
                initialValue: _status,
                decoration: const InputDecoration(
                    labelText: 'Stav predmetu', border: OutlineInputBorder()),
                items: AssetStatus.values.map((s) {
                  final text = _assetStatusLabel(s);
                  return DropdownMenuItem(value: s, child: Text(text));
                }).toList(),
                onChanged: (v) =>
                    setState(() => _status = v ?? AssetStatus.available),
              ),
              const SizedBox(height: 12),

              // Note / Manufacturer / Type
              TextFormField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                    labelText: 'Poznámka / Výrobca / Typ',
                    border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 18),

              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.save),
                      label: const Text(''),
                      onPressed: _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}