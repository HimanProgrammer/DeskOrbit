import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/identity.dart';
import '../core/session.dart';

/// Shown on the device being controlled for the whole session: who is
/// connected, a big Stop button, and file sending.
class HostPage extends StatefulWidget {
  const HostPage({super.key, required this.session, required this.peerName});
  final RemoteSession session;
  final String peerName;

  @override
  State<HostPage> createState() => _HostPageState();
}

class _HostPageState extends State<HostPage> {
  RemoteSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.ended.future.then((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final control = s.mode == SessionMode.control;
    return Scaffold(
      appBar: AppBar(title: const Text('DeskOrbit'), automaticallyImplyLeading: false),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: const Color(0xFFA32D2D),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    control
                        ? '${widget.peerName} (${Identity.pretty(s.peerId)}) can see and control this device'
                        : 'File transfer with ${widget.peerName} (${Identity.pretty(s.peerId)})',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ValueListenableBuilder(
                  valueListenable: s.state,
                  builder: (_, v, _) => Text(v, style: Theme.of(context).textTheme.titleMedium),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFA32D2D)),
                  onPressed: () => s.stop(),
                  icon: const Icon(Icons.stop_circle_rounded),
                  label: const Text('Stop session'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final r = await FilePicker.pickFiles();
                                        for (final f in r) {
                      if (f.path != null) await s.sendFile(File(f.path!));
                    }
                  },
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Send files to them'),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder(
                  valueListenable: s.fileProgress,
                  builder: (_, v, _) => v == null ? const SizedBox.shrink() : Text(v),
                ),
                ValueListenableBuilder(
                  valueListenable: s.received,
                  builder: (_, list, _) => Column(
                    children: [
                      for (final p in list)
                        ListTile(leading: const Icon(Icons.download_done_rounded), title: Text(p.split(RegExp(r'[\\/]')).last)),
                    ],
                  ),
                ),
                if (control && Platform.isAndroid) ...[
                  const SizedBox(height: 12),
                  const Text('You can leave this app; the session keeps running. '
                      'Pull down the notification to stop it.'),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
