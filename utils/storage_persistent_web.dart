// lib/utils/storage_persistent_web.dart
// Web implementation using the browser StorageManager (navigator.storage.persist()).
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

Future<bool> requestPersistentStorage() async {
  try {
    final storage = html.window.navigator.storage;
    if (storage == null) return false;
    final result = storage.persist();
    final awaited = await result;
    return awaited == true;
  } catch (e) {
    return false;
  }
}
