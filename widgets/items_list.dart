import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:qr_sorter/models/item.dart';

class ItemsList extends StatelessWidget {
  final void Function(Item item, int index)? onEdit;
  final Future<void> Function(Item item, int index)? onDelete;
  final void Function(Item item)? onToggleSelect;
  final Set<String> selectedIds;

  const ItemsList({
    Key? key,
    this.onEdit,
    this.onDelete,
    this.onToggleSelect,
    required this.selectedIds,
  }) : super(key: key);

  String _clean(String? s) {
    if (s == null) return '';
    return s.replaceAll('"', '').trim();
  }

  Widget _buildIcon(Item item) {
    // Try to draw using font family first; if that fails, try without fontFamily.
    try {
      final cp = item.iconCodePoint;
      final ff = item.iconFontFamily;
      if (cp != 0) {
        if (ff != null && ff.trim().isNotEmpty) {
          try {
            return Icon(IconData(cp, fontFamily: ff), size: 18);
          } catch (e) {
            debugPrint('IconData with fontFamily failed: $e -- trying without fontFamily');
          }
        }
        // fallback: try IconData with no fontFamily (uses default material icons)
        try {
          return Icon(IconData(cp), size: 18);
        } catch (e) {
          debugPrint('IconData fallback failed: $e');
        }
      }
    } catch (_) {
      // fall through to default icon
    }
    return const Icon(Icons.inventory, size: 18);
  }

  @override
  Widget build(BuildContext context) {
    final box = Hive.box<Item>('items_box');
    return ValueListenableBuilder<Box<Item>>(
      valueListenable: box.listenable(),
      builder: (context, Box<Item> b, _) {
        if (b.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24.0),
            child: Center(child: Text('No items')),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: b.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final item = b.getAt(index)!;
            final selected = selectedIds.contains(item.id);
            final displayTitle = _clean(item.title.isNotEmpty ? item.title : item.id);
            final displayInv = _clean(item.inventoryNumber);

            return Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 40,
                      child: Checkbox(
                        visualDensity: VisualDensity.compact,
                        value: selected,
                        onChanged: (_) {
                          if (onToggleSelect != null) onToggleSelect!(item);
                        },
                      ),
                    ),
                    CircleAvatar(
                      radius: 18,
                      child: _buildIcon(item),
                    ),
                  ],
                ),
                title: Text(
                  displayTitle,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: displayInv.isNotEmpty
                    ? Text(
                        displayInv,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      )
                    : null,
                onTap: () {
                  if (onEdit != null) onEdit!(item, index);
                },
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (onDelete != null) {
                          await onDelete!(item, index);
                        } else {
                          dynamic keyToDelete;
                          for (final k in b.keys) {
                            final v = b.get(k);
                            if (v is Item && v.id == item.id) {
                              keyToDelete = k;
                              break;
                            }
                          }
                          if (keyToDelete != null) await b.delete(keyToDelete);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Deleted "$displayTitle"')),
                          );
                        }
                      },
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => onEdit?.call(item, index),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}