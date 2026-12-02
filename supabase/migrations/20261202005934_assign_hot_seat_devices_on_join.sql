
-- ============================================================
-- Luis-leaf: Automatically reserve Hot Seat team devices
-- during transactional guest admission.
-- ============================================================

create or replace function public.join_game(
  p_join_code text,
  p_display_name text,
  p_session_token_hash text
)
returns table (
  game_id uuid,
  participant_id uuid
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_participant_id uuid;
  v_team_id uuid;
begin
  -- Validate the admission request.
  if p_join_code is null
     or p_join_code !~ '^[A-Za-z0-9]{6}$'
     or p_display_name is null
     or char_length(p_display_name) not between 1 and 16
     or p_display_name <>
       btrim(regexp_replace(p_display_name, '[[:space:]]+', ' ', 'g'))
     or p_session_token_hash is null
     or p_session_token_hash !~ '^[0-9a-f]{64}$'
  then
    raise exception 'Invalid guest admission request.';
  end if;

  -- Serialize admission against other joins and game startup.
  select g.*
  into v_game
  from public.games as g
  where upper(g.join_code) = upper(p_join_code)
    and g.status = 'active'
    and g.phase = 'lobby'
    and g.joining_closed_at is null
  for update of g;

  -- Do not reveal whether a code exists or a game is closed.
  if not found then
    raise exception 'Game is unavailable for joining.';
  end if;

  -- Hot Seat has exactly two active team-device slots.
  -- Reject additional joins until the host releases a slot.
  if v_game.mode = 'hot_seat' then
    if (
      select count(*)
      from public.hot_seat_team_devices as d
      inner join public.participants as p
        on p.game_id = d.game_id
        and p.id = d.participant_id
      where d.game_id = v_game.id
        and p.removed_at is null
    ) >= 2 then
      raise exception 'Game is unavailable for joining.';
    end if;
  end if;

  -- Create the guest participant.
  insert into public.participants (
    game_id,
    display_name,
    session_token_hash
  )
  values (
    v_game.id,
    p_display_name,
    p_session_token_hash
  )
  returning id into v_participant_id;

  -- Reserve the first available seeded team for Hot Seat.
  if v_game.mode = 'hot_seat' then
    select t.id
    into v_team_id
    from public.teams as t
    where t.game_id = v_game.id
      and t.name in ('Team 1', 'Team 2')
      and not exists (
        select 1
        from public.hot_seat_team_devices as d
        where d.game_id = t.game_id
          and d.team_id = t.id
      )
    order by
      case t.name
        when 'Team 1' then 1
        when 'Team 2' then 2
        else 3
      end
    limit 1;

    if v_team_id is null then
      raise exception 'Game is unavailable for joining.';
    end if;

    insert into public.hot_seat_team_devices (
      game_id,
      team_id,
      participant_id
    )
    values (
      v_game.id,
      v_team_id,
      v_participant_id
    );
  end if;

  return query
  select v_game.id, v_participant_id;
end;
$$;

-- Only trusted server-side operations can admit guests.
revoke all on function public.join_game(text, text, text)
  from public, anon, authenticated;

grant execute on function public.join_game(text, text, text)
  to service_role;
