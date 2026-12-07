import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { migrate } from '../src/db/migrate.js';
import { EconomyService } from '../src/economy/service.js';
import { CatTableService, CYCLE_MS } from '../src/games/cat-table.js';

const url = process.env.TEST_DATABASE_URL;
const d = url ? describe : describe.skip;

d('Greedy Cat global table (Postgres)', () => {
  let pool: pg.Pool; let eco: EconomyService;
  let now = 0; let r = 100 / 926; // طماطم
  let svc: CatTableService;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 }); eco = new EconomyService(pool);
  });
  afterAll(async () => { await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE cat_bets, cat_rounds');
    now = 5000 * CYCLE_MS + 1000; // بداية مرحلة الرهان
    r = 100 / 926;
    svc = new CatTableService(pool, () => r, () => now);
  });
  const house = async () => Number((await pool.query(
    `SELECT COALESCE(SUM(CASE WHEN direction='credit' THEN amount ELSE -amount END),0) AS b FROM ledger_entries e JOIN ledger_accounts a ON a.id=e.account_id WHERE a.code='platform:games'`)).rows[0].b);

  it('everyone shares one round: stakes escrowed, winners paid once, ledger balanced', async () => {
    await eco.grant('admin', 'uid-a', 1000, 'test grant', 'cat-grant-a-1');
    await eco.grant('admin', 'uid-b', 1000, 'test grant', 'cat-grant-b-1');
    const h0 = await house();
    await svc.bet('uid-a', 1, 100); await svc.bet('uid-a', 1, 100);   // طماطم ×5
    await svc.bet('uid-b', 4, 100);                                   // سمكة
    expect(await eco.getBalance('uid-a')).toBe(800);                  // الرهان يُخصم فوراً
    const v = await svc.state('uid-b');
    expect(v.phase).toBe('betting'); expect(v.bettors).toBe(2); expect(v.myBets[4]).toBe(100);
    await expect(svc.bet('uid-a', 1, 7)).rejects.toThrow();            // رقيقة غير صالحة

    now += 23_000; // أُغلقت الجولة
    const res = await svc.state('uid-a');
    expect(res.phase).toBe('result');
    expect(res.last).toMatchObject({ item: 1, delta: 800 });           // 1000 ربح - 200 رهان
    expect(res.history.at(-1)).toBe(1);
    expect(await eco.getBalance('uid-a')).toBe(1800);
    expect(await eco.getBalance('uid-b')).toBe(900);
    await svc.state('uid-a'); await svc.state('uid-b');                // لا تسوية مزدوجة
    expect(await eco.getBalance('uid-a')).toBe(1800);
    expect(await house() - h0).toBe(-(800 - 100));
    await expect(svc.bet('uid-b', 1, 10)).rejects.toThrow();           // الرهان مغلق في مرحلة النتيجة
    expect((await svc.state('uid-b')).log).toEqual([{ round: 5000, item: 1, delta: -100 }]);
  });

  it('clear refunds; limits; settles even if nobody polled during the result phase', async () => {
    await eco.grant('admin', 'uid-c', 5000, 'test grant', 'cat-grant-c-1');
    await svc.bet('uid-c', 0, 500); await svc.bet('uid-c', 0, 500);
    expect(await eco.getBalance('uid-c')).toBe(4000);
    await svc.clear('uid-c');
    expect(await eco.getBalance('uid-c')).toBe(5000);
    for (let i = 0; i < 4; i++) await svc.bet('uid-c', 1, 500);
    await expect(svc.bet('uid-c', 1, 10)).rejects.toThrow();           // سقف 2000
    now += 3 * CYCLE_MS;                                               // مرّت جولات كاملة بلا أحد
    const v = await svc.state('uid-c');
    expect(await eco.getBalance('uid-c')).toBe(3000 + 2000 * 5);       // طماطم فازت: 2000 × 5
    expect(v.myBets.every((x: number) => x === 0)).toBe(true);
  });

  it('group bets (salad/pizza), hot plate and top-3 winners', async () => {
    await eco.grant('admin', 'uid-g', 5000, 'test grant', 'cat-grant-g-1');
    await eco.grant('admin', 'uid-h', 5000, 'test grant', 'cat-grant-h-1');
    await expect(svc.betGroup('uid-g', 'nope', 10)).rejects.toThrow();
    await expect(svc.betGroup('uid-g', 'veg', 7)).rejects.toThrow();
    await svc.betGroup('uid-g', 'veg', 100);                            // طماطم/فلفل/جزر/ذرة × 100
    expect(await eco.getBalance('uid-g')).toBe(4600);
    const v = await svc.state('uid-g');
    expect([1, 3, 5, 7].map((i) => v.myBets[i])).toEqual([100, 100, 100, 100]);
    expect([0, 2, 4, 6].every((i) => v.myBets[i] === 0)).toBe(true);
    await svc.bet('uid-h', 6, 500);
    expect((await svc.state('uid-g')).hot).toBe(6);                     // الجمبري الأكثر رهاناً
    await expect(svc.betGroup('uid-g', 'meat', 500)).rejects.toThrow(); // 400 + 2000 > سقف 2000
    expect(await eco.getBalance('uid-g')).toBe(4600);
    now += 23_000;                                                      // الفائز: طماطم ×5
    const res = await svc.state('uid-g');
    expect(res.hot).toBeNull();
    expect(res.winners).toEqual([{ uid: 'uid-g', payout: 500 }]);
    expect(await eco.getBalance('uid-g')).toBe(5100);
  });
});
