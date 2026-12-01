-- Strategy B "top daily" (owner decision 2026-12-01): copy Kolscan's most profitable daily traders,
-- fast, on a separate paper account beside the research strategy.
alter table public.sol_wallets add column if not exists strategy text not null default 'research';
-- The hand-picked Kolscan wallets from 2026-11-20/22 were this same idea; attribute their history to it.
update public.sol_wallets set strategy = 'top_daily' where source like 'kolscan%' and strategy = 'research';

update public.sol_settings
   set value = value
     || jsonb_build_object('top_daily', jsonb_build_object('enabled', true, 'count', 10, 'min_win_rate', 0.55, 'min_trades', 3, 'max_trades', 150))
     || jsonb_build_object('entry_top_daily', jsonb_build_object('enabled', true, 'min_mcap_usd', 0, 'min_volume24h_usd', 0,
          'require_website_or_twitter', false, 'min_pair_age_hours', 0, 'min_holders', 0, 'reject_rug_danger', true))
 where key = 'config' and not (value ? 'top_daily');
