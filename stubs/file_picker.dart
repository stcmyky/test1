// Conditional re-export for platform-specific implementations.
// On web this will import the web implementation that opens a real file dialog.
// On other platforms it will import a fallback stub implementation.
export 'file_picker_stub_impl.dart'
    if (dart.library.html) 'file_picker_web.dart';