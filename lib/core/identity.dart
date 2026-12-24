import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// This device's permanent 9-digit ID and its one-time password. The
/// password changes after every session and whenever the user taps refresh,
/// like AnyDesk/UltraViewer.
class Identity {
  Identity._(this.id, this.name, this._prefs);
  final String id;
  final String name;
  final SharedPreferences _prefs;
  String password = _newPassword();

  static final _rng = Random.secure();
  static String _newPassword() =>
      List.generate(6, (_) => _rng.nextInt(10)).join();

  static Future<Identity> load() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('cmr.id');
    if (id == null) {
      id = (100000000 + _rng.nextInt(900000000)).toString();
      await prefs.setString('cmr.id', id);
    }
    final name = Platform.isAndroid ? 'Android phone' : Platform.localHostname;
    return Identity._(id, name, prefs);
  }

  void newPassword() => password = _newPassword();

  static String pretty(String id) =>
      id.length == 9 ? '${id.substring(0, 3)} ${id.substring(3, 6)} ${id.substring(6)}' : id;

  // ── session log ──
  List<String> get log => _prefs.getStringList('cmr.log') ?? const [];
  Future<void> addLog(String line) async {
    final l = [line, ...log].take(100).toList();
    await _prefs.setStringList('cmr.log', l);
  }

  // ── recent connections ──
  List<String> get recent => _prefs.getStringList('cmr.recent') ?? const [];
  Future<void> addRecent(String id) async {
    final l = [id, ...recent.where((e) => e != id)].take(8).toList();
    await _prefs.setStringList('cmr.recent', l);
  }
}
