import 'dart:math' as math;
import 'geometry.dart';

const pipOrder = [
  <int>[],
  [4],
  [0, 8],
  [0, 4, 8],
  [0, 2, 6, 8],
  [0, 2, 4, 6, 8],
  [0, 2, 3, 5, 6, 8],
];

/// Solids are generated once. The theme controls only their presentation.
class TableModels {
  static final _models = <String, Mesh>{};
  static Mesh chess(String type, bool white) =>
      _models.putIfAbsent('chess-$type-$white', () {
        final c = white ? ivory : onyx;
        final model = Mesh();
        final pawn = type == 'p';
        final radius = pawn ? 0.244 : .305;
        model.lathe([
          (-.391, .002, c),
          (-.391, radius * .91, c),
          (-.38, radius, c),
          (-.349, radius, c),
          (-.34, radius * .99, gold),
          (-.322, radius * .98, gold),
          (-.306, radius * .958, c),
          (-.289, radius * .887, c),
          (-.28, radius * .83, c),
          (-.269, radius * .82, gold),
          (-.25, radius * .816, c),
          (-.235, radius * .677, c),
          (-.221, .001, c),
        ]);
        if (type == 'n') {
          model.lathe([
            (-.24, .205, c),
            (-.17, .185, c),
            (-.091, .138, c),
            (.11, .102, c),
            (.226, .141, c),
            (.296, .129, c),
            (.34, .095, c),
            (.378, .032, c),
            (.383, 0, c),
          ], shift: [
            0,
            .027,
            .072,
            .089,
            .035,
            .006,
            .02,
            .059,
            .059
          ], aspect: .8);
          model.lathe([
            (.037, .015, c),
            (.068, .081, c),
            (.116, .14, c),
            (.221, .149, c),
            (.28, .111, c),
            (.328, .02, c)
          ], shift: [
            -.21,
            -.21,
            -.152,
            -.116,
            -.082,
            -.037
          ], aspect: .58);
          for (final s in [-1.0, 1.0]) {
            model.lathe([(.312, .058, c), (.368, .041, c), (.443, .001, gold)],
                center: V3(-.054, 0, .054 * s), aspect: .64, count: 12);
            model.ball(V3(-.127, .228, .084 * s), .024, gold, count: 10);
            model.ball(V3(-.247, .107, .062 * s), .013, onyx, count: 8);
          }
          for (int i = 0; i < 8; i++) {
            model.ball(V3(.121 + .086 * math.sin(i * .344), .323 - i * .058, 0),
                .049, gold,
                count: 10);
          }
          return model;
        }
        final neck = type == 'r'
            ? 0.163
            : pawn
                ? 0.082
                : .103;
        final collar = pawn
            ? 0.052
            : type == 'r'
                ? 0.126
                : .143;
        model.lathe([
          (-.24, .18, c),
          (-.187, neck + .039, c),
          (-.129, neck + .014, c),
          (-.033, neck, c),
          (collar - .032, neck + .005, c),
          (collar - .021, neck + .051, gold),
          (collar, neck + .058, gold),
          (collar + .018, neck + .055, c),
          (collar + .032, .001, c)
        ]);
        switch (type) {
          case 'r':
            model.lathe([
              (.125, .176, c),
              (.18, .207, c),
              (.205, .232, gold),
              (.238, .235, c),
              (.261, .231, c),
              (.265, .001, c)
            ]);
            for (int i = 0; i < 8; i++) {
              final a = i * math.pi / 4;
              model.box(V3(.18 * math.cos(a), .297, .18 * math.sin(a)),
                  const V3(.051, .051, .05), .012, c);
            }
          case 'q':
            model.lathe([
              (.161, .094, c),
              (.231, .118, c),
              (.31, .193, gold),
              (.335, .194, gold),
              (.317, .146, c),
              (.263, .006, c)
            ], lobes: 8, wave: .06);
            for (int i = 0; i < 8; i++) {
              final a = i * math.pi / 4;
              model.ball(
                  V3(.189 * math.cos(a), .386, .189 * math.sin(a)), .032, gold,
                  count: 12);
            }
            model.ball(const V3(0, .371, 0), .068, c);
            model.ball(const V3(0, .444, 0), .028, gold);
          case 'k':
            model.lathe([
              (.16, .10, c),
              (.187, .143, c),
              (.223, .174, gold),
              (.241, .175, gold),
              (.285, .153, c),
              (.322, .098, c),
              (.323, .0, c)
            ]);
            model.box(
                const V3(0, .393, 0), const V3(.035, .106, .036), .012, gold);
            model.box(
                const V3(0, .415, 0), const V3(.102, .03, .035), .011, gold);
          case 'b':
            model.lathe([
              (.164, .067, c),
              (.189, .105, c),
              (.239, .126, c),
              (.298, .114, c),
              (.351, .077, c),
              (.409, .02, c),
              (.421, 0, c)
            ]);
            model.ball(const V3(0, .424, 0), .033, gold);
            for (int i = 0; i < 7; i++) {
              model.ball(V3(-.016 + i * .014, .237 + i * .017, .12 - i * .009),
                  .014, white ? onyx : gold,
                  count: 8);
            }
          default:
            model.ball(const V3(0, .184, 0), .145, c, count: 28);
        }
        return model;
      });

  static Mesh token(int tint) => _models.putIfAbsent('token-$tint', () {
        final m = Mesh();
        m.lathe([
          (-.341, .001, tint),
          (-.341, .285, tint),
          (-.305, .329, gold),
          (-.263, .33, gold),
          (-.229, .313, tint),
          (-.168, .25, tint),
          (-.087, .186, tint),
          (.076, .114, tint),
          (.112, .156, gold),
          (.141, .155, gold),
          (.148, 0, tint)
        ]);
        m.ball(const V3(0, .236, 0), .211, tint, count: 24);
        return m;
      });

  static Mesh jewel(int side) => _models.putIfAbsent('jewel-$side', () {
        final body = side == 0 ? 0xff12cac6 : 0xffea3560;
        final trim = side == 0 ? 0xffd7e6ff : gold;
        final mesh = Mesh()
          ..lathe([
            (-.178, 0, body),
            (-.153, .25, body),
            (-.123, .36, body),
            (-.082, .416, trim),
            (-.033, .441, trim),
            (.033, .441, trim),
            (.079, .428, trim),
            (.102, .401, trim),
            (.116, .378, body),
            (.145, .31, body),
            (.159, .26, body),
            (.173, .228, trim),
            (.174, .214, trim),
            (.17, .20, body),
            (.18, .155, body),
            (.213, 0, body)
          ], count: 40);
        if (side == 0) {
          mesh
            ..box(const V3(0, .216, 0), const V3(.11, .012, .022), .009, trim)
            ..box(const V3(0, .217, 0), const V3(.022, .012, .11), .009, trim);
        } else {
          mesh.lathe([
            (.206, .11, trim),
            (.219, .1, trim),
            (.225, .08, trim),
            (.218, .063, trim),
            (.207, .058, trim)
          ], count: 24);
        }
        return mesh;
      });
  static Mesh puck(String id) => _models.putIfAbsent('disk-$id', () {
        final body = switch (id) {
          'q' => 0xffd41c3e,
          'w' => ivory,
          'b' => onyx,
          'coin' => gold,
          _ => 0xff337dd1
        };
        return Mesh()
          ..lathe([
            (-.127, .001, body),
            (-.127, .435, body),
            (-.087, .474, body),
            (-.02, .474, body),
            (.02, .464, gold),
            (.056, .46, body),
            (.084, .43, body),
            (.09, .355, body),
            (.092, .337, gold),
            (.092, .312, gold),
            (.084, .289, body),
            (.071, .184, body),
            (.074, .151, body),
            (.094, .106, gold),
            (.099, .0, gold)
          ], count: 40);
      });

  static Mesh get die => _models.putIfAbsent(
      'die', () => Mesh()..box(zero, const V3(.33, .33, .33), .068, ivory));
  static Mesh get dots => _models.putIfAbsent('dots', () {
        final m = Mesh();
        void face(V3 a, V3 b, int value) {
          final c = a.cross(b) * .332;
          for (final index in pipOrder[value]) {
            final p = c +
                a * ((index % 3 - 1) * .171) +
                b * ((index ~/ 3 - 1) * .171);
            m.disk(p, a, b, value == 1 ? 0.086 : .052,
                value == 1 ? 0xffce203e : 0xff182239);
          }
        }

        face(right, up, 1);
        face(up, front, 2);
        face(front, right, 3);
        face(right, front, 4);
        face(front, up, 5);
        face(up, right, 6);
        return m;
      });

  static Mesh get slab => _models.putIfAbsent(
      'slab', () => Mesh()..box(zero, const V3(.48, .241, .078), .041, ivory));
  static Mesh domino(String tile) => _models.putIfAbsent('domino-$tile', () {
        final m = Mesh()
          ..box(const V3(0, 0, .083), const V3(.009, .191, .009), .004, gold);
        for (int i = 0; i < 2; i++) {
          final value = int.parse(tile[i]);
          for (final index in pipOrder[value]) {
            final x = (i - .5) * .46 + (index % 3 - 1) * .127;
            final y = (1 - index ~/ 3) * .129;
            m.disk(V3(x, y, .08), right, up, .039, 0xff132238);
          }
        }
        return m;
      });
  static Mesh get deck => _models.putIfAbsent('deck', () {
        final m = Mesh();
        for (int i = 0; i < 6; i++) {
          m.box(V3(0, 0, i * .029), const V3(.299, .43, .014), .008,
              i.isOdd ? gold : onyx);
        }
        return m;
      });
}

/// Orient the requested face toward the viewer. The opposite faces sum to seven.
(double, double) dieAngles(int face) => switch (face) {
      2 => (-math.pi / 2, 0.0),
      3 => (0.0, math.pi / 2),
      4 => (0.0, -math.pi / 2),
      5 => (math.pi / 2, 0.0),
      6 => (math.pi, 0.0),
      _ => (0.0, 0.0)
    };
