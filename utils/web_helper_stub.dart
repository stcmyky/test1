import 'dart:typed_data';

/// Stub implementations for non-web platforms.
/// These functions should not be called on native platforms (guard calls with kIsWeb).
void openHtmlPage(String htmlPage) {
  throw UnsupportedError('openHtmlPage is only supported on web.');
}

void openPdfBytes(Uint8List pdfBytes) {
  throw UnsupportedError('openPdfBytes is only supported on web.');
}

void openPdfDataUrl(Uint8List pdfBytes) {
  throw UnsupportedError('openPdfDataUrl is only supported on web.');
}
