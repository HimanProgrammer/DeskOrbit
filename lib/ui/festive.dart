import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Christmas / New Year season: Dec 15 – Jan 6.
bool isFestiveSeason([DateTime? now]) {
  final d = now ?? DateTime.now();
  return (d.month == 12 && d.day >= 15) || (d.month == 1 && d.day <= 6);
}

/// "Warm wishes, Himanshu" in the season, otherwise a time-of-day greeting.
String festiveGreeting(String? fullName, [DateTime? now]) {
  final d = now ?? DateTime.now();
  final first = (fullName ?? '').trim().split(RegExp(r'\s+')).first;
  final who = first.isEmpty ? '' : ', $first';
  if (d.month == 12 && d.day >= 24 && d.day <= 26) return 'Merry Christmas$who';
  if ((d.month == 12 && d.day == 31) || (d.month == 1 && d.day <= 2)) {
    return 'Happy New Year$who';
  }
  if (isFestiveSeason(d)) return 'Warm wishes$who';
  final h = d.hour;
  final part = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  return '$part$who';
}

const kFestiveRed = Color(0xFFD9573B);
const kFestiveGreen = Color(0xFF2E7D32);

/// Greeting line like Claude's home: a coral spark + serif-ish big text.
class FestiveGreeting extends StatelessWidget {
  const FestiveGreeting({super.key, required this.name});
  final String? name;

  @override
  Widget build(BuildContext context) {
    final festive = isFestiveSeason();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(festive ? Icons.ac_unit_rounded : Icons.auto_awesome_rounded,
              color: kFestiveRed, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              festiveGreeting(name),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontFamily: 'serif',
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gentle falling snow drawn over the app. Ignores touches, stops when the
/// system asks for reduced motion, and is cheap (one painter, ~45 flakes).
class Snowfall extends StatefulWidget {
  const Snowfall({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;

  @override
  State<Snowfall> createState() => _SnowfallState();
}

class _Flake {
  _Flake(Random r) { reset(r, true); }
  late double x, y, r, speed, drift, phase;
  void reset(Random rnd, bool anywhere) {
    x = rnd.nextDouble();
    y = anywhere ? rnd.nextDouble() : -0.05;
    r = 1.2 + rnd.nextDouble() * 2.6;
    speed = 0.02 + rnd.nextDouble() * 0.05; // screen heights per second
    drift = 0.01 + rnd.nextDouble() * 0.02;
    phase = rnd.nextDouble() * pi * 2;
  }
}

class _SnowfallState extends State<Snowfall> with SingleTickerProviderStateMixin {
  final _rnd = Random();
  late final List<_Flake> _flakes = List.generate(45, (_) => _Flake(_rnd));
  Ticker? _ticker;
  Duration _last = Duration.zero;
  final _tick = ValueNotifier<int>(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.enabled && !still) {
      _ticker ??= createTicker(_onTick)..start();
    } else {
      _ticker?.dispose();
      _ticker = null;
    }
  }

  void _onTick(Duration t) {
    final dt = ((t - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = t;
    for (final f in _flakes) {
      f.y += f.speed * dt;
      f.phase += dt;
      f.x += sin(f.phase) * f.drift * dt;
      if (f.y > 1.05) f.reset(_rnd, false);
    }
    _tick.value++;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SnowPainter(_flakes, _tick,
                    dark ? Colors.white.withValues(alpha: 0.75) : const Color(0xFF9CC3E8).withValues(alpha: 0.85)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.flakes, Listenable repaint, this.color) : super(repaint: repaint);
  final List<_Flake> flakes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (final f in flakes) {
      canvas.drawCircle(Offset(f.x * size.width, f.y * size.height), f.r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => false;
}
