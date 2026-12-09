-- الماس: رصيد قابل للسحب يُكتسب من الهدايا المستلمة، يُحوَّل إلى عملات. والشحن عبر Google Play.
ALTER TABLE ledger_transactions DROP CONSTRAINT ledger_transactions_type_check;
ALTER TABLE ledger_transactions ADD CONSTRAINT ledger_transactions_type_check CHECK (type IN (
  'points_purchase','gift_sent','wallet_debit','eligible_revenue',
  'agency_commission','reward_pool','refund','reward_payable','settlement','promo_grant','game_round',
  'diamond_credit','diamond_withdraw'));

INSERT INTO ledger_accounts(code, name, kind, currency) VALUES
  ('platform:diamond_pool',     'Diamond issuance pool',     'platform', 'DIAMOND'),
  ('platform:diamond_exchange', 'Diamond to coin exchange',  'platform', 'COIN'),
  ('platform:play_sales',       'Google Play coin sales',    'platform', 'COIN')
ON CONFLICT (code) DO NOTHING;

CREATE TABLE recharge_packages (
  id          TEXT PRIMARY KEY,
  product_id  TEXT NOT NULL UNIQUE,          -- معرّف المنتج في Google Play Console
  coins       INTEGER NOT NULL CHECK (coins > 0),
  usd_cents   INTEGER NOT NULL CHECK (usd_cents > 0),
  bonus_pct   INTEGER NOT NULL DEFAULT 0,
  active      BOOLEAN NOT NULL DEFAULT true,
  sort_order  INTEGER NOT NULL DEFAULT 0
);
INSERT INTO recharge_packages(id, product_id, coins, usd_cents, sort_order) VALUES
  ('p3',    'coins_3',    26400,    300,   1),
  ('p10',   'coins_10',   88000,    1000,  2),
  ('p50',   'coins_50',   440000,   5000,  3),
  ('p100',  'coins_100',  880000,   10000, 4),
  ('p300',  'coins_300',  2640000,  30000, 5),
  ('p1000', 'coins_1000', 8800000,  100000, 6);

-- كل رمز شراء يُحتسب مرة واحدة فقط
CREATE TABLE play_purchases (
  token       TEXT PRIMARY KEY,
  uid         TEXT NOT NULL,
  product_id  TEXT NOT NULL,
  coins       INTEGER NOT NULL,
  order_id    TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
