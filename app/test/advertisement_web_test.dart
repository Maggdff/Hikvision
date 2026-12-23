import 'package:app/ui/advertisement_web.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('browser destinations accept HTTPS without embedded credentials', () {
    expect(advertisementHttpsUri('https://example.test/ad?id=4')?.host,
        'example.test');
    expect(advertisementHttpsUri('javascript:alert(1)'), isNull);
    expect(advertisementHttpsUri('http://example.test/ad'), isNull);
    expect(
        advertisementHttpsUri('https://name:password@example.test/ad'), isNull);
    expect(advertisementHttpsUri('https:///ad'), isNull);
  });

  test('hosted ads use the configured API base and a positive id', () {
    expect(
        hostedAdvertisementUri(42, apiUrl: 'https://api.example.test/')
            ?.toString(),
        'https://api.example.test/ads/42');
    expect(
        hostedAdvertisementUri(42, apiUrl: 'https://api.example.test/service')
            ?.toString(),
        'https://api.example.test/service/ads/42');
    expect(
        hostedAdvertisementUri(0, apiUrl: 'https://api.example.test'), isNull);
    expect(hostedAdvertisementUri(42, apiUrl: ''), isNull);
  });
}
