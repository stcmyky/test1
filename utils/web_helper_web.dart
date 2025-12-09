import 'dart:typed_data';
import 'dart:convert';
import 'dart:html' as html;

/// Web implementation — opens an HTML page in a new tab.
void openHtmlPage(String htmlPage) {
  final blob = html.Blob([htmlPage], 'text/html');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.window.open(url, '_blank');
}

/// Web implementation — open PDF bytes in a new tab (blob).
void openPdfBytes(Uint8List pdfBytes) {
  final blob = html.Blob([pdfBytes], 'application/pdf');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.window.open(url, '_blank');
}

/// Web implementation — fallback: open as data: URI
void openPdfDataUrl(Uint8List pdfBytes) {
  try {
    final base64 = base64Encode(pdfBytes);
    final dataUrl = 'data:application/pdf;base64,$base64';
    html.window.open(dataUrl, '_blank');
  } catch (e) {
    // ignore
  }
}
