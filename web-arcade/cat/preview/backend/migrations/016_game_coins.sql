-- ألعاب بعملات المحفظة الحقيقية: رهان وربح يمرّان بالدفتر كحركة واحدة لكل جولة ولكل لاعب.
ALTER TABLE ledger_transactions DROP CONSTRAINT ledger_transactions_type_check;
ALTER TABLE ledger_transactions ADD CONSTRAINT ledger_transactions_type_check CHECK (type IN (
  'points_purchase','gift_sent','wallet_debit','eligible_revenue',
  'agency_commission','reward_pool','refund','reward_payable','settlement','promo_grant','game_round'));
INSERT INTO ledger_accounts(code, name, kind, currency) VALUES
  ('platform:games', 'Games house account', 'platform', 'COIN')
ON CONFLICT (code) DO NOTHING;
