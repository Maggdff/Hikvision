import 'game_sdk.dart';

const webArcadeEnabled =
    bool.fromEnvironment('VOICEUP_WEB_ARCADE', defaultValue: false);
// Match the staged gateway's table action allow-list. The separate global Cat
// table and new standalone titles have no native account/COIN launch here.
const webTableKinds = <String>{
  'wheel',
  'chess',
  'orbit',
  'domino',
  'uno',
  'ludo',
  'carrom'
};
const arcadeWebOnly = bool.fromEnvironment('VOICEUP_ARCADE_WEB_ONLY');
const arcadeCoinContext = '00000000-0000-0000-0000-000000000000';
const arcadeCoinTitles = <String, String>{
  'wheel': 'عجلة الحظ',
  'cat': 'القط الجشع',
  'dragon-hunters': 'صائد التنانين',
  'golden-dragon': 'التنين الذهبي',
  'lucky-fruit': 'الفواكه المحظوظة',
  'royal-gem-wheel': 'عجلة الجواهر',
};
const _zone = String.fromEnvironment('VOICEUP_ARCADE_ZONE');
ArcadeZone? get configuredArcadeZone {
  if (!webArcadeEnabled || _zone.isEmpty) return null;
  try {
    return ArcadeZone.parse(_zone);
  } on FormatException {
    return null;
  }
}

final _match = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false);
bool isArcadeMatchId(String? id) =>
    id != null && id.length == 36 && _match.hasMatch(id);
final _grantPattern = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// Pin a first-party DNS zone at build time and isolate each approved game on
/// its own exact HTTPS origin. New catalog slugs do not require a new APK.
final class ArcadeZone {
  final Map<String,String>? _pins;
  const ArcadeZone._(this.host, [this._pins]);
  final String host;
  factory ArcadeZone.parse(String raw) {
    if (raw.startsWith('vercel:')) {
      final pins = <String,String>{};
      final pattern = RegExp(r'^([a-z-]+)=([a-z0-9][a-z0-9-]{0,61}[a-z0-9]\.vercel\.app)$');
      for (final item in raw.substring(7).split(',')) {
        final m = pattern.firstMatch(item);
        if (m == null || m.end != item.length || (!arcadeCoinTitles.containsKey(m[1]) && !webTableKinds.contains(m[1])) ||
            pins.containsKey(m[1]) || pins.containsValue(m[2])) {
          throw const FormatException('Invalid arcade host mapping');
        }
        pins[m[1]!] = m[2]!;
      }
      return ArcadeZone._('', Map.unmodifiable(pins));
    }
    final origin = ArcadeOrigin.parse(raw);
    if (raw != 'https://${origin.host}' ||
        !origin.host.contains('.') ||
        origin.host.length > 190) {
      throw const FormatException('Invalid arcade HTTPS zone');
    }
    return ArcadeZone._(origin.host);
  }
  bool supports(Object? slug) => _pins == null || _pins.containsKey(slug);
  String originFor(String slug) {
    if (_pins == null) return 'https://$slug.$host';
    final pinned = _pins[slug];
    if (pinned == null) throw const FormatException('Unknown arcade game');
    return 'https://$pinned';
  }
}

/// A short-lived native handoff. Strings/URLs are never sourced from game JS.
final class ArcadeLaunch {
  const ArcadeLaunch._(this.game, this.origin, this._grant, this._entryPath);
  final String _entryPath;
  final ArcadeGame game;
  final String origin;
  final String _grant;

  factory ArcadeLaunch.parse(
      Object? response, ArcadeGame game, ArcadeZone zone) {
    if (response is! Map<String, Object?>) {
      throw const FormatException('Invalid launch');
    }
    final token = response['grant'];
    final origin = zone.originFor(game.slug);
    final prefix = '/g/${game.slug}/${game.version}/';
    final path = response['entryPath'];
    final allowed = RegExp(
        r'^([A-Za-z0-9_-][A-Za-z0-9._-]*/)*[A-Za-z0-9_-][A-Za-z0-9._-]*[.]html$');
    if (response['gameId'] != game.slug ||
        response['version'] != game.version ||
        response['origin'] != origin ||
        path is! String ||
        path.length > prefix.length + 255 ||
        !path.startsWith(prefix) ||
        allowed.firstMatch(path.substring(prefix.length))?.end !=
            path.length - prefix.length ||
        token is! String ||
        token.length != 43 ||
        !_grantPattern.hasMatch(token)) {
      throw const FormatException('Invalid launch');
    }
    return ArcadeLaunch._(game, origin, token, path);
  }
  Uri get redeemUri => Uri.parse('$origin/arcade/session');
  String get form => Uri(queryParameters: {
        'grant': _grant,
        'slug': game.slug,
        'version': game.version
      }).query;
  String get entryUrl => '$origin$_entryPath';
  bool isEntry(String raw) => raw == entryUrl;
}
