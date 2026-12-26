import 'package:flutter_test/flutter_test.dart';

import 'arcade_sdk_cases.dart';

void main() {
  for (final entry in arcadeSdkCases.entries) {
    test(entry.key, entry.value);
  }
}
