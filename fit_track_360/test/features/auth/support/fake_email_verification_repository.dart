import 'dart:async';

import 'package:fit_track_360/features/auth/domain/email_verification.dart';

/// Fake de [EmailVerificationRepository] para el ViewModel y la pantalla.
class FakeEmailVerificationRepository implements EmailVerificationRepository {
  FakeEmailVerificationRepository({this.email = 'ana@test.com'});

  String? email;
  bool verified = false;
  Object? refreshError;
  Object? completeError;
  Object? sendError;
  Completer<void>? gate;

  int refreshCalls = 0;
  int completeCalls = 0;
  int sendCalls = 0;
  int useAnotherCalls = 0;

  Future<void> _wait() async {
    final pending = gate;
    if (pending != null) await pending.future;
  }

  @override
  String? get pendingEmail => email;

  @override
  Future<bool> refreshVerification() async {
    refreshCalls++;
    await _wait();
    final error = refreshError;
    if (error != null) throw error;
    return verified;
  }

  @override
  Future<void> completeSignIn() async {
    completeCalls++;
    final error = completeError;
    if (error != null) throw error;
  }

  @override
  Future<void> sendVerificationEmail() async {
    sendCalls++;
    await _wait();
    final error = sendError;
    if (error != null) throw error;
  }

  @override
  Future<void> useAnotherAccount() async {
    useAnotherCalls++;
  }
}
