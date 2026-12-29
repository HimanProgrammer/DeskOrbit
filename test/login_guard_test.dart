import 'package:cm_remote/core/login_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('five wrong passwords lock the device, then it opens again', () {
    var t = DateTime(2026);
    final g = LoginGuard(now: () => t);
    for (var i = 0; i < 4; i++) {
      expect(g.wrong(), isFalse);
    }
    expect(g.isLocked, isFalse);
    expect(g.wrong(), isTrue);
    expect(g.isLocked, isTrue);
    t = t.add(const Duration(minutes: 5, seconds: 1));
    expect(g.isLocked, isFalse);
  });

  test('old mistakes and a correct password reset the count', () {
    var t = DateTime(2026);
    final g = LoginGuard(now: () => t);
    for (var i = 0; i < 4; i++) {
      g.wrong();
    }
    t = t.add(const Duration(minutes: 11));
    expect(g.wrong(), isFalse);
    for (var i = 0; i < 3; i++) {
      g.wrong();
    }
    g.ok();
    expect(g.wrong(), isFalse);
  });
}
