import '../lib/arcade/game_sdk.dart';

const _goldenDragon = {
  'slug': 'golden-dragon',
  'title': 'التنين الذهبي',
  'version': 'V08.1',
};
const _luckyFruit = {
  'slug': 'lucky-fruit',
  'title': 'الفواكه المحظوظة',
  'version': 'V9',
};

void _check(bool condition, String description) {
  if (!condition) throw StateError(description);
}

void _failsFormat(void Function() action, String description) {
  try {
    action();
  } on FormatException {
    return;
  }
  throw StateError(description);
}

final Map<String, void Function()> arcadeSdkCases = {
  'catalog preserves server order and Arabic labels': () {
    final catalog = ArcadeCatalog.fromJson({
      'sdkVersion': 1,
      'games': [_goldenDragon, _luckyFruit],
    });
    _check(catalog.games.first.slug == 'golden-dragon', 'order changed');
    _check(catalog.games.first.title == 'التنين الذهبي', 'title changed');
    _check(catalog.games.first.version == 'V08.1', 'version changed');
    _check(catalog.games.last.slug == 'lucky-fruit', 'missing second game');
    try {
      catalog.games.clear();
    } on UnsupportedError {
      return;
    }
    throw StateError('catalog permits mutation');
  },
  'empty catalog is accepted without enabling any game': () {
    final catalog = ArcadeCatalog.fromJson({'sdkVersion': 1, 'games': []});
    _check(catalog.games.isEmpty, 'empty catalog enabled a game');
  },
  'invalid or ambiguous catalog is refused': () {
    for (final invalid in [
      null,
      {'sdkVersion': '1', 'games': []},
      {'sdkVersion': 2, 'games': []},
      {'sdkVersion': 1, 'games': {}},
      {
        'sdkVersion': 1,
        'games': [_luckyFruit, _luckyFruit]
      },
      {
        'sdkVersion': 1,
        'games': [
          {..._luckyFruit, 'slug': '../../lucky-fruit'},
        ],
      },
      {
        'sdkVersion': 1,
        'games': [
          {..._luckyFruit, 'title': '   '},
        ],
      },
      {
        'sdkVersion': 1,
        'games': [
          {..._luckyFruit, 'version': '/v9'},
        ],
      },
    ]) {
      _failsFormat(
        () => ArcadeCatalog.fromJson(invalid),
        'invalid catalog accepted',
      );
    }
  },
  'origin must be exact configured HTTPS origin': () {
    final origin = ArcadeOrigin.parse('https://games.voiceup.example');
    _check(
      origin.allows('https://games.voiceup.example:443/v8/play'),
      'same origin blocked',
    );
    for (final url in [
      'http://games.voiceup.example/play',
      'https://games.voiceup.example:444/play',
      'https://games.voiceup.example.evil.invalid/play',
      'https://other.voiceup.example/play',
      'https://user@games.voiceup.example/play',
      'https://@games.voiceup.example/play',
      'https://games.voiceup.example./play',
      'file:///play/index.html',
      '//games.voiceup.example/play',
    ]) {
      _check(!origin.allows(url), 'different origin accepted: $url');
    }
    final explicit = ArcadeOrigin.parse('https://games.voiceup.example:8443/');
    _check(
      explicit.allows('https://games.voiceup.example:8443/play'),
      'explicit HTTPS port blocked',
    );
    _check(
      !explicit.allows('https://games.voiceup.example/play'),
      'missing explicit port accepted',
    );
  },
  'refuses origin configured as URL path, fragment, query or credentials': () {
    for (final url in [
      'http://games.voiceup.example',
      'https://games.voiceup.example/entries',
      'https://games.voiceup.example?',
      'https://games.voiceup.example#',
      'https://a@games.voiceup.example',
      'https://games.voiceup.example:0',
      'https://games.voiceup.example:65536',
      'https://games.voiceup.example.',
    ]) {
      _failsFormat(
          () => ArcadeOrigin.parse(url), 'invalid configuration: $url');
    }
  },
  'bridge accepts versioned UI events only from a trusted main frame': () {
    const ready = '{"sdkVersion":1,"type":"ready"}';
    const close = '{"sdkVersion":1,"type":"close"}';
    final policy = ArcadeOrigin.parse('https://games.voiceup.example');
    const trusted = 'https://games.voiceup.example/play';
    const untrusted = 'https://other.voiceup.example/play';
    ArcadeBridgeEvent? parse(String message, String sender, bool isMainFrame) {
      return parseArcadeBridgeEvent(
        message,
        allowedOrigin: policy,
        documentUri: sender,
        isMainFrame: isMainFrame,
      );
    }

    _check(parse(ready, trusted, true) == ArcadeBridgeEvent.ready,
        'ready ignored');
    _check(parse(close, trusted, true) == ArcadeBridgeEvent.close,
        'close ignored');
    _check(parse(ready, trusted, false) == null, 'subframe event accepted');
    _check(parse(ready, untrusted, true) == null, 'foreign event accepted');
    for (final invalid in [
      ' ',
      '{',
      '[]',
      '{"sdkVersion":2,"type":"ready"}',
      '{"sdkVersion":1,"type":"setWinner"}',
      '{"sdkVersion":1,"type":"close","payload":{}}',
      '${List.filled(256, ' ').join()}$ready',
    ]) {
      _check(parse(invalid, trusted, true) == null, 'invalid event accepted');
    }
  },
};

/// Runs the same assertions without the Flutter SDK.
void main() {
  for (final entry in arcadeSdkCases.entries) {
    entry.value();
    print('PASS ${entry.key}');
  }
}
