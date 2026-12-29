import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:path_provider/path_provider.dart';

import 'config.dart';
import 'input_control.dart';
import 'signaling.dart';

/// What the caller wants: control (screen + input) or files only.
enum SessionMode { control, files }

/// One remote session over WebRTC (DTLS/SRTP encrypted end to end).
/// The HOST shares its screen and obeys input; the VIEWER shows it and
/// sends input. Both can send files over the "file" data channel.
class RemoteSession {
  RemoteSession({
    required this.sig,
    required this.peerId,
    required this.session,
    required this.isHost,
    required this.mode,
  });

  final Signaling sig;
  final String peerId;
  final String session;
  final bool isHost;
  final SessionMode mode;

  RTCPeerConnection? _pc;
  RTCDataChannel? _ctl;
  RTCDataChannel? _file;
  MediaStream? _local;
  final remoteRenderer = RTCVideoRenderer();
  StreamSubscription<SignalMessage>? _sub;

  final state = ValueNotifier<String>('Connecting…');
  final connected = ValueNotifier<bool>(false);
  final hasVideo = ValueNotifier<bool>(false);
  final fileProgress = ValueNotifier<String?>(null);
  final received = ValueNotifier<List<String>>([]);
  final ended = Completer<void>();

  static const _screen = MethodChannel('cmr/screen');

  /// Android: the phone's screen must not sleep in the middle of a session.
  static Future<void> _keepScreenOn(bool on) async {
    if (!Platform.isAndroid) return;
    try {
      await _screen.invokeMethod('keepOn', on);
    } catch (_) {}
  }

  Timer? _dropTimer;

  Future<void> start() async {
    await _keepScreenOn(true);
    await remoteRenderer.initialize();
    _pc = await createPeerConnection({
      'iceServers': Config.iceServers,
      'sdpSemantics': 'unified-plan',
    });
    _pc!.onIceCandidate = (c) {
      if (c.candidate == null) return;
      sig.send(peerId, 'ice', session, {
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      }).catchError((Object _) {}); // one lost candidate is not fatal
    };
    _pc!.onConnectionState = (s) {
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _dropTimer?.cancel();
        connected.value = true;
        state.value = 'Connected';
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        state.value = 'Could not connect (network blocked). Try again.';
        stop();
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        // Often a short Wi-Fi / mobile-data switch: give it time to recover.
        state.value = 'Connection lost, reconnecting…';
        _dropTimer?.cancel();
        _dropTimer = Timer(const Duration(seconds: 12), stop);
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        stop();
      }
    };
    _pc!.onTrack = (e) {
      if (e.streams.isNotEmpty) {
        remoteRenderer.srcObject = e.streams.first;
        hasVideo.value = true;
      }
    };
    _pc!.onDataChannel = (ch) => _wire(ch);

    _sub = sig.messages.where((m) => m.session == session).listen(_onSignal);

    if (isHost) {
      if (mode == SessionMode.control) await _shareScreen();
      // Host waits for the viewer's offer.
    } else {
      _wire(await _pc!.createDataChannel('ctl', RTCDataChannelInit()..ordered = true));
      _wire(await _pc!.createDataChannel('file', RTCDataChannelInit()..ordered = true));
      if (mode == SessionMode.control) {
        await _pc!.addTransceiver(
          kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
          init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
        );
      }
      final offer = await _pc!.createOffer();
      await _pc!.setLocalDescription(offer);
      await sig.send(peerId, 'offer', session, {'sdp': offer.sdp, 'type': offer.type});
      state.value = 'Waiting for the other device…';
    }
  }

  Future<void> _shareScreen() async {
    if (Platform.isAndroid) {
      // Order matters on Android 14+: the user's consent first, then the
      // foreground service, then the capture itself.
      if (!await Helper.requestCapturePermission()) {
        throw StateError('Screen sharing was not allowed.');
      }
      try {
        await _screen.invokeMethod('startService');
      } catch (_) {}
      _local = await navigator.mediaDevices.getDisplayMedia({
        'audio': false,
        'video': {'mandatory': {'maxWidth': 1280, 'maxHeight': 1280, 'maxFrameRate': 20}},
      });
    } else {
      final sources = await desktopCapturer.getSources(types: [SourceType.Screen]);
      _local = await navigator.mediaDevices.getDisplayMedia({
        'audio': false,
        'video': {
          'deviceId': {'exact': sources.first.id},
          'mandatory': {'frameRate': 20.0},
        },
      });
    }
    for (final t in _local!.getTracks()) {
      await _pc!.addTrack(t, _local!);
    }
  }

  // Candidates can arrive before the offer/answer; adding them then fails,
  // so they wait here until the remote description is set.
  final _earlyIce = <RTCIceCandidate>[];
  bool _remoteSet = false;

  Future<void> _setRemote(RTCPeerConnection pc, SignalMessage m) async {
    await pc.setRemoteDescription(RTCSessionDescription(m.data['sdp'], m.data['type']));
    _remoteSet = true;
    final queued = [..._earlyIce];
    _earlyIce.clear();
    for (final c in queued) {
      await pc.addCandidate(c);
    }
  }

  Future<void> _onSignal(SignalMessage m) async {
    final pc = _pc;
    if (pc == null || m.from != peerId) return;
    switch (m.type) {
      case 'offer':
        await _setRemote(pc, m);
        final answer = await pc.createAnswer();
        await pc.setLocalDescription(answer);
        await sig.send(peerId, 'answer', session, {'sdp': answer.sdp, 'type': answer.type});
      case 'answer':
        await _setRemote(pc, m);
      case 'ice':
        final c = RTCIceCandidate(
            m.data['candidate'], m.data['sdpMid'], m.data['sdpMLineIndex']);
        if (_remoteSet) {
          await pc.addCandidate(c);
        } else {
          _earlyIce.add(c);
        }
      case 'bye':
        await stop(sendBye: false);
    }
  }

  // ── data channels ─────────────────────────────────────────────────────
  void _wire(RTCDataChannel ch) {
    if (ch.label == 'ctl') {
      _ctl = ch;
      ch.onMessage = (msg) {
        if (isHost && mode == SessionMode.control && !msg.isBinary) {
          InputControl.apply(jsonDecode(msg.text) as Map<String, dynamic>);
        }
      };
    } else if (ch.label == 'file') {
      _file = ch;
      ch.onMessage = _onFileMessage;
    }
  }

  /// Viewer → host: a touch / key / text event (coordinates 0..1).
  void sendInput(Map<String, dynamic> e) {
    final c = _ctl;
    if (c != null && c.state == RTCDataChannelState.RTCDataChannelOpen) {
      c.send(RTCDataChannelMessage(jsonEncode(e)));
    }
  }

  // ── file transfer ─────────────────────────────────────────────────────
  static const _chunk = 16 * 1024;
  IOSink? _rxSink;
  String? _rxName;
  int _rxSize = 0, _rxGot = 0;
  File? _rxFile;

  Future<void> sendFile(File f) async {
    final ch = _file;
    if (ch == null || ch.state != RTCDataChannelState.RTCDataChannelOpen) {
      fileProgress.value = 'Not connected yet.';
      return;
    }
    final name = f.uri.pathSegments.last;
    final size = await f.length();
    ch.send(RTCDataChannelMessage(jsonEncode({'t': 'start', 'name': name, 'size': size})));
    var sent = 0;
    await for (final block in f.openRead()) {
      for (var i = 0; i < block.length; i += _chunk) {
        final part = block.sublist(i, i + _chunk > block.length ? block.length : i + _chunk);
        // Don't flood the channel: wait while its buffer is large.
        while ((ch.bufferedAmount ?? 0) > 4 * 1024 * 1024) {
          await Future.delayed(const Duration(milliseconds: 20));
        }
        ch.send(RTCDataChannelMessage.fromBinary(Uint8List.fromList(part)));
        sent += part.length;
        fileProgress.value = 'Sending $name… ${(sent * 100 / size).floor()}%';
      }
    }
    ch.send(RTCDataChannelMessage(jsonEncode({'t': 'end'})));
    fileProgress.value = 'Sent $name';
  }

  Future<void> _onFileMessage(RTCDataChannelMessage msg) async {
    if (!msg.isBinary) {
      final m = jsonDecode(msg.text) as Map<String, dynamic>;
      if (m['t'] == 'start') {
        final dir = await _downloadDir();
        _rxName = (m['name'] as String).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        _rxSize = m['size'] as int;
        _rxGot = 0;
        var target = File('${dir.path}/$_rxName');
        var n = 2;
        while (await target.exists()) {
          target = File('${dir.path}/($n) $_rxName');
          n++;
        }
        _rxFile = target;
        _rxSink = target.openWrite();
      } else if (m['t'] == 'end') {
        await _rxSink?.flush();
        await _rxSink?.close();
        _rxSink = null;
        fileProgress.value = 'Received $_rxName';
        received.value = [...received.value, _rxFile!.path];
      }
      return;
    }
    _rxSink?.add(msg.binary);
    _rxGot += msg.binary.length;
    if (_rxSize > 0) {
      fileProgress.value = 'Receiving $_rxName… ${(_rxGot * 100 / _rxSize).floor()}%';
    }
  }

  static Future<Directory> _downloadDir() async {
    Directory base;
    if (Platform.isAndroid) {
      base = Directory('/storage/emulated/0/Download');
    } else {
      base = (await getDownloadsDirectory()) ?? await getApplicationDocumentsDirectory();
    }
    final d = Directory('${base.path}/DeskOrbit');
    await d.create(recursive: true);
    return d;
  }

  // ── teardown ──────────────────────────────────────────────────────────
  bool _stopped = false;
  Future<void> stop({bool sendBye = true}) async {
    if (_stopped) return;
    _stopped = true;
    _dropTimer?.cancel();
    connected.value = false;
    state.value = 'Session ended';
    await _keepScreenOn(false);
    if (sendBye) {
      try {
        await sig.send(peerId, 'bye', session);
      } catch (_) {}
    }
    await _sub?.cancel();
    // A half-received file is no use and looks like a finished one: remove it.
    final partial = _rxSink;
    _rxSink = null;
    if (partial != null) {
      try {
        await partial.close();
        await _rxFile?.delete();
      } catch (_) {}
    }
    for (final t in _local?.getTracks() ?? const <MediaStreamTrack>[]) {
      await t.stop();
    }
    await _local?.dispose();
    await _ctl?.close();
    await _file?.close();
    await _pc?.close();
    _pc = null;
    if (Platform.isAndroid && isHost) {
      try {
        await _screen.invokeMethod('stopService');
      } catch (_) {}
    }
    if (!ended.isCompleted) ended.complete();
  }

  Future<void> dispose() async {
    await stop();
    await remoteRenderer.dispose();
  }
}
