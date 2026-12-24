import 'package:flutter_test/flutter_test.dart';

import 'package:cm_remote/core/identity.dart';
import 'package:cm_remote/core/signaling.dart';

void main() {
  test('IDs are shown in groups of three', () {
    expect(Identity.pretty('123456789'), '123 456 789');
  });

  test('password proof depends on both password and session', () {
    final p = Signaling.proof('123456', 'abc');
    expect(p, Signaling.proof('123456', 'abc'));
    expect(p, isNot(Signaling.proof('123457', 'abc')));
    expect(p, isNot(Signaling.proof('123456', 'abd')));
  });
}
