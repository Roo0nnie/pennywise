import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

/// Hands a finished file to the user. Only ever called from a tap.
abstract interface class FileExporter {
  /// Returns false when the user cancels.
  Future<bool> save(String name, List<int> bytes, String mimeType);

  Future<void> share(String name, List<int> bytes, String mimeType);
}

/// Android Storage Access Framework and share sheet.
class PluginFileExporter implements FileExporter {
  const PluginFileExporter();

  @override
  Future<bool> save(String name, List<int> bytes, String mimeType) async =>
      await FilePicker.saveFile(
        fileName: name,
        bytes: Uint8List.fromList(bytes),
        mimeType: mimeType,
      ) !=
      null;

  @override
  Future<void> share(String name, List<int> bytes, String mimeType) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(Uint8List.fromList(bytes), mimeType: mimeType)],
        fileNameOverrides: [name],
      ),
    );
  }
}
