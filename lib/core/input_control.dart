import 'dart:io';

import 'package:flutter/services.dart';

import 'input_windows.dart' if (dart.library.html) 'input_stub.dart';

/// Applies an input event from the viewer on THIS device (the host).
/// Events: {t: down|move|up|tap|right|scroll|text|key, x, y (0..1), dy, s, k}
class InputControl {
  static const _android = MethodChannel('cmr/control');

  static Future<void> apply(Map<String, dynamic> e) async {
    try {
      if (Platform.isWindows) {
        WindowsInput.apply(e);
      } else if (Platform.isAndroid) {
        await _android.invokeMethod('input', e);
      }
    } catch (_) {
      // A dropped event is harmless; never crash the session over it.
    }
  }

  /// Android: is the DeskOrbit accessibility service on (needed to be
  /// controlled)? Windows: always true.
  static Future<bool> canBeControlled() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _android.invokeMethod<bool>('enabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openAccessibilitySettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _android.invokeMethod('openSettings');
    } catch (_) {}
  }
}
