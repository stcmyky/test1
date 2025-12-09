// lib/services/db_service.dart
// DBService: registers generated Hive adapters with explicit generic types,
// opens the typed box, and performs a defensive cleanup of non-Item entries.
//
// After updating this file run `flutter clean`, `flutter pub get`, then `flutter run`.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart'; // <-- needed for Icons.* defaults
import 'package:hive_flutter/hive_flutter.dart';
import 'package:qr_sorter/models/item.dart'; // import the model library (contains part 'item.g.dart')

class DBService {
  static final DBService _instance = DBService._internal();
  factory DBService() => _instance;
  DBService._internal();

  static const String boxName = 'items_box';
  Box<Item>? _box;

  /// Initialize Hive and open the box. Await this at app startup before using DBService.
  Future<void> init() async {
    await Hive.initFlutter();

    _ensureAdapters();

    _box = await Hive.openBox<Item>(boxName);
    debugPrint('Opened Hive box "$boxName" (length=${_box?.length ?? 0})');

    await _removeNonItemEntriesIfAny();
  }

  void _ensureAdapters() {
    try {
      final itemAdapter = ItemAdapter();
      final statusAdapter = AssetStatusAdapter();

      if (!Hive.isAdapterRegistered(itemAdapter.typeId)) {
        Hive.registerAdapter<Item>(itemAdapter);
        debugPrint('Registered ItemAdapter with typeId: ${itemAdapter.typeId}');
      } else {
        debugPrint('ItemAdapter already registered.');
      }

      if (!Hive.isAdapterRegistered(statusAdapter.typeId)) {
        Hive.registerAdapter<AssetStatus>(statusAdapter);
        debugPrint('Registered AssetStatusAdapter with typeId: ${statusAdapter.typeId}');
      } else {
        debugPrint('AssetStatusAdapter already registered.');
      }
    } catch (e, st) {
      debugPrint('Failed to register Hive adapters: $e\n$st');
    }
  }

  Future<void> _removeNonItemEntriesIfAny() async {
    if (_box == null) return;
    try {
      final badKeys = <dynamic>[];
      for (final key in _box!.keys) {
        final val = _box!.get(key);
        if (val is! Item) {
          badKeys.add(key);
        }
      }
      if (badKeys.isNotEmpty) {
        debugPrint('DBService: Found ${badKeys.length} non-Item entries in box. Removing them.');
        for (final k in badKeys) {
          try {
            await _box!.delete(k);
            debugPrint('  Removed non-Item value at key=$k');
          } catch (e, st) {
            debugPrint('  Failed to remove key=$k: $e\n$st');
          }
        }
        debugPrint('DBService: Cleanup complete. Box length=${_box?.length ?? 0}');
      }
    } catch (e, st) {
      debugPrint('DBService: Diagnostic cleanup failed: $e\n$st');
    }
  }

  /// Return all items (or only sorted items if sortedOnly=true).
  List<Item> getItems({bool sortedOnly = false}) {
    final items = _box?.values.toList() ?? <Item>[];
    if (sortedOnly) return items.where((i) => i.sorted).toList();

    items.sort((a, b) {
      final aDt = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDt = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bDt.compareTo(aDt); // newest first
    });
    return items;
  }

  Item _ensureIconDefaults(Item item) {
    // Ensure a sensible default icon so the UI can render immediately after creation/import.
    try {
      final code = item.iconCodePoint;
      final ff = item.iconFontFamily;
      // If code is null or 0, set default Material icon (inventory)
      if (code == 0) {
        return item.copyWith(
          iconCodePoint: Icons.inventory.codePoint,
          iconFontFamily: Icons.inventory.fontFamily,
        );
      }
      // If fontFamily is empty string, convert to null to avoid IconData(fontFamily: '')
      if (ff != null && ff.trim().isEmpty) {
        return item.copyWith(iconFontFamily: null);
      }
    } catch (_) {
      // fallback: return original item
    }
    return item;
  }

  /// Add or replace an item (upsert). This implementation searches the box for
  /// an existing Item whose .id matches the incoming item.id. If found it
  /// replaces the value at the existing Hive key. Otherwise it writes the item
  /// using the item's id as the Hive key (ensures consistent string keys).
  Future<void> addItem(Item item) async {
    if (_box == null) {
      const msg = 'addItem: box is null; did you call and await DBService().init()?';
      debugPrint(msg);
      throw StateError(msg);
    }

    final toSave = _ensureIconDefaults(item);

    debugPrint('addItem called with runtimeType=${toSave.runtimeType}, id=${toSave.id}');
    try {
      dynamic existingKey;
      for (final k in _box!.keys) {
        final v = _box!.get(k);
        if (v is Item && v.id == toSave.id) {
          existingKey = k;
          break;
        }
      }

      if (existingKey != null) {
        await _box!.put(existingKey, toSave);
        debugPrint('addItem: replaced existing key=$existingKey id=${toSave.id}');
      } else {
        await _box!.put(toSave.id, toSave);
        debugPrint('addItem: put new key=${toSave.id}; box length=${_box!.length}');
      }
    } catch (e, st) {
      debugPrint('addItem: Hive put failed: $e\n$st');
      rethrow;
    }
  }

  Future<void> updateItem(Item item) async {
    if (_box == null) {
      debugPrint('updateItem: box is null; did you call DBService().init()?');
      return;
    }
    final toSave = _ensureIconDefaults(item);
    try {
      dynamic existingKey;
      for (final k in _box!.keys) {
        final v = _box!.get(k);
        if (v is Item && v.id == toSave.id) {
          existingKey = k;
          break;
        }
      }
      if (existingKey != null) {
        await _box!.put(existingKey, toSave);
      } else {
        await _box!.put(toSave.id, toSave);
      }
      debugPrint('updateItem: updated "${toSave.title}". box length=${_box!.length}');
    } catch (e, st) {
      debugPrint('updateItem failed: $e\n$st');
      rethrow;
    }
  }

  /// Delete an item by its logical id.
  Future<void> deleteItem(String id) async {
    if (_box == null) {
      debugPrint('deleteItem: box is null; did you call DBService().init()?');
      return;
    }

    try {
      dynamic keyToDelete;
      for (final k in _box!.keys) {
        final v = _box!.get(k);
        if (v is Item && v.id == id) {
          keyToDelete = k;
          break;
        }
      }
      if (keyToDelete != null) {
        await _box!.delete(keyToDelete);
        debugPrint('deleteItem: deleted key=$keyToDelete for id=$id. box length=${_box!.length}');
        return;
      }

      // fallback: attempt to delete by key==id
      await _box!.delete(id);
      debugPrint('deleteItem: attempted delete by key=id ($id). box length=${_box!.length}');
    } catch (e, st) {
      debugPrint('deleteItem failed: $e\n$st');
      rethrow;
    }
  }

  Item? findByQrData(String qrData) {
    try {
      return _box?.values.firstWhere((it) => it.qrData == qrData);
    } catch (_) {
      return null;
    }
  }

  int count() => _box?.length ?? 0;

  List<String> keys() => _box?.keys.map((k) => k.toString()).toList() ?? [];
}