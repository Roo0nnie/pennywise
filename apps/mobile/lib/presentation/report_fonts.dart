import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The bundled Roboto fonts for PDF files (they have the ₱ sign), as
/// regular and bold bytes.
final pdfFontsProvider = FutureProvider<({Uint8List regular, Uint8List bold})>((
  ref,
) async {
  Future<Uint8List> load(String name) async =>
      (await rootBundle.load('assets/fonts/$name')).buffer.asUint8List();
  return (
    regular: await load('Roboto-Regular.ttf'),
    bold: await load('Roboto-Bold.ttf'),
  );
});
