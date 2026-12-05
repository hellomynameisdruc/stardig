-- STATS for the founder: what happens on the map, counted a day at a time (no one's identity in it: a
-- kind, a style, a number), and /stats in COMMS reads it together with the pilots, the activity and COMMS.
-- Run once in Supabase → SQL Editor.
create table if not exists public.stats_daily (
  day date not null default current_date,
  kind text not null,
  key text not null default '',
  n int not null default 0,
  primary key (day, kind, key)
);
alter table public.stats_daily enable row level security;   -- no direct reads or writes: only below

-- counted by the map, guests included: a track played (key: its style), a DJ set, a live stream, a beacon,
-- a dig, an odyssey, a SOLARIS station, a visit (key: phone or desktop)
create or replace function public.bump(k text, v text default '') returns void
language sql security definer set search_path = public as $$
  insert into public.stats_daily (day, kind, key, n)
  select current_date, k, left(coalesce(v, ''), 60), 1
  where k in ('visit', 'play', 'set', 'live', 'beacon', 'dig', 'odyssey', 'solaris')
  on conflict (day, kind, key) do update set n = public.stats_daily.n + 1;
$$;
grant execute on function public.bump(text, text) to anon, authenticated;

-- the founder's view (/stats)
create or replace function public.founder_stats() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me public.pilots;
begin
  select * into me from public.pilots where id = auth.uid();
  if me.id is null or not (coalesce(me.admin, false) or me.rank = 'founder') then raise exception 'NOT AUTHORISED'; end if;
  return jsonb_build_object(
    'pilots', (select count(*) from public.pilots),
    'new_1d', (select count(*) from public.pilots where created_at > now() - interval '1 day'),
    'new_7d', (select count(*) from public.pilots where created_at > now() - interval '7 days'),
    'waiting', (select count(*) from public.pilots where not access),
    'active_1d', (select count(*) from (select pilot from public.logbooks where updated_at > now() - interval '1 day'
                   union select pilot from public.messages where pilot is not null and created_at > now() - interval '1 day') a),
    'active_7d', (select count(*) from (select pilot from public.logbooks where updated_at > now() - interval '7 days'
                   union select pilot from public.messages where pilot is not null and created_at > now() - interval '7 days') a),
    'msgs_1d', (select count(*) from public.messages where room = 'all' and pilot is not null and created_at > now() - interval '1 day'),
    'msgs_7d', (select count(*) from public.messages where room = 'all' and pilot is not null and created_at > now() - interval '7 days'),
    'beacons', (select coalesce(sum(jsonb_array_length(beacons)), 0) from public.logbooks),
    'ev_1d', (select coalesce(jsonb_object_agg(kind, n), '{}') from (select kind, sum(n) n from public.stats_daily where day >= current_date group by kind) e),
    'ev_7d', (select coalesce(jsonb_object_agg(kind, n), '{}') from (select kind, sum(n) n from public.stats_daily where day > current_date - 7 group by kind) e),
    'styles_7d', (select coalesce(jsonb_agg(jsonb_build_array(key, n) order by n desc), '[]') from
                   (select key, sum(n) n from public.stats_daily where kind = 'play' and day > current_date - 7 group by key order by 2 desc limit 6) s),
    'newest', (select coalesce(jsonb_agg(jsonb_build_array(nick, created_at) order by created_at desc), '[]') from
                   (select nick, created_at from public.pilots order by created_at desc limit 5) z),
    'talkers_7d', (select coalesce(jsonb_agg(jsonb_build_array(nick, n) order by n desc), '[]') from
                   (select p.nick, count(*) n from public.messages m join public.pilots p on p.id = m.pilot
                     where m.room = 'all' and m.created_at > now() - interval '7 days' group by p.nick order by 2 desc limit 3) t)
  );
end $$;
revoke execute on function public.founder_stats() from public, anon;
grant execute on function public.founder_stats() to authenticated;
