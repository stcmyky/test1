// Non-web fallback implementation used during development.
// It tries a sample asset (assets/sample_import.csv) when present.
// If you later re-enable the real plugin, remove/replace this file.

import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;

class PlatformFile {
  final String? name;
  final String? path;
  final Uint8List? bytes;
  final int? size;

  PlatformFile({this.name, this.path, this.bytes, this.size});
}

class FilePickerResult {
  final List<PlatformFile> files;
  FilePickerResult(this.files);
}

enum FileType {
  any,
  custom,
  image,
  video,
  media,
  audio,
}

class _FilePickerPlatformImpl {
  // Return sample asset if available; otherwise return null (cancel).
  Future<FilePickerResult?> pickFiles({
    bool allowMultiple = false,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    bool withData = false,
  }) async {
    final acceptsCsv = (allowedExtensions != null &&
            allowedExtensions.any((e) => e.toLowerCase() == 'csv' || e.toLowerCase() == 'txt')) ||
        type == FileType.any ||
        type == FileType.custom;

    if (!acceptsCsv) return null;

    // Try common asset keys (handles some web-like build quirks on desktop).
    final keys = ['assets/sample_import.csv', 'sample_import.csv'];

    String? csvString;
    for (final k in keys) {
      try {
        csvString = await rootBundle.loadString(k);
        if (csvString.isNotEmpty) break;
      } catch (_) {
        // ignore
      }
    }

    if (csvString == null) return null;

    final bytes = Uint8List.fromList(csvString.codeUnits);
    final file = PlatformFile(name: 'sample_import.csv', path: null, bytes: withData ? bytes : null, size: bytes.length);

    if (allowMultiple) return FilePickerResult([file, file]);
    return FilePickerResult([file]);
  }

  Future<FilePickerResult?> pickFilesWithData({bool allowMultiple = false}) =>
      pickFiles(allowMultiple: allowMultiple, withData: true);
}

class FilePicker {
  static final _FilePickerPlatformImpl platform = _FilePickerPlatformImpl();

  static Future<FilePickerResult?> pickFiles({
    bool allowMultiple = false,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    bool withData = false,
  }) =>
      platform.pickFiles(allowMultiple: allowMultiple, type: type, allowedExtensions: allowedExtensions, withData: withData);
}