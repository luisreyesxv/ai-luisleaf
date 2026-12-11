-- ============================================================
-- Luis-leaf: Host-managed Six vs Six team assignment
-- ============================================================

create or replace function public.manage_six_v_six_teams(
  p_game_id uuid,
  p_action text,
  p_participant_id uuid default null,
  p_team_id uuid default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_host_id uuid;
  v_host_role text;
  v_game public.games%rowtype;
  v_team_one_id uuid;
  v_team_two_id uuid;
  v_team_count integer;
  v_guest_count integer;
  v_target_team_count integer;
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
      message = 'TEAM_EDITING_CLOSED',
      errcode = 'P0001';
  end if;

  if v_game.mode <> 'six_v_six' then
    raise exception using
      message = 'INVALID_GAME_MODE',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Verify the two seeded teams
  -- ----------------------------------------------------------

  select count(*)::integer
  into v_team_count
  from public.teams as t
  where t.game_id = p_game_id;

  select t.id
  into v_team_one_id
  from public.teams as t
  where t.game_id = p_game_id
    and t.name = 'Team 1';

  select t.id
  into v_team_two_id
  from public.teams as t
  where t.game_id = p_game_id
    and t.name = 'Team 2';

  if v_team_count <> 2
     or v_team_one_id is null
     or v_team_two_id is null then
    raise exception using
      message = 'TEAMS_NOT_CONFIGURED',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Randomize: evenly distribute active participants
  -- ----------------------------------------------------------

  if p_action = 'randomize' then

    select count(*)::integer
    into v_guest_count
    from public.participants as p
    where p.game_id = p_game_id
      and p.removed_at is null;

    if v_guest_count > 12 then
      raise exception using
        message = 'TEAM_CAPACITY_EXCEEDED',
        errcode = 'P0001';
    end if;

    with shuffled_participants as (
      select
        p.id,
        row_number() over (order by random()) as position
      from public.participants as p
      where p.game_id = p_game_id
        and p.removed_at is null
    )
    update public.participants as p
    set team_id = case
      when s.position % 2 = 1 then v_team_one_id
      else v_team_two_id
    end
    from shuffled_participants as s
    where p.id = s.id;

    return true;
  end if;

  -- ----------------------------------------------------------
  -- Assign: move one participant to a selected team
  -- ----------------------------------------------------------

  if p_action = 'assign' then

    if p_participant_id is null or p_team_id is null then
      raise exception using
        message = 'INVALID_ASSIGNMENT',
        errcode = 'P0001';
    end if;

    if p_team_id not in (v_team_one_id, v_team_two_id) then
      raise exception using
        message = 'INVALID_TEAM',
        errcode = 'P0001';
    end if;

    perform 1
    from public.participants as p
    where p.id = p_participant_id
      and p.game_id = p_game_id
      and p.removed_at is null;

    if not found then
      raise exception using
        message = 'PARTICIPANT_NOT_FOUND',
        errcode = 'P0001';
    end if;

    select count(*)::integer
    into v_target_team_count
    from public.participants as p
    where p.game_id = p_game_id
      and p.team_id = p_team_id
      and p.removed_at is null
      and p.id <> p_participant_id;

    if v_target_team_count >= 6 then
      raise exception using
        message = 'TEAM_SIZE_EXCEEDED',
        errcode = 'P0001';
    end if;

    update public.participants as p
    set team_id = p_team_id
    where p.id = p_participant_id
      and p.game_id = p_game_id
      and p.removed_at is null;

    return true;
  end if;

  raise exception using
    message = 'INVALID_ACTION',
    errcode = 'P0001';
end;
$$;

revoke all on function public.manage_six_v_six_teams(
  uuid, text, uuid, uuid
) from public, anon, authenticated;

grant execute on function public.manage_six_v_six_teams(
  uuid, text, uuid, uuid
) to authenticated;
