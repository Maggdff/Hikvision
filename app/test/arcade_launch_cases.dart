import '../lib/arcade/game_sdk.dart';
import '../lib/arcade/web_launch.dart';

void main() {
  final game = ArcadeCatalog.fromJson({
    'sdkVersion': 1,
    'games': [
      {'slug': 'wheel', 'title': 'العجلة', 'version': '1.2.0'}
    ]
  }).games.single;
  final config = ArcadeZone.parse('https://games.voiceup.test');
  final origin = config.originFor(game.slug);
  final data = {
    'gameId': 'wheel',
    'version': '1.2.0',
    'grant': 'a' * 43,
    'origin': origin,
    'entryPath': '/g/wheel/1.2.0/index.html'
  };
  final launch = ArcadeLaunch.parse(data, game, config);
  void check(bool condition, String reason) {
    if (!condition) throw StateError(reason);
  }

  check(origin == 'https://wheel.games.voiceup.test', 'exact dedicated origin');
  check(launch.redeemUri.toString() == '$origin/arcade/session',
      'fixed exchange URI');
  check(!launch.redeemUri.toString().contains(data['grant']!), 'no URL token');
  check(launch.form.contains('grant=${data['grant']}'),
      'one-use credential in form');
  check(launch.isEntry('$origin/g/wheel/1.2.0/index.html'), 'entry');
  for (final url in [
    'http://wheel.games.voiceup.test/g/wheel/1.2.0/index.html',
    '$origin.evil.test/g/wheel/1.2.0/index.html',
    '$origin/g/other/1.2.0/index.html',
    '$origin/g/wheel/1.2.0/%2e%2e/private',
    '$origin/g/wheel/1.2.0/index.html?token=bad',
    '$origin/arcade/session',
    'data:text/html,test',
    'file:///tmp/game.html'
  ]) {
    check(!launch.isEntry(url), 'bad navigation accepted');
  }
  final scoped = ArcadeLaunch.parse(
      {...data, 'entryPath': '/g/wheel/1.2.0/view/play.html'}, game, config);
  check(scoped.isEntry('$origin/g/wheel/1.2.0/view/play.html'),
      'nested signed release entry');
  for (final unsafePath in [
    '/g/wheel/1.2.0/view/../other.html',
    '/g/wheel/2.0/index.html',
    '/g/other/1.2.0/index.html',
    '/g/wheel/1.2.0/a%2fb.html',
    '/g/wheel/1.2.0/a.js',
    '/g/wheel/1.2.0/index.html?x=1'
  ]) {
    var rejected = false;
    try {
      ArcadeLaunch.parse({...data, 'entryPath': unsafePath}, game, config);
    } on FormatException {
      rejected = true;
    }
    check(rejected, 'out-of-release navigation accepted');
  }
  for (final field in ['origin', 'grant', 'entryPath', 'gameId', 'version']) {
    var rejected = false;
    try {
      ArcadeLaunch.parse(
          {...data, field: 'https://elsewhere.test'}, game, config);
    } on FormatException {
      rejected = true;
    }
    check(rejected, 'bad $field accepted');
  }
  for (final zone in [
    'http://games.test',
    'https://user@games.test',
    'https://games.test:444',
    'https://games.test/path',
    'https://*.test'
  ]) {
    var rejected = false;
    try {
      ArcadeZone.parse(zone);
    } on FormatException {
      rejected = true;
    }
    check(rejected, 'untrusted zone');
  }
  check(isArcadeMatchId('be8c5f54-6678-426a-824b-5f5555096753'), 'uuid');
  check(!isArcadeMatchId('../123'), 'invalid id');
  check(
      webTableKinds.length == 7 &&
          webTableKinds.contains('wheel') &&
          !webTableKinds.contains('cat') &&
          !webTableKinds.contains('golden-dragon'),
      'unsupported engine permitted');
  print('arcade launch contract: all checks passed');
}
