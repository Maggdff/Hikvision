import 'package:flutter_test/flutter_test.dart';
import '../lib/ui/android_update.dart';

void main() {
  test('only finished public releases with universal APK are offered', () {
    final release = {
      'draft': false,
      'prerelease': false,
      'tag_name': 'v1.0.119',
      'assets': [
        {'name': 'VoiceUp-universal.apk', 'state': 'uploaded', 'size': 123}
      ]
    };
    expect(releaseNumber(release), 119);
    for (final change in [
      {'draft': true},
      {'prerelease': true},
      {'tag_name': 'v1.0.119/other'},
      {'assets': []}
    ]) {
      expect(
          () => releaseNumber({...release, ...change}), throwsFormatException);
    }
  });
}
