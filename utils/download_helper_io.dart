import 'dart:typed_data';

Future<void> downloadBytes(Uint8List bytes, String mime, String filename) async {
  // Stub for non-web platforms. We do not perform a download here.
  // The caller should only invoke this on web (kIsWeb).
  throw UnsupportedError('downloadBytes is only supported on web');
}