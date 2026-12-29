import 'dart:async';

import 'package:flutter/foundation.dart';

import 'identity.dart';
import 'login_guard.dart';
import 'session.dart';
import 'signaling.dart';

/// An incoming connection the user must Allow or Deny.
class IncomingRequest {
  IncomingRequest(this.from, this.name, this.session, this.mode);
  final String from;
  final String name;
  final String session;
  final SessionMode mode;
}

class AppController extends ChangeNotifier {
  AppController(this.identity) : sig = Signaling(identity.id);

  final Identity identity;
  final Signaling sig;
  RemoteSession? active;
  String? status;

  /// UI hook: shows the Allow / Deny dialog, returns true to allow.
  Future<bool> Function(IncomingRequest r)? askAllow;

  final guard = LoginGuard();
  bool _asking = false;

  final _pending = <String, Completer<Map<String, dynamic>>>{};

  Future<void> start() async {
    await sig.start();
    sig.messages.listen(_onMessage);
  }

  void refreshPassword() {
    identity.newPassword();
    notifyListeners();
  }

  Future<void> _onMessage(SignalMessage m) async {
    switch (m.type) {
      case 'request':
        await _onRequest(m);
      case 'accept':
      case 'deny':
        _pending.remove(m.session)?.complete({'type': m.type, ...m.data});
    }
  }

  // ── host side ──
  Future<void> _onRequest(SignalMessage m) async {
    if (guard.isLocked) {
      await sig.send(m.from, 'deny', m.session,
          {'reason': 'Too many wrong passwords. Try again in a few minutes.'});
      return;
    }
    if (active != null || _asking) {
      await sig.send(m.from, 'deny', m.session, {'reason': 'This device is busy in another session.'});
      return;
    }
    final proof = m.data['proof'] as String? ?? '';
    if (proof != Signaling.proof(identity.password, m.session)) {
      await sig.send(m.from, 'deny', m.session, {'reason': 'Wrong password.'});
      await identity.addLog('${_now()}  Refused ${Identity.pretty(m.from)} (wrong password)');
      if (guard.wrong()) {
        // Whatever was guessed so far is useless against the new password.
        refreshPassword();
        await identity.addLog('${_now()}  Locked for 5 minutes: too many wrong passwords');
      }
      return;
    }
    guard.ok();
    final mode = m.data['mode'] == 'files' ? SessionMode.files : SessionMode.control;
    final req = IncomingRequest(m.from, m.data['name'] as String? ?? 'Unknown device', m.session, mode);
    _asking = true; // one Allow / Deny question at a time
    final bool ok;
    try {
      ok = await (askAllow?.call(req) ?? Future.value(false));
    } finally {
      _asking = false;
    }
    if (!ok) {
      await sig.send(m.from, 'deny', m.session, {'reason': 'The other person said no.'});
      await identity.addLog('${_now()}  Denied ${Identity.pretty(m.from)}');
      return;
    }
    final s = RemoteSession(sig: sig, peerId: m.from, session: m.session, isHost: true, mode: mode);
    active = s;
    notifyListeners();
    try {
      await s.start(); // shares the screen (system asks to confirm on Android)
    } catch (e) {
      await sig.send(m.from, 'deny', m.session, {'reason': 'Screen sharing was not allowed.'});
      await s.stop(sendBye: false); // closes the "being controlled" page too
      await _finish(s);
      return;
    }
    await sig.send(m.from, 'accept', m.session, {'name': identity.name});
    await identity.addLog(
        '${_now()}  ${mode == SessionMode.files ? 'File transfer' : 'Remote control'} by ${Identity.pretty(m.from)} (${req.name})');
    unawaited(s.ended.future.then((_) => _finish(s)));
  }

  // ── viewer side ──
  /// Returns null on success, or a message why it failed.
  Future<String?> connect(String id, String password, SessionMode mode) async {
    id = id.replaceAll(RegExp(r'\D'), '');
    if (id.length != 9) return 'Enter the 9-digit ID.';
    if (id == identity.id) return "That's this device's own ID.";
    if (active != null) return 'Already in a session.';
    final session = Signaling.newSession();
    final waiter = Completer<Map<String, dynamic>>();
    _pending[session] = waiter;
    RemoteSession? opened;
    status = 'Asking ${Identity.pretty(id)} to accept…';
    notifyListeners();
    try {
      await sig.send(id, 'request', session, {
        'proof': Signaling.proof(password.trim(), session),
        'mode': mode == SessionMode.files ? 'files' : 'control',
        'name': identity.name,
      });
      final reply = await waiter.future.timeout(const Duration(seconds: 90));
      if (reply['type'] != 'accept') {
        return reply['reason'] as String? ?? 'Not accepted.';
      }
      final s = RemoteSession(sig: sig, peerId: id, session: session, isHost: false, mode: mode);
      active = opened = s;
      await identity.addRecent(id);
      await identity.addLog('${_now()}  Connected to ${Identity.pretty(id)} (${reply['name'] ?? ''})');
      await s.start();
      unawaited(s.ended.future.then((_) => _finish(s)));
      return null;
    } on TimeoutException {
      return 'No answer. Is DeskOrbit open on the other device?';
    } catch (e) {
      // Clear the half-open session, or every later try says "Already in a session".
      if (opened != null) {
        await opened.stop();
        await _finish(opened);
      }
      return 'Could not connect: $e';
    } finally {
      _pending.remove(session);
      status = null;
      notifyListeners();
    }
  }

  Future<void> _finish(RemoteSession s) async {
    if (active == s) active = null;
    // One-time password: a new one after every session.
    identity.newPassword();
    notifyListeners();
  }

  static String _now() {
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }
}
