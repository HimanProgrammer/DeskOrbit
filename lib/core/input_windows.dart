import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Windows host: turns viewer events into real mouse/keyboard input with
/// SendInput. Coordinates are 0..1 of the primary screen.
class WindowsInput {
  static void apply(Map<String, dynamic> e) {
    if (!Platform.isWindows) return;
    final t = e['t'] as String?;
    switch (t) {
      case 'move':
        _mouse(e, MOUSEEVENTF_MOVE);
      case 'down':
        _mouse(e, MOUSEEVENTF_MOVE | MOUSEEVENTF_LEFTDOWN);
      case 'up':
        _mouse(e, MOUSEEVENTF_MOVE | MOUSEEVENTF_LEFTUP);
      case 'tap':
        _mouse(e, MOUSEEVENTF_MOVE | MOUSEEVENTF_LEFTDOWN);
        _mouse(e, MOUSEEVENTF_LEFTUP);
      case 'double':
        for (var i = 0; i < 2; i++) {
          _mouse(e, MOUSEEVENTF_MOVE | MOUSEEVENTF_LEFTDOWN);
          _mouse(e, MOUSEEVENTF_LEFTUP);
        }
      case 'right':
        _mouse(e, MOUSEEVENTF_MOVE | MOUSEEVENTF_RIGHTDOWN);
        _mouse(e, MOUSEEVENTF_RIGHTUP);
      case 'scroll':
        _wheel(((e['dy'] as num?) ?? 0).round());
      case 'text':
        _text((e['s'] as String?) ?? '');
      case 'key':
        _key((e['k'] as String?) ?? '');
    }
  }

  static void _mouse(Map<String, dynamic> e, int flags) {
    final x = ((e['x'] as num?) ?? 0).toDouble().clamp(0.0, 1.0);
    final y = ((e['y'] as num?) ?? 0).toDouble().clamp(0.0, 1.0);
    final input = calloc<INPUT>();
    input.ref.type = INPUT_MOUSE;
    input.ref.mi.dx = (x * 65535).round();
    input.ref.mi.dy = (y * 65535).round();
    input.ref.mi.dwFlags = MOUSE_EVENT_FLAGS(flags | MOUSEEVENTF_ABSOLUTE);
    SendInput(1, input, sizeOf<INPUT>());
    calloc.free(input);
  }

  static void _wheel(int dy) {
    final input = calloc<INPUT>();
    input.ref.type = INPUT_MOUSE;
    input.ref.mi.dwFlags = MOUSEEVENTF_WHEEL;
    input.ref.mi.mouseData = -dy * 40; // swipe up = scroll down
    SendInput(1, input, sizeOf<INPUT>());
    calloc.free(input);
  }

  static void _vk(int vk, {bool up = false}) {
    final input = calloc<INPUT>();
    input.ref.type = INPUT_KEYBOARD;
    input.ref.ki.wVk = VIRTUAL_KEY(vk);
    input.ref.ki.dwFlags = KEYBD_EVENT_FLAGS(up ? KEYEVENTF_KEYUP : 0);
    SendInput(1, input, sizeOf<INPUT>());
    calloc.free(input);
  }

  static void _text(String s) {
    for (final unit in s.codeUnits) {
      for (final up in [false, true]) {
        final input = calloc<INPUT>();
        input.ref.type = INPUT_KEYBOARD;
        input.ref.ki.wScan = unit;
        input.ref.ki.dwFlags = KEYBD_EVENT_FLAGS(KEYEVENTF_UNICODE | (up ? KEYEVENTF_KEYUP : 0));
        SendInput(1, input, sizeOf<INPUT>());
        calloc.free(input);
      }
    }
  }

  static const _keys = {
    'enter': VK_RETURN,
    'backspace': VK_BACK,
    'tab': VK_TAB,
    'esc': VK_ESCAPE,
    'left': VK_LEFT,
    'right': VK_RIGHT,
    'up': VK_UP,
    'down': VK_DOWN,
    'win': VK_LWIN,
    'delete': VK_DELETE,
  };

  static void _key(String k) {
    if (k == 'ctrl_alt_del') return; // Windows blocks this from apps.
    if (k == 'alt_tab') {
      _vk(VK_MENU);
      _vk(VK_TAB);
      _vk(VK_TAB, up: true);
      _vk(VK_MENU, up: true);
      return;
    }
    if (k == 'show_desktop') {
      _vk(VK_LWIN);
      _vk(0x44); // D
      _vk(0x44, up: true);
      _vk(VK_LWIN, up: true);
      return;
    }
    final vk = _keys[k];
    if (vk == null) return;
    _vk(vk);
    _vk(vk, up: true);
  }
}
