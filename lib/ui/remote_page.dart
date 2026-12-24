import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/session.dart';

/// Viewer: the other device's screen. Tap = click, long-press = right
/// click, double-tap = double click, drag = drag; "Scroll" mode turns drags
/// into scrolling. Toolbar: keyboard, special keys, files, end.
class RemotePage extends StatefulWidget {
  const RemotePage({super.key, required this.session});
  final RemoteSession session;

  @override
  State<RemotePage> createState() => _RemotePageState();
}

class _RemotePageState extends State<RemotePage> {
  RemoteSession get s => widget.session;
  bool _scroll = false;
  Offset? _last;

  @override
  void initState() {
    super.initState();
    s.remoteRenderer.onResize = () => setState(() {});
    s.ended.future.then((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  /// Maps a touch on the view to 0..1 coordinates of the remote screen,
  /// accounting for the black bars around the video.
  Offset? _map(Offset local, Size box) {
    final vw = s.remoteRenderer.videoWidth.toDouble();
    final vh = s.remoteRenderer.videoHeight.toDouble();
    if (vw <= 0 || vh <= 0) return null;
    final scale = (box.width / vw).clamp(0.0, box.height / vh);
    final w = vw * scale, h = vh * scale;
    final dx = (box.width - w) / 2, dy = (box.height - h) / 2;
    final x = (local.dx - dx) / w, y = (local.dy - dy) / h;
    if (x < 0 || x > 1 || y < 0 || y > 1) return null;
    return Offset(x, y);
  }

  void _send(String t, [Offset? p, Map<String, dynamic> extra = const {}]) =>
      s.sendInput({'t': t, if (p != null) 'x': p.dx, if (p != null) 'y': p.dy, ...extra});

  Future<void> _keyboard() async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Type on the remote device'),
        content: TextField(controller: ctrl, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Send')),
        ],
      ),
    );
    if (text == null || text.isEmpty) return;
    _send('text', null, {'s': text});
  }

  Future<void> _sendFiles() async {
    final r = await FilePicker.pickFiles();
        for (final f in r) {
      if (f.path != null) await s.sendFile(File(f.path!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final control = s.mode == SessionMode.control;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await s.stop();
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: control ? Colors.black : null,
        appBar: AppBar(
          title: ValueListenableBuilder(
            valueListenable: s.state,
            builder: (_, v, _) => Text(v, style: const TextStyle(fontSize: 16)),
          ),
          actions: [
            if (control) ...[
              IconButton(
                tooltip: _scroll ? 'Scroll mode (on)' : 'Scroll mode',
                isSelected: _scroll,
                icon: const Icon(Icons.swipe_vertical_rounded),
                onPressed: () => setState(() => _scroll = !_scroll),
              ),
              IconButton(tooltip: 'Keyboard', icon: const Icon(Icons.keyboard_rounded), onPressed: _keyboard),
              PopupMenuButton<String>(
                tooltip: 'Keys',
                icon: const Icon(Icons.keyboard_command_key_rounded),
                onSelected: (k) => _send('key', null, {'k': k}),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'enter', child: Text('Enter')),
                  PopupMenuItem(value: 'backspace', child: Text('Backspace')),
                  PopupMenuItem(value: 'esc', child: Text('Esc')),
                  PopupMenuItem(value: 'tab', child: Text('Tab')),
                  PopupMenuItem(value: 'alt_tab', child: Text('Alt + Tab (PC)')),
                  PopupMenuItem(value: 'win', child: Text('Windows key (PC)')),
                  PopupMenuItem(value: 'show_desktop', child: Text('Show desktop (PC)')),
                  PopupMenuItem(value: 'back', child: Text('Back (phone)')),
                  PopupMenuItem(value: 'home', child: Text('Home (phone)')),
                  PopupMenuItem(value: 'recents', child: Text('Recent apps (phone)')),
                ],
              ),
            ],
            IconButton(tooltip: 'Send files', icon: const Icon(Icons.upload_file_rounded), onPressed: _sendFiles),
            IconButton(
              tooltip: 'End session',
              icon: const Icon(Icons.call_end_rounded, color: Colors.red),
              onPressed: () => s.stop(),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: control
                  ? LayoutBuilder(
                      builder: (_, box) {
                        final size = Size(box.maxWidth, box.maxHeight);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) => _send('tap', _map(d.localPosition, size)),
                          onDoubleTapDown: (d) => _last = d.localPosition,
                          onDoubleTap: () {
                            if (_last != null) _send('double', _map(_last!, size));
                          },
                          onLongPressStart: (d) => _send('right', _map(d.localPosition, size)),
                          onPanStart: (d) {
                            _last = d.localPosition;
                            if (!_scroll) _send('down', _map(d.localPosition, size));
                          },
                          onPanUpdate: (d) {
                            if (_scroll) {
                              _send('scroll', _map(d.localPosition, size), {'dy': d.delta.dy});
                            } else {
                              _send('move', _map(d.localPosition, size));
                            }
                            _last = d.localPosition;
                          },
                          onPanEnd: (_) {
                            if (!_scroll && _last != null) _send('up', _map(_last!, size));
                          },
                          child: ValueListenableBuilder(
                            valueListenable: s.hasVideo,
                            builder: (_, has, _) => has
                                ? RTCVideoView(s.remoteRenderer,
                                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain)
                                : const Center(child: CircularProgressIndicator()),
                          ),
                        );
                      },
                    )
                  : _FilesPanel(session: s, onSend: _sendFiles),
            ),
            ValueListenableBuilder(
              valueListenable: s.fileProgress,
              builder: (_, v, _) => v == null
                  ? const SizedBox.shrink()
                  : Container(
                      width: double.infinity,
                      color: Theme.of(context).colorScheme.primaryContainer,
                      padding: const EdgeInsets.all(10),
                      child: Text(v),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilesPanel extends StatelessWidget {
  const _FilesPanel({required this.session, required this.onSend});
  final RemoteSession session;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.swap_horiz_rounded, size: 48),
                const SizedBox(height: 8),
                const Text('Send files to the other device. Files they send '
                    'you are saved in Downloads › DeskOrbit.', textAlign: TextAlign.center),
                const SizedBox(height: 14),
                FilledButton.icon(onPressed: onSend, icon: const Icon(Icons.upload_file_rounded), label: const Text('Choose files to send')),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder(
          valueListenable: session.received,
          builder: (_, list, _) => Column(
            children: [
              for (final p in list)
                ListTile(leading: const Icon(Icons.download_done_rounded), title: Text(p.split(RegExp(r'[\\/]')).last), subtitle: Text(p)),
            ],
          ),
        ),
      ],
    );
  }
}
