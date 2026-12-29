/// Stops someone guessing the 6-digit password: after [maxWrong] wrong tries
/// within [window], every request is refused for [lockFor].
class LoginGuard {
  LoginGuard({
    this.maxWrong = 5,
    this.window = const Duration(minutes: 10),
    this.lockFor = const Duration(minutes: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final int maxWrong;
  final Duration window;
  final Duration lockFor;
  final DateTime Function() _now;

  // Counted for the whole device, not per caller: a caller can make up any ID.
  final _wrong = <DateTime>[];
  DateTime? _lockedUntil;

  bool get isLocked => _lockedUntil != null && _now().isBefore(_lockedUntil!);

  /// Records a wrong password. Returns true when this one caused the lock.
  bool wrong() {
    final t = _now();
    _wrong
      ..removeWhere((w) => t.difference(w) > window)
      ..add(t);
    if (_wrong.length < maxWrong) return false;
    _wrong.clear();
    _lockedUntil = t.add(lockFor);
    return true;
  }

  void ok() => _wrong.clear();
}
