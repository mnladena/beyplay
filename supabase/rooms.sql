-- BeyPlay, VS Teman: only the two players of a room can read or write its channel.
-- Run once in the Supabase SQL Editor (safe to run again), then turn on
-- "Allow anonymous sign-ins", and last turn off "Allow public access" for Realtime.
begin;

create table if not exists public.beyplay_rooms (
  code text primary key check (code ~ '^[A-HJ-NP-Z2-9]{6}$'),
  host uuid not null unique references auth.users on delete cascade,
  guest uuid references auth.users on delete set null,
  -- Locked while two players are paired: nobody else can take the guest's place.
  locked boolean not null default false,
  opened timestamptz not null default now()
);
create index if not exists beyplay_rooms_opened on public.beyplay_rooms (opened);
create index if not exists beyplay_rooms_guest on public.beyplay_rooms (guest);

-- Players see only their own room and change it only through the functions below.
alter table public.beyplay_rooms enable row level security;
revoke all on public.beyplay_rooms from public, anon, authenticated;
grant select on public.beyplay_rooms to authenticated;
drop policy if exists "own room" on public.beyplay_rooms;
create policy "own room" on public.beyplay_rooms for select to authenticated
  using ((select auth.uid()) in (host, guest));

-- Opens a room, or changes the lock of your own. False when the code is someone else's.
create or replace function public.beyplay_open(p_code text, p_locked boolean default false)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from public.beyplay_rooms
    where opened < now() - interval '1 day' or (host = me and code <> p_code);
  insert into public.beyplay_rooms as r (code, host, locked) values (p_code, me, p_locked)
    on conflict (code) do update set locked = excluded.locked, opened = now() where r.host = me;
  return found;
end $$;

-- Takes the guest's place: 'ok', 'full' or 'none' (no such room).
create or replace function public.beyplay_join(p_code text)
returns text language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  -- The host may join from a second tab of the same browser.
  update public.beyplay_rooms set guest = case when host = me then guest else me end
    where code = p_code and (host = me or guest = me or not locked);
  if found then return 'ok'; end if;
  return case when exists (select 1 from public.beyplay_rooms where code = p_code) then 'full' else 'none' end;
end $$;

revoke execute on function public.beyplay_open(text, boolean), public.beyplay_join(text) from public, anon;
grant execute on function public.beyplay_open(text, boolean), public.beyplay_join(text) to authenticated;

-- Realtime checks these when a phone joins a private channel and when its token is renewed.
drop policy if exists "beyplay read" on realtime.messages;
create policy "beyplay read" on realtime.messages for select to authenticated using (
  (realtime.messages.extension in ('broadcast', 'presence') and (select realtime.topic()) = 'beyplay-LOBBY')
  or (realtime.messages.extension = 'broadcast' and exists (
    select 1 from public.beyplay_rooms r
    where 'beyplay-' || r.code = (select realtime.topic()) and (select auth.uid()) in (r.host, r.guest)))
);
-- In the lobby only a host may write, and only its presence.
drop policy if exists "beyplay write" on realtime.messages;
create policy "beyplay write" on realtime.messages for insert to authenticated with check (
  (realtime.messages.extension = 'presence' and (select realtime.topic()) = 'beyplay-LOBBY' and exists (
    select 1 from public.beyplay_rooms r where r.host = (select auth.uid())))
  or (realtime.messages.extension = 'broadcast' and exists (
    select 1 from public.beyplay_rooms r
    where 'beyplay-' || r.code = (select realtime.topic()) and (select auth.uid()) in (r.host, r.guest)))
);

commit;
