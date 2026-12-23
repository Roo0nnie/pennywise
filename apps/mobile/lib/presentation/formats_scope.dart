import 'package:flutter/widgets.dart';

import '../domain/formats.dart';

/// Makes the user's date and number formats available to every screen.
class FormatsScope extends InheritedWidget {
  const FormatsScope({super.key, required this.formats, required super.child});

  final AppFormats formats;

  @override
  bool updateShouldNotify(FormatsScope old) =>
      formats.dateStyle != old.formats.dateStyle ||
      formats.numberStyle != old.formats.numberStyle ||
      formats.firstDayOfWeek != old.formats.firstDayOfWeek ||
      formats.hideAmounts != old.formats.hideAmounts;
}

extension FormatsContext on BuildContext {
  AppFormats get formats =>
      dependOnInheritedWidgetOfExactType<FormatsScope>()?.formats ??
      const AppFormats();
}
