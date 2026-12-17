import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Right handed local axes. The viewer is on +Z, Y points up.
class V3 {
  final double x, y, z;
  const V3(this.x, this.y, this.z);
  V3 operator +(V3 p) => V3(x + p.x, y + p.y, z + p.z);
  V3 operator -(V3 p) => V3(x - p.x, y - p.y, z - p.z);
  V3 operator *(double s) => V3(x * s, y * s, z * s);
  double dot(V3 p) => x * p.x + y * p.y + z * p.z;
  V3 cross(V3 p) => V3(y * p.z - z * p.y, z * p.x - x * p.z, x * p.y - y * p.x);
  V3 get unit => this * (1 / math.sqrt(math.max(1e-15, dot(this))));
}

const gold = 0xffe9ad48;
const ivory = 0xfff7efd6;
const onyx = 0xff293047;
const zero = V3(0, 0, 0);
const right = V3(1, 0, 0);
const up = V3(0, 1, 0);
const front = V3(0, 0, 1);

class _Node {
  final V3 p, n;
  final int tint;
  const _Node(this.p, this.n, this.tint);
}

class Mesh {
  final _nodes = <_Node>[];
  final _faces = <(int, int, int)>[];
  int get triangles => _faces.length;
  int node(V3 p, V3 n, int tint) {
    _nodes.add(_Node(p, n, tint));
    return _nodes.length - 1;
  }

  void quad(int a, int b, int c, int d) {
    _faces
      ..add((a, b, c))
      ..add((a, c, d));
  }

  void _join(int start, int count, int rings) {
    for (int i = 0; i < rings - 1; i++) {
      for (int j = 0; j < count; j++) {
        final a = start + i * count + j;
        final b = start + i * count + (j + 1) % count;
        quad(a, b, b + count, a + count);
      }
    }
  }

  /// Cross sections are (height, radius, finish). Optional elliptical loft for a knight.
  void lathe(List<(num, num, int)> profile,
      {int count = 32,
      V3 center = zero,
      List<double>? shift,
      double aspect = 1,
      double wave = 0,
      int lobes = 0}) {
    final start = _nodes.length;
    final steps = [for (int j = 0; j < count; j++) j * 2 * math.pi / count];
    for (int i = 0; i < profile.length; i++) {
      final (y, r, c) = profile[i];
      final before = math.max(0, i - 1),
          after = math.min(i + 1, profile.length - 1);
      final slope = profile[after].$2 - profile[before].$2;
      final h = profile[after].$1 - profile[before].$1;
      final dx = shift == null ? 0.0 : shift[after] - shift[before];
      for (final a in steps) {
        final ca = math.cos(a), sa = math.sin(a);
        final offset = wave * math.cos(a * lobes) * (i / (profile.length - 1));
        final p = V3((shift?[i] ?? 0) + ca * r, y + offset, sa * r * aspect);
        final n = V3(ca * h, -slope.toDouble() - dx * ca, sa * h / aspect).unit;
        node(center + p, n, c);
      }
    }
    _join(start, count, profile.length);
  }

  void ball(V3 center, double r, int tint, {int count = 20}) {
    lathe([
      for (var i = 0; i <= 12; i++)
        (-r * math.cos(math.pi * i / 12), r * math.sin(math.pi * i / 12), tint)
    ], center: center, count: count);
  }

  /// A rounded solid, including the back and bevels visible during a roll.
  void box(V3 center, V3 half, double bevel, int color) {
    final inner = half - const V3(1, 1, 1) * bevel;
    for (final (n, u, v) in [
      (front, right, up),
      (up, front, right),
      (right, up, front)
    ]) {
      for (final sign in [-1.0, 1.0]) {
        final w = half.dot(u), h = half.dot(v);
        List<double> stops(double a) =>
            [-a, -a + bevel * .35, -a + bevel, a - bevel, a - bevel * .35, a];
        final x = stops(w), y = stops(h), base = _nodes.length;
        for (int i = 0; i < y.length; i++) {
          for (int j = 0; j < x.length; j++) {
            final p = n * (sign * half.dot(n)) + u * x[j] + v * y[i];
            final q = V3(p.x.clamp(-inner.x, inner.x),
                p.y.clamp(-inner.y, inner.y), p.z.clamp(-inner.z, inner.z));
            final normal = (p - q).unit;
            final id = node(center + q + normal * bevel, normal, color);
            if (id >= base && i > 0 && j > 0) quad(id - 7, id - 6, id, id - 1);
          }
        }
      }
    }
  }

  void disk(V3 center, V3 u, V3 v, double r, int color, {int count = 16}) {
    final n = u.cross(v).unit;
    final origin = node(center, n, color);
    for (int j = 0; j < count; j++) {
      final a = 2 * math.pi * j / count;
      node(center + (u * math.cos(a) + v * math.sin(a)) * r, n, color);
      _faces.add((origin, origin + 1 + j, origin + 1 + (j + 1) % count));
    }
  }
}

class _View {
  final double cy, sy, cx, sx, cz, sz;
  _View(double yaw, double pitch, double roll)
      : cy = math.cos(yaw),
        sy = math.sin(yaw),
        cx = math.cos(pitch),
        sx = math.sin(pitch),
        cz = math.cos(roll),
        sz = math.sin(roll);
  V3 rotate(V3 p) {
    final x = cy * p.x + sy * p.z;
    final z = cy * p.z - sy * p.x;
    final y = cx * p.y - sx * z;
    return V3(cz * x - sz * y, sz * x + cz * y, sx * p.y + cx * z);
  }
}

/// Painter's algorithm for opaque tabletop solids. Draw a single indexed batch
/// per piece. Static projections are shared by every matching piece.
class TableRenderer {
  static final _cache = <(Mesh, double, double, double), ui.Vertices>{};
  static int shade(int color, V3 n, V3 p) {
    final metal = color == gold;
    final dark = color == onyx;
    final key = math.max(0.0, -.49 * n.x + .71 * n.y + .5 * n.z);
    final edge = math.pow(1 - n.z.abs().clamp(0, 1), 3).toDouble();
    final soft = math.max(.0, -.287 * n.x + .408 * n.y + .867 * n.z);
    final spec = math.pow(soft, metal ? 18 : 28).toDouble();
    final strip = math.exp(-math.pow((n.x - .596 + n.y * .31) * 9, 2)) *
        math.max(n.z, 0.0);
    final light =
        (.38 + .78 * key + .12 * n.y + .12 * n.z) * (p.y < -.29 ? 0.89 : 1);
    final gloss = (spec * .68 + strip * .79 + edge * .48) *
        (metal
            ? 1.01
            : dark
                ? 0.63
                : .42);
    int channel(int shift, double shine) =>
        (((color >> shift) & 255) * light + 255 * shine * gloss)
            .round()
            .clamp(0, 255);
    return 0xff000000 |
        (channel(16, 1) << 16) |
        (channel(8, .966) << 8) |
        channel(0, metal ? 0.79 : .97);
  }

  static ui.Vertices project(Mesh mesh, double yaw, double pitch, double roll) {
    final view = _View(yaw, pitch, roll);
    final count = mesh._nodes.length;
    final coords = Float32List(count * 2), colors = Int32List(count);
    final z = Float32List(count), nz = Float32List(count);
    for (int i = 0; i < count; i++) {
      final node = mesh._nodes[i];
      final p = view.rotate(node.p), n = view.rotate(node.n);
      final scale = 1 / (1 - p.z * .13);
      coords[i * 2] = p.x * scale;
      coords[i * 2 + 1] = -p.y * scale;
      z[i] = p.z;
      nz[i] = n.z;
      colors[i] = shade(node.tint, n, p);
    }
    final faces = <(double, int, int, int)>[];
    for (final (a, b, c) in mesh._faces) {
      if (nz[a] < .001 && nz[b] < .001 && nz[c] < .001) continue;
      faces.add((z[a] + z[b] + z[c], a, b, c));
    }
    faces.sort((a, b) => a.$1.compareTo(b.$1));
    final indices = Uint16List(faces.length * 3);
    int write = 0;
    for (final f in faces) {
      indices[write++] = f.$2;
      indices[write++] = f.$3;
      indices[write++] = f.$4;
    }
    return ui.Vertices.raw(ui.VertexMode.triangles, coords,
        colors: colors, indices: indices);
  }

  static void draw(ui.Canvas canvas, Mesh mesh, ui.Offset center, double scale,
      {double yaw = 0, double pitch = 0, double roll = 0, bool cache = true}) {
    final key = (mesh, yaw, pitch, roll);
    final batch = cache
        ? _cache.putIfAbsent(key, () => project(mesh, yaw, pitch, roll))
        : project(mesh, yaw, pitch, roll);
    if (_cache.length > 88) _cache.remove(_cache.keys.first)?.dispose();
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    canvas.drawVertices(
        batch, ui.BlendMode.dst, ui.Paint()..isAntiAlias = false);
    canvas.restore();
    if (!cache) batch.dispose();
  }
}
