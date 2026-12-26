import 'dart:convert';

const arcadeSdkVersion = 1;
const _maxCatalogEntries = 128;
const _maxBridgeMessageLength = 256;

final _slug = RegExp(r'^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$');
final _version = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');
final _host = RegExp(
  r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*$',
);
final _origin = RegExp(
  r'^https://([a-z0-9.-]+)(?::([1-9][0-9]{0,4}))?/?$',
  caseSensitive: false,
);
final _urlAuthority = RegExp(r'^https://([^/?#]+)', caseSensitive: false);
final _unsafeUrlCharacter = RegExp(r'[\x00-\x20\x7f\\]');
final _textControl = RegExp(r'[\x00-\x1f\x7f]');

bool _matchesEntire(RegExp pattern, String value) {
  return pattern.firstMatch(value)?.end == value.length;
}

/// Metadata only. A catalog cannot authorize a navigation or an active session.
final class ArcadeGame {
  const ArcadeGame._(this.slug, this.title, this.version);

  final String slug;
  final String title;
  final String version;

  factory ArcadeGame._fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Invalid arcade game');
    }
    final slug = value['slug'];
    final title = value['title'];
    final version = value['version'];
    if (slug is! String ||
        slug.length > 48 ||
        !_matchesEntire(_slug, slug) ||
        title is! String ||
        title.trim().runes.length > 120 ||
        title.trim().isEmpty ||
        _textControl.hasMatch(title) ||
        version is! String ||
        version.length > 64 ||
        !_matchesEntire(_version, version)) {
      throw const FormatException('Invalid arcade game');
    }
    return ArcadeGame._(slug, title.trim(), version);
  }
}

final class ArcadeCatalog {
  ArcadeCatalog._(Iterable<ArcadeGame> games)
      : games = List<ArcadeGame>.unmodifiable(games);

  final List<ArcadeGame> games;

  factory ArcadeCatalog.fromJson(Object? value) {
    if (value is! Map<String, Object?> ||
        value['sdkVersion'] != arcadeSdkVersion) {
      throw const FormatException('Unsupported arcade catalog');
    }
    final entries = value['games'];
    if (entries is! List<Object?> || entries.length > _maxCatalogEntries) {
      throw const FormatException('Invalid arcade catalog');
    }
    final slugs = <String>{};
    final games = entries.map(ArcadeGame._fromJson).map((game) {
      if (!slugs.add(game.slug)) {
        throw const FormatException('Duplicate arcade game');
      }
      return game;
    });
    return ArcadeCatalog._(games);
  }
}

/// Restricts navigation to one explicitly configured HTTPS origin.
final class ArcadeOrigin {
  const ArcadeOrigin._(this.host, this.port);

  final String host;
  final int port;

  factory ArcadeOrigin.parse(String trustedOrigin) {
    final match = _origin.firstMatch(trustedOrigin);
    if (match == null || match.end != trustedOrigin.length) {
      throw const FormatException('Expected an HTTPS arcade origin');
    }
    final host = match.group(1)!.toLowerCase();
    final port = int.parse(match.group(2) ?? '443');
    if (!_matchesEntire(_host, host) || port > 65535) {
      throw const FormatException('Invalid HTTPS arcade origin');
    }
    return ArcadeOrigin._(host, port);
  }

  // Inspect the original text: URI parsers can discard empty credentials.
  bool allows(String url) {
    if (_unsafeUrlCharacter.hasMatch(url)) return false;
    final authority = _urlAuthority.firstMatch(url)?.group(1);
    if (authority == null) return false;
    try {
      final requestedOrigin = ArcadeOrigin.parse('https://$authority');
      return requestedOrigin.host == host &&
          requestedOrigin.port == port &&
          Uri.tryParse(url) != null;
    } on FormatException {
      return false;
    }
  }
}

enum ArcadeBridgeEvent { ready, close }

/// [documentUri] and [isMainFrame] must be supplied by the WebView transport,
/// never by the message payload. If the transport cannot establish provenance,
/// do not enable a message bridge. Use the native back action instead.
ArcadeBridgeEvent? parseArcadeBridgeEvent(
  String message, {
  required ArcadeOrigin allowedOrigin,
  required String documentUri,
  required bool isMainFrame,
}) {
  if (!isMainFrame ||
      !allowedOrigin.allows(documentUri) ||
      message.length > _maxBridgeMessageLength) {
    return null;
  }

  try {
    final value = jsonDecode(message);
    if (value is! Map<String, Object?> ||
        value.length != 2 ||
        value['sdkVersion'] != arcadeSdkVersion) {
      return null;
    }
    return switch (value['type']) {
      'ready' => ArcadeBridgeEvent.ready,
      'close' => ArcadeBridgeEvent.close,
      _ => null,
    };
  } on FormatException {
    return null;
  }
}
