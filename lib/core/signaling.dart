import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Message carried over Supabase Realtime broadcast. Each device listens on
/// its own channel `cmr-<id>`; to reach another device you send on theirs.
class SignalMessage {
  SignalMessage(this.type, this.from, this.session, this.data);
  final String type; // request, accept, deny, offer, answer, ice, bye
  final String from;
  final String session;
  final Map<String, dynamic> data;
}

class Signaling {
  Signaling(this.myId);
  final String myId;
  final _incoming = StreamController<SignalMessage>.broadcast();
  Stream<SignalMessage> get messages => _incoming.stream;
  RealtimeChannel? _mine;
  // Futures, so messages sent together share one channel instead of racing.
  final _out = <String, Future<RealtimeChannel>>{};

  SupabaseClient get _sb => Supabase.instance.client;

  Future<void> start() async {
    _mine = _sb.channel('cmr-$myId',
        opts: const RealtimeChannelConfig(self: false, ack: false));
    _mine!
        .onBroadcast(
          event: 'sig',
          callback: (payload) {
            try {
              _incoming.add(SignalMessage(
                payload['kind'] as String,
                payload['from'] as String,
                payload['session'] as String,
                Map<String, dynamic>.from(payload['data'] as Map? ?? {}),
              ));
            } catch (_) {}
          },
        )
        .subscribe();
  }

  Future<RealtimeChannel> _channelFor(String id) {
    final existing = _out[id];
    if (existing != null) return existing;
    final opening = _open(id);
    _out[id] = opening;
    // A failed channel must not be kept, or that device stays unreachable.
    opening.then<void>((_) {}, onError: (Object _) {
      if (identical(_out[id], opening)) _out.remove(id);
    });
    return opening;
  }

  Future<RealtimeChannel> _open(String id) async {
    final c = _sb.channel('cmr-$id',
        opts: const RealtimeChannelConfig(self: false, ack: true));
    final ready = Completer<void>();
    c.subscribe((status, [_]) {
      if (status == RealtimeSubscribeStatus.subscribed && !ready.isCompleted) {
        ready.complete();
      }
    });
    try {
      await ready.future.timeout(const Duration(seconds: 10));
    } catch (_) {
      await _sb.removeChannel(c);
      rethrow;
    }
    return c;
  }

  Future<void> send(String to, String type, String session,
      [Map<String, dynamic> data = const {}]) async {
    final c = await _channelFor(to);
    await c.sendBroadcastMessage(event: 'sig', payload: {
      // Not 'type': Supabase overwrites payload['type'] with 'broadcast'.
      'kind': type,
      'from': myId,
      'session': session,
      'data': data,
    });
  }

  static String newSession() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// The password never travels in plain text: the caller sends
  /// sha256(password + session), which the host checks against its own.
  static String proof(String password, String session) =>
      sha256.convert(utf8.encode('$password:$session')).toString();

  Future<void> dispose() async {
    await _mine?.unsubscribe();
    for (final c in _out.values) {
      try {
        await (await c).unsubscribe();
      } catch (_) {}
    }
    _out.clear();
  }
}
