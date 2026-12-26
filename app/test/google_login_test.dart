import 'package:app/ui/login_methods.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String failed(String status) => loginError(PlatformException(
        code: 'sign_in_failed',
        message: 'com.google.android.gms.common.api.ApiException: $status: private-data',
      ));

  test('Google setup failure is distinct from network and cancellation', () {
    expect(failed('10'), contains('Google 10'));
    expect(failed('7'), contains('الإنترنت'));
    expect(failed('12501'), contains('أُلغيت'));
    expect(failed('12502'), contains('جارية'));
  });

  test('unknown statuses do not leak raw platform messages', () {
    expect(failed('12500'), contains('Google 12500'));
    expect(failed('12500'), isNot(contains('private-data')));
    expect(failed('unavailable'), isNot(contains('private-data')));
    expect(loginError(FirebaseAuthException(code: 'invalid-google-token')),
        contains('Google'));
  });
}
