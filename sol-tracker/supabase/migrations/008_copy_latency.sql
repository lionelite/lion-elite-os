-- Owner priority 2026-12-01: copy in under 1 second. Every copied buy now records where the time went.
--   block_to_recv_s  trader's block time -> webhook received (Helius delivery; block time is whole
--                    seconds, so +-1 s)
--   recv_to_fill_ms  webhook received -> paper fill price fixed (our own processing, exact)
--   recv_to_sent_ms  webhook received -> live transaction submitted (our own processing, exact)
alter table public.sol_paper_ledger add column if not exists latency jsonb;
alter table public.sol_live_orders add column if not exists latency jsonb;
-- The 2 s confirm-hold (fast-flip skip) was most of the measured ~2.6 s; removed for speed.
update public.sol_settings set value = jsonb_set(jsonb_set(value, '{copy,confirm_hold_seconds}', '0'), '{paper,exec_delay_seconds}', '0') where key = 'config';
