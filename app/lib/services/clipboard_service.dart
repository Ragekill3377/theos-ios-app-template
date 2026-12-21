import 'dart:io';

import 'package:flutter/services.dart';

import 'native/native_core.dart';

/// Clipboard access. Uses the Objective-C++ pasteboard bridge on iOS and
/// Flutter's platform clipboard everywhere else (tests, desktop development).
class ClipboardService {
  ClipboardService(this._core);

  final NativeCore _core;

  Future<void> writeText(String text) async {
    if (Platform.isIOS && _core.available) {
      _core.clipboardSet(text);
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
  }

  Future<String?> readText() async {
    if (Platform.isIOS && _core.available) {
      return _core.clipboardGet();
    }
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  }
}
