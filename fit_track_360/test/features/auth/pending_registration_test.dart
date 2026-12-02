import 'package:fit_track_360/features/auth/domain/email_verification.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PendingRegistration (QA-11)', () {
    test('conserva si la cuenta se creó en este registro', () {
      const pending = PendingRegistration(
        uid: 'uid-ana',
        username: 'ana',
        displayName: 'Ana',
        privacyNoticeVersion: '2',
        createdByRegistration: false,
      );

      final restored = PendingRegistration.fromJson(pending.toJson());
      expect(restored?.createdByRegistration, isFalse);
      expect(restored?.username, 'ana');
    });

    test('un registro guardado antes de QA-11 cuenta como creado aquí', () {
      final restored = PendingRegistration.fromJson({
        'uid': 'uid-ana',
        'username': 'ana',
        'displayName': 'Ana',
        'privacyNoticeVersion': '2',
      });
      expect(restored?.createdByRegistration, isTrue);
    });
  });
}
