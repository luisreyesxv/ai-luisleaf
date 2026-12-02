
-- ============================================================
-- Luis-leaf: Manage Hot Seat team rosters
-- ============================================================

create or replace function public.manage_hot_seat_roster(
  p_game_id uuid,
  p_team_id uuid,
  p_action text,
  p_member_id uuid default null,
  p_display_name text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_name text;
  v_current_order integer;
  v_neighbor_id uuid;
  v_neighbor_order integer;
  v_temp_order integer;
begin
  -- Lock the game. This serializes roster changes with start_game().
  select g.*
  into v_game
  from public.games as g
  where g.id = p_game_id
  for update;

  if not found
     or v_game.status <> 'active'
     or v_game.phase <> 'lobby'
     or v_game.mode <> 'hot_seat' then
    raise exception using
      message = 'ROSTER_EDITING_CLOSED',
      errcode = 'P0001';
  end if;

  -- Verify that the team belongs to this game.
  if not exists (
    select 1
    from public.teams as t
    where t.id = p_team_id
      and t.game_id = p_game_id
      and t.name in ('Team 1', 'Team 2')
  ) then
    raise exception using
      message = 'INVALID_TEAM',
      errcode = 'P0001';
  end if;

  -- Normalize and validate names for add and rename.
  if p_action in ('add', 'rename') then
    if p_display_name is null then
      raise exception using
        message = 'INVALID_MEMBER_NAME',
        errcode = 'P0001';
    end if;

    v_name := btrim(
      regexp_replace(p_display_name, '[[:space:]]+', ' ', 'g')
    );

    if char_length(v_name) < 1 or char_length(v_name) > 16 then
      raise exception using
        message = 'INVALID_MEMBER_NAME',
        errcode = 'P0001';
    end if;
  end if;

  -- ----------------------------------------------------------
  -- Add a roster member
  -- ----------------------------------------------------------

  if p_action = 'add' then
    insert into public.hot_seat_team_members (
      game_id,
      team_id,
      display_name,
      sort_order
    )
    values (
      p_game_id,
      p_team_id,
      v_name,
      (
        select coalesce(max(m.sort_order) + 1, 0)
        from public.hot_seat_team_members as m
        where m.team_id = p_team_id
      )
    );

  -- ----------------------------------------------------------
  -- Rename a roster member
  -- ----------------------------------------------------------

  elsif p_action = 'rename' then
    update public.hot_seat_team_members as m
    set display_name = v_name
    where m.id = p_member_id
      and m.game_id = p_game_id
      and m.team_id = p_team_id;

    if not found then
      raise exception using
        message = 'MEMBER_NOT_FOUND',
        errcode = 'P0001';
    end if;

  -- ----------------------------------------------------------
  -- Remove a roster member
  -- ----------------------------------------------------------

  elsif p_action = 'remove' then
    delete from public.hot_seat_team_members as m
    where m.id = p_member_id
      and m.game_id = p_game_id
      and m.team_id = p_team_id;

    if not found then
      raise exception using
        message = 'MEMBER_NOT_FOUND',
        errcode = 'P0001';
    end if;

    -- Compact the remaining order without violating uniqueness.
    update public.hot_seat_team_members as m
    set sort_order = m.sort_order + 1000000
    where m.team_id = p_team_id;

    with ordered_members as (
      select
        m.id,
        row_number() over (order by m.sort_order) - 1 as new_order
      from public.hot_seat_team_members as m
      where m.team_id = p_team_id
    )
    update public.hot_seat_team_members as m
    set sort_order = o.new_order::integer
    from ordered_members as o
    where m.id = o.id;

  -- ----------------------------------------------------------
  -- Move a roster member up or down
  -- ----------------------------------------------------------

  elsif p_action in ('move_up', 'move_down') then
    select m.sort_order
    into v_current_order
    from public.hot_seat_team_members as m
    where m.id = p_member_id
      and m.game_id = p_game_id
      and m.team_id = p_team_id;

    if not found then
      raise exception using
        message = 'MEMBER_NOT_FOUND',
        errcode = 'P0001';
    end if;

    if p_action = 'move_up' then
      select m.id, m.sort_order
      into v_neighbor_id, v_neighbor_order
      from public.hot_seat_team_members as m
      where m.team_id = p_team_id
        and m.sort_order < v_current_order
      order by m.sort_order desc
      limit 1;
    else
      select m.id, m.sort_order
      into v_neighbor_id, v_neighbor_order
      from public.hot_seat_team_members as m
      where m.team_id = p_team_id
        and m.sort_order > v_current_order
      order by m.sort_order asc
      limit 1;
    end if;

    -- Already at the requested end of the list.
    if v_neighbor_id is null then
      return true;
    end if;

    select coalesce(max(m.sort_order), 0) + 1
    into v_temp_order
    from public.hot_seat_team_members as m
    where m.team_id = p_team_id;

    -- Move the current member out of the way, swap, then finish.
    update public.hot_seat_team_members
    set sort_order = v_temp_order
    where id = p_member_id;

    update public.hot_seat_team_members
    set sort_order = v_current_order
    where id = v_neighbor_id;

    update public.hot_seat_team_members
    set sort_order = v_neighbor_order
    where id = p_member_id;

  else
    raise exception using
      message = 'INVALID_ROSTER_ACTION',
      errcode = 'P0001';
  end if;

  return true;
end;
$$;

revoke all on function public.manage_hot_seat_roster(
  uuid, uuid, text, uuid, text
) from public, anon, authenticated;

grant execute on function public.manage_hot_seat_roster(
  uuid, uuid, text, uuid, text
) to service_role;
