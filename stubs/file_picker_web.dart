import 'dart:async';
import 'dart:typed_data';
import 'dart:html' as html;

/// Web implementation: opens a real file picker dialog (FileUploadInputElement)
/// and returns the selected file's bytes so your existing import parser can use them.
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
  // Opens the browser file picker. Accepts CSV/TXT by default.
  Future<FilePickerResult?> pickFiles({
    bool allowMultiple = false,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    bool withData = false,
  }) async {
    final input = html.FileUploadInputElement();
    // Build accept string from allowedExtensions if provided
    if (allowedExtensions != null && allowedExtensions.isNotEmpty) {
      input.accept = allowedExtensions.map((e) => '.${e.trim()}').join(',');
    } else {
      input.accept = '.csv,.txt';
    }
    input.multiple = allowMultiple;

    // Append to DOM so click works reliably
    html.document.body!.append(input);

    final completer = Completer<FilePickerResult?>();

    input.onChange.listen((event) async {
      final files = input.files;
      if (files == null || files.isEmpty) {
        completer.complete(null);
        input.remove();
        return;
      }

      final results = <PlatformFile>[];
      for (final f in files) {
        try {
          // Read file as ArrayBuffer and convert to bytes
          final reader = html.FileReader();
          reader.readAsArrayBuffer(f);
          await reader.onLoad.first;
          final buffer = reader.result;
          if (buffer is ByteBuffer) {
            final bytes = Uint8List.view(buffer);
            results.add(PlatformFile(
              name: f.name,
              path: null,
              bytes: withData ? bytes : null,
              size: bytes.length,
            ));
          } else if (buffer is List<int>) {
            // fallback
            final bytes = Uint8List.fromList(buffer);
            results.add(PlatformFile(
              name: f.name,
              path: null,
              bytes: withData ? bytes : null,
              size: bytes.length,
            ));
          } else {
            // unknown result type
            results.add(PlatformFile(name: f.name, path: null, bytes: null, size: 0));
          }
        } catch (_) {
          results.add(PlatformFile(name: f.name, path: null, bytes: null, size: 0));
        }
        if (!allowMultiple) break;
      }

      completer.complete(FilePickerResult(results));
      input.remove();
    });

    // Trigger file picker
    input.click();

    // If user cancels, onChange still fires but files empty; we handle that above.
    return completer.future;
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
      platform.pickFiles(
        allowMultiple: allowMultiple,
        type: type,
        allowedExtensions: allowedExtensions,
        withData: withData,
      );
}