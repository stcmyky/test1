import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:qr_sorter/models/item.dart';

/// Build the JSON payload string for a given Item.
/// Make sure keys match what parseQrIntoInitialData expects:
/// title, description, category, inventoryNumber, price, location, note, dateOfPurchase, status
String itemToQrPayload(Item item) {
  final Map<String, dynamic> m = {
    'title': item.title,
    'description': item.description,
    'category': item.category,
    'inventoryNumber': item.inventoryNumber,
    'price': item.price,
    'location': item.location,
    'note': item.note,
    // date -> ISO string or null
    'dateOfPurchase': item.dateOfPurchase?.toIso8601String(),
    // status index (if your parser reads numeric status)
    'status': item.status.index,
    // include QR data itself if you want (otherwise scanner will get payload)
    'qrData': item.qrData.isNotEmpty ? item.qrData : item.inventoryNumber,
  };
  return jsonEncode(m);
}

/// Generate PNG bytes for a JSON payload (size in logical pixels).
/// Useful if you want to save or print QR images.
Future<Uint8List?> generateQrPngBytes(String payload, {int size = 400}) async {
  final painter = QrPainter(
    data: payload,
    version: QrVersions.auto,
    gapless: true,
    color: const Color(0xFF000000),
    emptyColor: const Color(0xFFFFFFFF),
  );

  final picData = await painter.toImageData(size.toDouble());
  return picData?.buffer.asUint8List();
}