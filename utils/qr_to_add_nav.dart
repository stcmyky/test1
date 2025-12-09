import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_sorter/pages/add_item_page.dart';

/// Robust QR -> initialData parser for AddItemPage
Map<String, String> parseQrIntoInitialData(String raw) {
  final out = <String, String>{};
  final trimmed = raw.trim();
  out['qrData'] = trimmed;

  // 1) Try JSON first (preferred)
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is Map) {
      out['title'] = (decoded['title'] ?? decoded['name'] ?? '').toString();
      out['description'] =
          (decoded['description'] ?? decoded['desc'] ?? decoded['note'] ?? '')
              .toString();
      out['category'] = (decoded['category'] ?? decoded['cat'] ?? '').toString();
      out['inventoryNumber'] = (decoded['inventoryNumber'] ??
              decoded['sku'] ??
              decoded['inventory'] ??
              decoded['inv'] ??
              '')
          .toString();
      out['price'] = (decoded['price'] ?? '').toString();
      out['location'] = (decoded['location'] ?? '').toString();
      out['note'] = (decoded['note'] ?? '').toString();
      if (decoded['dateOfPurchase'] != null) {
        out['dateOfPurchase'] = decoded['dateOfPurchase'].toString();
      }
      if (decoded['status'] != null) {
        out['status'] = decoded['status'].toString();
      }
      _normalizeInventoryAndTitle(out);
      return out;
    }
  } catch (_) {}

  // 2) key=value or key: value pairs separated by common separators
  final pairSeparators = RegExp(r'[,\n;|]+');
  final tokens = trimmed.split(pairSeparators).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  final kv = <String, String>{};
  for (final t in tokens) {
    if (t.contains(':')) {
      final idx = t.indexOf(':');
      final k = t.substring(0, idx).trim().toLowerCase();
      final v = t.substring(idx + 1).trim();
      kv[k] = v;
    } else if (t.contains('=')) {
      final idx = t.indexOf('=');
      final k = t.substring(0, idx).trim().toLowerCase();
      final v = t.substring(idx + 1).trim();
      kv[k] = v;
    }
  }
  if (kv.isNotEmpty) {
    String tryGet(List<String> keys) {
      for (final k in keys) {
        if (kv.containsKey(k)) return kv[k]!;
      }
      return '';
    }

    out['title'] = tryGet(['title', 'name', 'nazov', 'názov']);
    out['description'] = tryGet(['description', 'desc', 'note', 'popis']);
    out['category'] = tryGet(['category', 'cat', 'kategoria']);
    out['inventoryNumber'] = tryGet(['inventory', 'inventorynumber', 'sku', 'inv', 'cislo']);
    out['price'] = tryGet(['price', 'cena']);
    out['location'] = tryGet(['location', 'place', 'miesto']);
    _normalizeInventoryAndTitle(out);
    if (out.keys.length > 1 && (out['title']?.isNotEmpty == true || out['inventoryNumber']?.isNotEmpty == true)) {
      return out;
    }
  }

  // 3) newline-separated heuristic: "title\ninventory" or "inventory\ntitle"
  final nlParts = trimmed.split(RegExp(r'[\r\n]+')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  if (nlParts.length >= 2) {
    final p0inv = _looksLikeInventory(nlParts[0]);
    final p1inv = _looksLikeInventory(nlParts[1]);
    if (p0inv && !p1inv) {
      out['inventoryNumber'] = nlParts[0];
      out['title'] = nlParts[1];
    } else if (p1inv && !p0inv) {
      out['inventoryNumber'] = nlParts[1];
      out['title'] = nlParts[0];
    } else {
      out['title'] = nlParts[0];
      out['inventoryNumber'] = nlParts[1];
    }
    _normalizeInventoryAndTitle(out);
    return out;
  }

  // 4) comma-separated fallback
  if (trimmed.contains(',')) {
    final parts = trimmed.split(',').map((s) => s.trim()).toList();
    if (parts.length == 1) {
      out['qrData'] = parts[0];
    } else if (parts.length == 2) {
      if (_looksLikeInventory(parts[0]) && !_looksLikeInventory(parts[1])) {
        out['inventoryNumber'] = parts[0];
        out['title'] = parts[1];
      } else if (_looksLikeInventory(parts[1]) && !_looksLikeInventory(parts[0])) {
        out['inventoryNumber'] = parts[1];
        out['title'] = parts[0];
      } else {
        out['title'] = parts[0];
        out['inventoryNumber'] = parts[1];
      }
    } else {
      out['title'] = parts[0];
      final invIdx = parts.indexWhere((p) => _looksLikeInventory(p));
      out['inventoryNumber'] = invIdx >= 0 ? parts[invIdx] : (parts.length > 1 ? parts[1] : '');
      if (parts.length > 2) out['description'] = parts.sublist(2).join(', ');
    }
    _normalizeInventoryAndTitle(out);
    return out;
  }

  // 5) single-token heuristics
  if (_looksLikeInventory(trimmed)) {
    out['inventoryNumber'] = trimmed;
    _normalizeInventoryAndTitle(out);
    return out;
  }

  // If single token that's not an inventory id, treat as title
  if (trimmed.isNotEmpty && !trimmed.contains(RegExp(r'\s')) && !_looksLikeInventory(trimmed)) {
    out['title'] = trimmed;
    _normalizeInventoryAndTitle(out);
    return out;
  }

  // Nothing matched — leave qrData only
  return out;
}

bool _looksLikeInventory(String s) {
  final trimmed = s.trim();
  if (trimmed.isEmpty) return false;
  // use case-insensitive RegExp via constructor option (no inline (?i))
  if (RegExp(r'^inv[-_ ]?\d+$', caseSensitive: false).hasMatch(trimmed)) return true;
  if (RegExp(r'^\d{8,}$').hasMatch(trimmed)) return true;
  if (RegExp(r'^[A-Za-z0-9\-_.]{6,20}$').hasMatch(trimmed) && RegExp(r'\d').hasMatch(trimmed)) return true;
  return false;
}

void _normalizeInventoryAndTitle(Map<String, String> out) {
  final inv = (out['inventoryNumber'] ?? '').trim();
  final title = (out['title'] ?? '').trim();

  if (inv.isEmpty && _looksLikeInventory(title)) {
    out['inventoryNumber'] = title;
    out['title'] = '';
    return;
  }

  if (title.isNotEmpty && RegExp(r'^\d{8,}$').hasMatch(title) && !_looksLikeInventory(inv) && inv.isNotEmpty) {
    final tmp = out['title'];
    out['title'] = out['inventoryNumber'] ?? '';
    out['inventoryNumber'] = tmp ?? '';
    return;
  }

  if (out['inventoryNumber'] != null) {
    var v = out['inventoryNumber']!.trim();
    if (RegExp(r'^\d{6,}$').hasMatch(v) && !v.toLowerCase().startsWith('inv')) {
      v = 'INV-$v';
    }
    out['inventoryNumber'] = v;
  }
}

/// Navigate to AddItemPage with parsed initialData. Adds debug prints and error handling.
Future<void> navigateToAddPreFilled(BuildContext context, String rawQr) async {
  try {
    final initial = parseQrIntoInitialData(rawQr);
    debugPrint('NAVIGATE: rawQr="$rawQr" parsed=$initial');
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AddItemPage(initialData: initial)),
    );
    debugPrint('NAVIGATE: AddItemPage returned');
  } catch (e, st) {
    debugPrint('NAV-ERROR: $e\n$st');
  }
}