
-- ============================================================
-- Luis-leaf: Validate team setup before starting a game
-- ============================================================

create or replace function public.start_game(
  p_game_id uuid
)
returns table (
  game_id uuid,
  phase text,
  joining_closed_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_host_id uuid;
  v_host_role text;
  v_game public.games%rowtype;
  v_guest_count integer;
  v_team_count integer;
  v_team_one_id uuid;
  v_team_two_id uuid;
  v_unassigned_count integer;
  v_team_one_count integer;
  v_team_two_count integer;
  v_device_count integer;
  v_team_one_roster_count integer;
  v_team_two_roster_count integer;
begin
  -- ----------------------------------------------------------
  -- Authentication
  -- ----------------------------------------------------------

  v_host_id := auth.uid();

  if v_host_id is null then
    raise exception using
      message = 'UNAUTHORIZED',
      errcode = 'P0001';
  end if;

  select p.role
  into v_host_role
  from public.profiles as p
  where p.id = v_host_id;

  if not found or v_host_role <> 'host' then
    raise exception using
      message = 'UNAUTHORIZED',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Lock and verify the game
  -- ----------------------------------------------------------

  -- Uses the same game-row lock as join_game.
  -- A guest admission and a game start cannot race.
  select g.*
  into v_game
  from public.games as g
  where g.id = p_game_id
    and g.host_id = v_host_id
  for update;

  if not found then
    raise exception using
      message = 'UNAUTHORIZED',
      errcode = 'P0001';
  end if;

  if v_game.status <> 'active'
     or v_game.phase <> 'lobby'
     or v_game.joining_closed_at is not null then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Require at least one active guest
  -- ----------------------------------------------------------

  select count(*)::integer
  into v_guest_count
  from public.participants as p
  where p.game_id = p_game_id
    and p.removed_at is null;

  if v_guest_count < 1 then
    raise exception using
      message = 'INSUFFICIENT_PLAYERS',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Require exactly two seeded teams
  -- ----------------------------------------------------------

 select
  count(*)::integer,
  (
    select t.id
    from public.teams t
    where t.game_id = p_game_id
      and t.name = 'Team 1'
  ),
  (
    select t.id
    from public.teams t
    where t.game_id = p_game_id
      and t.name = 'Team 2'
  )
into
  v_team_count,
  v_team_one_id,
  v_team_two_id
from public.teams t
where t.game_id = p_game_id;

  if v_team_count <> 2
     or v_team_one_id is null
     or v_team_two_id is null then
    raise exception using
      message = 'TEAMS_NOT_CONFIGURED',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Six vs Six validation
  -- ----------------------------------------------------------

  if v_game.mode = 'six_v_six' then

    -- Every active participant must have a team assignment.
    -- Disconnected participants are included.
    select count(*)::integer
    into v_unassigned_count
    from public.participants as p
    where p.game_id = p_game_id
      and p.removed_at is null
      and p.team_id is null;

    if v_unassigned_count > 0 then
      raise exception using
        message = 'TEAMS_NOT_ASSIGNED',
        errcode = 'P0001';
    end if;

    -- Both teams must have players, with no more than six
    -- active participants assigned to either team.
    select
      count(*) filter (
        where p.team_id = v_team_one_id
      )::integer,
      count(*) filter (
        where p.team_id = v_team_two_id
      )::integer
    into
      v_team_one_count,
      v_team_two_count
    from public.participants as p
    where p.game_id = p_game_id
      and p.removed_at is null;

    if v_team_one_count = 0 or v_team_two_count = 0 then
      raise exception using
        message = 'BOTH_TEAMS_REQUIRE_PLAYERS',
        errcode = 'P0001';
    end if;

    if v_team_one_count > 6 or v_team_two_count > 6 then
      raise exception using
        message = 'TEAM_SIZE_EXCEEDED',
        errcode = 'P0001';
    end if;

  -- ----------------------------------------------------------
  -- Hot Seat validation
  -- ----------------------------------------------------------

  elsif v_game.mode = 'hot_seat' then

    -- Both team devices must have a reserved slot.
    -- Disconnected devices still retain their reservation.
    select count(*)::integer
    into v_device_count
    from public.hot_seat_team_devices as d
    inner join public.teams as t
      on t.id = d.team_id
     and t.game_id = d.game_id
    inner join public.participants as p
      on p.id = d.participant_id
     and p.game_id = d.game_id
    where d.game_id = p_game_id
      and p.removed_at is null;

    if v_device_count <> 2 then
      raise exception using
        message = 'HOT_SEAT_DEVICES_REQUIRED',
        errcode = 'P0001';
    end if;

    -- Each team needs at least one roster member.
    select
      count(*) filter (
        where m.team_id = v_team_one_id
      )::integer,
      count(*) filter (
        where m.team_id = v_team_two_id
      )::integer
    into
      v_team_one_roster_count,
      v_team_two_roster_count
    from public.hot_seat_team_members as m
    where m.game_id = p_game_id;

    if v_team_one_roster_count = 0
       or v_team_two_roster_count = 0 then
      raise exception using
        message = 'HOT_SEAT_ROSTERS_REQUIRED',
        errcode = 'P0001';
    end if;

  else
    raise exception using
      message = 'INVALID_GAME_MODE',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Start the game
  -- ----------------------------------------------------------

  -- The existing trigger sets joining_closed_at automatically.
  update public.games as g
  set phase = 'word_submission'
  where g.id = p_game_id;

  return query
  select
    g.id,
    g.phase,
    g.joining_closed_at
  from public.games as g
  where g.id = p_game_id;
end;
$$;


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

revoke all on function public.start_game(uuid)
  from public, anon, authenticated;

grant execute on function public.start_game(uuid)
  to authenticated;
