import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/identity.dart';
import '../core/input_control.dart';
import '../core/session.dart';
import 'festive.dart';
import 'host_page.dart';
import 'remote_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});
  final AppController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _busy = false;
  bool _canControl = true;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_changed);
    c.askAllow = _askAllow;
    _checkControl();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_changed);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _checkControl();
  }

  Future<void> _checkControl() async {
    final ok = await InputControl.canBeControlled();
    if (mounted) setState(() => _canControl = ok);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<bool> _askAllow(IncomingRequest r) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          r.mode == SessionMode.files ? Icons.swap_horiz_rounded : Icons.screen_share_rounded,
          size: 36,
        ),
        title: Text(r.mode == SessionMode.files
            ? 'Allow file transfer?'
            : 'Allow remote control?'),
        content: Text(
          '${r.name} (ID ${Identity.pretty(r.from)}) wants to '
          '${r.mode == SessionMode.files ? 'send and receive files with this device.' : 'see your screen and control this device.'}'
          '\n\nOnly allow people you trust. You can stop any time.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Deny')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Allow')),
        ],
      ),
    );
    if (ok == true && mounted) {
      // Show the "being controlled" screen once the session exists.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final s = c.active;
        if (s != null && s.isHost && mounted) {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => HostPage(session: s, peerName: r.name),
          ));
        }
      });
    }
    return ok ?? false;
  }

  Future<void> _connect(SessionMode mode) async {
    setState(() => _busy = true);
    final err = await c.connect(_id.text, _pw.text, mode);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    final s = c.active!;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RemotePage(session: s)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final id = c.identity;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset('assets/icon.png', width: 36, height: 36),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('DeskOrbit'),
                Text('Your desktop. Without borders.',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.5)),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Session log',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => _showLog(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          FestiveGreeting(name: id.name == 'Android phone' ? null : id.name),
          // ── this device ──
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(22)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('This device', style: TextStyle(color: scheme.onPrimary.withValues(alpha: 0.85))),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        Identity.pretty(id.id),
                        style: TextStyle(color: scheme.onPrimary, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy ID',
                      color: scheme.onPrimary,
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () => Clipboard.setData(ClipboardData(text: id.id)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('Password  ', style: TextStyle(color: scheme.onPrimary.withValues(alpha: 0.85))),
                    Text(id.password,
                        style: TextStyle(color: scheme.onPrimary, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 3)),
                    const Spacer(),
                    IconButton(
                      tooltip: 'New password',
                      color: scheme.onPrimary,
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: c.refreshPassword,
                    ),
                  ],
                ),
                Text('Give this ID and password only to someone you trust. '
                    'The password changes after every session.',
                    style: TextStyle(color: scheme.onPrimary.withValues(alpha: 0.85), fontSize: 12)),
              ],
            ),
          ),
          if (Platform.isAndroid && !_canControl) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.touch_app_rounded),
                title: const Text('Let a PC control this phone'),
                subtitle: const Text('Turn on "DeskOrbit" in Accessibility. Needed only to be controlled; viewing works without it.'),
                trailing: FilledButton(onPressed: InputControl.openAccessibilitySettings, child: const Text('Turn on')),
              ),
            ),
          ],
          const SizedBox(height: 16),
          // ── connect ──
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Connect to another device', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _id,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Their ID', prefixIcon: Icon(Icons.devices_rounded)),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _pw,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Their password', prefixIcon: Icon(Icons.lock_rounded)),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : () => _connect(SessionMode.control),
                          icon: const Icon(Icons.screen_share_rounded),
                          label: const Text('Control'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : () => _connect(SessionMode.files),
                          icon: const Icon(Icons.swap_horiz_rounded),
                          label: const Text('Files'),
                        ),
                      ),
                    ],
                  ),
                  if (c.status != null) ...[
                    const SizedBox(height: 12),
                    Row(children: [
                      const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(c.status!)),
                    ]),
                  ],
                  if (id.recent.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final r in id.recent)
                          ActionChip(
                            avatar: const Icon(Icons.history_rounded, size: 16),
                            label: Text(Identity.pretty(r)),
                            onPressed: () => setState(() => _id.text = r),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('by Creative Mind IT Solutions', textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
        ],
      ),
    );
  }

  void _showLog(BuildContext context) {
    final log = c.identity.log;
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: log.isEmpty
            ? const Padding(padding: EdgeInsets.all(24), child: Text('No sessions yet.'))
            : ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(16),
                children: [
                  Text('Session log', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final l in log) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(l)),
                ],
              ),
      ),
    );
  }
}
