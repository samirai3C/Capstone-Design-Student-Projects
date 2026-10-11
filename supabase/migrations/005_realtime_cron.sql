-- ============================================================
-- Realtime (live chat & notifications) and daily reminders.
-- ============================================================

-- Supabase Realtime streams inserts on these tables to the app.
-- RLS still applies: users only receive rows they may read.
alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.notifications;

-- Daily return reminders at 09:00 Korea time (00:00 UTC).
-- pg_cron is available on every Supabase project, including Free.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule(
      'borrowsafe-return-reminders',
      '0 0 * * *',
      'select public.send_return_reminders()'
    );
  else
    raise notice 'pg_cron not available: return reminders are not scheduled.';
  end if;
end $$;
