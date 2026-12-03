/**
 * فيزياء الكاروم: وحدة نقية (بلا قاعدة بيانات ولا واجهة) بخطوات زمنية ثابتة وحتمية.
 * وحدات اللوحة: مربع 1000×1000. الأقراص دوائر، الجدران ترتد، والجيوب الأربعة في الزوايا.
 * المحاكاة تُنتج «لقطات» (frames) تعيد الواجهة تشغيلها فقط؛ لا فيزياء على العميل فلا غش ولا اختلاف بين الأجهزة.
 */
export const BOARD = 1000;
export const R_COIN = 22;
export const R_STRIKER = 29;
export const R_POCKET = 46; // يُلتقط القرص إذا دخل مركزه هذه الدائرة
export const POCKET_INSET = 24;
export const BASE_Y = 835; // خط الضارب لصاحب الجهة السفلية
export const BASE_X0 = 150;
export const BASE_X1 = 850;
export const MAX_SPEED = 3600;
export const MIN_SPEED = 500;

const M_COIN = 1;
const M_STRIKER = 2.6;
const E_DISC = 0.9; // مرونة التصادم بين الأقراص
const E_WALL = 0.78; // مرونة الجدار
const DECEL = 1100; // تباطؤ ثابت (احتكاك) وحدة/ث²
const DRAG = 0.55; // مقاومة تتناسب مع السرعة
const STOP = 8; // دون هذه السرعة يتوقف القرص
const DT = 1 / 240;
const REC_EVERY = 8; // لقطة كل 8 خطوات = 30 لقطة/ث
const MAX_STEPS = 240 * 9;

export type Kind = 'q' | 'w' | 'b';
export interface Coin { id: number; k: Kind; x: number; y: number; alive: boolean }

export const POCKETS: [number, number][] = [
  [POCKET_INSET, POCKET_INSET],
  [BOARD - POCKET_INSET, POCKET_INSET],
  [POCKET_INSET, BOARD - POCKET_INSET],
  [BOARD - POCKET_INSET, BOARD - POCKET_INSET],
];

/** ترتيب البداية: الملكة في المنتصف، حلقة داخلية من 6 وخارجية من 12 على شبكة سداسية متلاصقة. */
export function initialCoins(): Coin[] {
  const c = BOARD / 2;
  const d = 2 * R_COIN + 0.6;
  const coins: Coin[] = [{ id: 0, k: 'q', x: c, y: c, alive: true }];
  let w = 1, b = 10;
  const put = (k: 'w' | 'b', x: number, y: number) => coins.push({ id: k === 'w' ? w++ : b++, k, x, y, alive: true });
  for (let i = 0; i < 6; i++) {
    const a = (Math.PI / 3) * i - Math.PI / 2;
    put(i % 2 === 0 ? 'w' : 'b', c + Math.cos(a) * d, c + Math.sin(a) * d);
  }
  for (let i = 0; i < 12; i++) {
    const a = (Math.PI / 6) * i - Math.PI / 2;
    const r = i % 2 === 0 ? 2 * d : Math.sqrt(3) * d;
    put(i % 2 === 0 ? 'b' : 'w', c + Math.cos(a) * r, c + Math.sin(a) * r);
  }
  return coins;
}

export interface ShotEvent { f: number; p: number } // لقطة، شدة الاصطدام (للاهتزاز/الصوت)
export interface SimResult {
  ids: number[]; // معرّفات الأقراص الحية عند البدء (ترتيب الأعمدة بعد الضارب)
  frames: number[][]; // لكل لقطة: [sx, sy, x1, y1, ...] مضروبة في 10؛ -1 = خارج اللوحة
  pocketed: { id: number; pocket: number; f: number }[];
  strikerPocketed: boolean;
  events: ShotEvent[];
  final: Coin[]; // مواضع الأقراص بعد التوقف (الجيوب alive=false)
}

interface Body { id: number; x: number; y: number; vx: number; vy: number; r: number; m: number; alive: boolean }

/** يحاكي ضربة واحدة حتى توقف كل شيء. start = مركز الضارب، (vx,vy) سرعته الابتدائية. */
export function simulate(coins: Coin[], start: { x: number; y: number }, vx: number, vy: number): SimResult {
  const live = coins.filter((c) => c.alive);
  const bodies: Body[] = [{ id: -1, x: start.x, y: start.y, vx, vy, r: R_STRIKER, m: M_STRIKER, alive: true }];
  for (const c of live) bodies.push({ id: c.id, x: c.x, y: c.y, vx: 0, vy: 0, r: R_COIN, m: M_COIN, alive: true });
  const frames: number[][] = [];
  const pocketed: SimResult['pocketed'] = [];
  const events: ShotEvent[] = [];
  let strikerPocketed = false;

  const snap = () => {
    const row: number[] = [];
    for (const b of bodies) {
      if (b.alive) row.push(Math.round(b.x * 10), Math.round(b.y * 10));
      else row.push(-1, -1);
    }
    frames.push(row);
  };
  snap();

  let step = 0;
  for (; step < MAX_STEPS; step++) {
    let moving = false;
    for (const b of bodies) {
      if (!b.alive) continue;
      b.x += b.vx * DT;
      b.y += b.vy * DT;
      const sp = Math.hypot(b.vx, b.vy);
      if (sp > 0) {
        let ns = Math.max(0, sp - DECEL * DT) * Math.exp(-DRAG * DT);
        if (ns < STOP) ns = 0;
        const k = ns / sp;
        b.vx *= k;
        b.vy *= k;
        if (ns > 0) moving = true;
      }
    }
    // جدران
    const frame = Math.floor(step / REC_EVERY) + 1;
    for (const b of bodies) {
      if (!b.alive) continue;
      let hit = 0;
      if (b.x < b.r) { b.x = b.r; if (b.vx < 0) { hit = -b.vx; b.vx = -b.vx * E_WALL; } }
      else if (b.x > BOARD - b.r) { b.x = BOARD - b.r; if (b.vx > 0) { hit = b.vx; b.vx = -b.vx * E_WALL; } }
      if (b.y < b.r) { b.y = b.r; if (b.vy < 0) { hit = Math.max(hit, -b.vy); b.vy = -b.vy * E_WALL; } }
      else if (b.y > BOARD - b.r) { b.y = BOARD - b.r; if (b.vy > 0) { hit = Math.max(hit, b.vy); b.vy = -b.vy * E_WALL; } }
      if (hit > 250) events.push({ f: frame, p: Math.min(1, hit / MAX_SPEED) });
    }
    // تصادم الأقراص (أزواج بترتيب ثابت)
    for (let i = 0; i < bodies.length; i++) {
      const a = bodies[i]!;
      if (!a.alive) continue;
      for (let j = i + 1; j < bodies.length; j++) {
        const b = bodies[j]!;
        if (!b.alive) continue;
        const dx = b.x - a.x, dy = b.y - a.y;
        const min = a.r + b.r;
        const d2 = dx * dx + dy * dy;
        if (d2 >= min * min) continue;
        const d = Math.sqrt(d2) || 0.0001;
        const nx = dx / d, ny = dy / d;
        const inv = 1 / a.m + 1 / b.m;
        const overlap = min - d;
        a.x -= (nx * overlap) / (a.m * inv);
        a.y -= (ny * overlap) / (a.m * inv);
        b.x += (nx * overlap) / (b.m * inv);
        b.y += (ny * overlap) / (b.m * inv);
        const rv = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        if (rv < 0) {
          const jn = (-(1 + E_DISC) * rv) / inv;
          a.vx -= (jn * nx) / a.m;
          a.vy -= (jn * ny) / a.m;
          b.vx += (jn * nx) / b.m;
          b.vy += (jn * ny) / b.m;
          if (-rv > 150) events.push({ f: frame, p: Math.min(1, -rv / MAX_SPEED) });
        }
      }
    }
    // جيوب
    for (const b of bodies) {
      if (!b.alive) continue;
      for (let p = 0; p < 4; p++) {
        const [px, py] = POCKETS[p]!;
        if (Math.hypot(b.x - px, b.y - py) < R_POCKET) {
          b.alive = false;
          b.vx = b.vy = 0;
          if (b.id === -1) strikerPocketed = true;
          else pocketed.push({ id: b.id, pocket: p, f: frame });
          break;
        }
      }
    }
    if ((step + 1) % REC_EVERY === 0) snap();
    if (!moving && bodies.every((b) => !b.alive || (b.vx === 0 && b.vy === 0))) break;
  }
  snap();

  const final: Coin[] = coins.map((c) => {
    const b = bodies.find((x) => x.id === c.id);
    if (!b) return { ...c };
    return { ...c, x: b.x, y: b.y, alive: b.alive };
  });
  return { ids: live.map((c) => c.id), frames, pocketed, strikerPocketed, events: events.slice(0, 40), final };
}

/** أقرب موضع خالٍ حول نقطة (لإعادة قرص إلى اللوحة). */
export function freeSpot(coins: Coin[], cx = BOARD / 2, cy = BOARD / 2): { x: number; y: number } {
  const ok = (x: number, y: number) => coins.every((c) => !c.alive || Math.hypot(c.x - x, c.y - y) >= 2 * R_COIN + 1);
  if (ok(cx, cy)) return { x: cx, y: cy };
  for (let ring = 1; ring < 12; ring++) {
    const r = ring * (2 * R_COIN + 2);
    const n = 6 * ring;
    for (let i = 0; i < n; i++) {
      const a = (2 * Math.PI * i) / n;
      const x = cx + Math.cos(a) * r, y = cy + Math.sin(a) * r;
      if (ok(x, y)) return { x, y };
    }
  }
  return { x: cx, y: cy };
}

/** تدوير ربع دورة (باتجاه عقارب الساعة على الشاشة) حول مركز اللوحة، q مرات. */
export function rotPoint(x: number, y: number, q: number): { x: number; y: number } {
  let px = x, py = y;
  for (let i = 0; i < ((q % 4) + 4) % 4; i++) {
    const nx = BOARD - py, ny = px;
    px = nx; py = ny;
  }
  return { x: px, y: py };
}
export function rotVec(x: number, y: number, q: number): { x: number; y: number } {
  let px = x, py = y;
  for (let i = 0; i < ((q % 4) + 4) % 4; i++) {
    const nx = -py, ny = px;
    px = nx; py = ny;
  }
  return { x: px, y: py };
}
