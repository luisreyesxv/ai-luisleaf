-- ============================================================
-- Luis-leaf: Ready screen before the first turn
-- ============================================================

-- ------------------------------------------------------------
-- Initialize Round 1 without starting its timer.
-- ------------------------------------------------------------

create or replace function public.initialize_gameplay_after_word_submission()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_team_count integer;
  v_word_count integer;
  v_team_id uuid;
  v_starting_team_id uuid;
  v_starting_player_id uuid;
  v_starting_participant_id uuid;
  v_turn_duration integer;
  v_now timestamptz;
begin
  if new.status <> 'active' then
    raise exception using message = 'GAME_NOT_ACTIVE', errcode = 'P0001';
  end if;

  select count(*)
  into v_team_count
  from public.teams
  where game_id = new.id;

  if v_team_count <> 2 then
    raise exception using message = 'INVALID_TEAM_COUNT', errcode = 'P0001';
  end if;

  select count(*)
  into v_word_count
  from public.game_words
  where game_id = new.id;

  if v_word_count = 0 then
    raise exception using message = 'NO_SUBMITTED_WORDS', errcode = 'P0001';
  end if;

  v_turn_duration := coalesce(
    (new.settings ->> 'turn_duration_seconds')::integer,
    60
  );

  if v_turn_duration < 30 or v_turn_duration > 120 then
    raise exception using message = 'INVALID_TURN_DURATION', errcode = 'P0001';
  end if;

  v_now := pg_catalog.clock_timestamp();

  -- Snapshot the Round 1 player rotation.
  if new.mode = 'six_v_six' then
    insert into public.game_round_players (
      game_id,
      round_number,
      team_id,
      position,
      participant_id
    )
    select
      new.id,
      1,
      p.team_id,
      pg_catalog.row_number() over (
        partition by p.team_id
        order by pg_catalog.random()
      )::integer,
      p.id
    from public.participants p
    where p.game_id = new.id
      and p.team_id is not null
      and p.removed_at is null;

  elsif new.mode = 'hot_seat' then
    insert into public.game_round_players (
      game_id,
      round_number,
      team_id,
      position,
      hot_seat_team_member_id
    )
    select
      new.id,
      1,
      member.team_id,
      pg_catalog.row_number() over (
        partition by member.team_id
        order by pg_catalog.random()
      )::integer,
      member.id
    from public.hot_seat_team_members member
    join public.hot_seat_team_devices device
      on device.game_id = member.game_id
     and device.team_id = member.team_id
    join public.participants participant
      on participant.game_id = device.game_id
     and participant.id = device.participant_id
    where member.game_id = new.id
      and participant.removed_at is null;

  else
    raise exception using message = 'INVALID_GAME_MODE', errcode = 'P0001';
  end if;

  -- Both teams must have at least one eligible player.
  for v_team_id in
    select id
    from public.teams
    where game_id = new.id
  loop
    if not exists (
      select 1
      from public.game_round_players
      where game_id = new.id
        and round_number = 1
        and team_id = v_team_id
    ) then
      raise exception using message = 'TEAM_HAS_NO_PLAYERS', errcode = 'P0001';
    end if;
  end loop;

  -- Create the shared Round 1 word pool.
  insert into public.game_round_words (
    game_id,
    round_number,
    word_id
  )
  select
    new.id,
    1,
    word.id
  from public.game_words word
  where word.game_id = new.id;

  -- Select the first word, but do not expose it to players yet.
  update public.game_round_words
  set
    status = 'current',
    selected_at = v_now
  where id = (
    select id
    from public.game_round_words
    where game_id = new.id
      and round_number = 1
      and status = 'available'
    order by pg_catalog.random()
    limit 1
  );

  -- Initialize both team scores.
  insert into public.game_round_scores (
    game_id,
    round_number,
    team_id,
    score
  )
  select
    new.id,
    1,
    team.id,
    0
  from public.teams team
  where team.game_id = new.id;

  -- Randomly select the starting team and its first player.
  select id
  into v_starting_team_id
  from public.teams
  where game_id = new.id
  order by pg_catalog.random()
  limit 1;

  select
    player.id,
    player.participant_id
  into
    v_starting_player_id,
    v_starting_participant_id
  from public.game_round_players player
  where player.game_id = new.id
    and player.round_number = 1
    and player.team_id = v_starting_team_id
    and player.position = 1;

  if v_starting_player_id is null then
    raise exception using message = 'STARTING_PLAYER_NOT_FOUND', errcode = 'P0001';
  end if;

  -- Enter ready state. The first turn and its timer do not exist yet.
  new.phase := 'ready';
  new.current_round := 1;
  new.current_team_id := v_starting_team_id;
  new.current_participant_id := v_starting_participant_id;
  new.current_turn_id := null;
  new.turn_deadline := null;
  new.round_break_deadline := null;

  return new;
end;
$$;


-- ------------------------------------------------------------
-- Start the first turn after the selected player confirms.
-- This function is called only by the trusted server action.
-- ------------------------------------------------------------

create or replace function public.start_first_turn(
  p_game_id uuid,
  p_participant_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_round_player public.game_round_players%rowtype;
  v_turn_duration integer;
  v_now timestamptz;
  v_deadline timestamptz;
  v_turn_id uuid;
begin
  if p_game_id is null or p_participant_id is null then
    raise exception using message = 'INVALID_INPUT', errcode = 'P0001';
  end if;

  -- Serialize the start request and prevent duplicate first turns.
  select *
  into v_game
  from public.games
  where id = p_game_id
  for update;

  if not found
    or v_game.status <> 'active'
    or v_game.closed_at is not null
    or v_game.phase <> 'ready'
    or v_game.current_round <> 1
    or v_game.current_team_id is null
    or v_game.current_turn_id is not null
    or v_game.turn_deadline is not null
  then
    raise exception using message = 'GAME_NOT_READY', errcode = 'P0001';
  end if;

  -- Find the selected first player for the starting team.
  select *
  into v_round_player
  from public.game_round_players
  where game_id = p_game_id
    and round_number = 1
    and team_id = v_game.current_team_id
    and position = 1;

  if not found then
    raise exception using message = 'STARTING_PLAYER_NOT_FOUND', errcode = 'P0001';
  end if;

  -- The guest session must still belong to an active participant.
  if not exists (
    select 1
    from public.participants participant
    where participant.id = p_participant_id
      and participant.game_id = p_game_id
      and participant.removed_at is null
  ) then
    raise exception using message = 'PARTICIPANT_NOT_FOUND', errcode = 'P0001';
  end if;

  if v_game.mode = 'six_v_six' then
    -- Only the selected player can start a Six vs Six turn.
    if v_round_player.participant_id is distinct from p_participant_id
      or v_game.current_participant_id is distinct from p_participant_id
      or not exists (
        select 1
        from public.participants participant
        where participant.id = p_participant_id
          and participant.game_id = p_game_id
          and participant.team_id = v_game.current_team_id
          and participant.removed_at is null
      )
    then
      raise exception using message = 'NOT_SELECTED_PLAYER', errcode = 'P0001';
    end if;

  elsif v_game.mode = 'hot_seat' then
    -- The selected Hot Seat player is represented by their team's device.
    if v_round_player.hot_seat_team_member_id is null
      or not exists (
        select 1
        from public.hot_seat_team_devices device
        where device.game_id = p_game_id
          and device.team_id = v_game.current_team_id
          and device.participant_id = p_participant_id
      )
    then
      raise exception using message = 'NOT_SELECTED_PLAYER', errcode = 'P0001';
    end if;

  else
    raise exception using message = 'INVALID_GAME_MODE', errcode = 'P0001';
  end if;

  v_turn_duration := coalesce(
    (v_game.settings ->> 'turn_duration_seconds')::integer,
    60
  );

  if v_turn_duration < 30 or v_turn_duration > 120 then
    raise exception using message = 'INVALID_TURN_DURATION', errcode = 'P0001';
  end if;

  v_now := pg_catalog.clock_timestamp();
  v_deadline := v_now + pg_catalog.make_interval(secs => v_turn_duration);
  v_turn_id := pg_catalog.gen_random_uuid();

  insert into public.game_turns (
    id,
    game_id,
    round_number,
    team_id,
    round_player_id,
    turn_number,
    started_at,
    deadline
  )
  values (
    v_turn_id,
    p_game_id,
    1,
    v_game.current_team_id,
    v_round_player.id,
    1,
    v_now,
    v_deadline
  );

  update public.games
  set
    phase = 'in_progress',
    current_turn_id = v_turn_id,
    turn_deadline = v_deadline,
    updated_at = v_now
  where id = p_game_id;

  return true;
end;
$$;


-- ------------------------------------------------------------
-- Permissions
-- ------------------------------------------------------------

revoke all on function
  public.initialize_gameplay_after_word_submission()
from public, anon, authenticated;

revoke all on function
  public.start_first_turn(uuid, uuid)
from public, anon, authenticated;

grant execute on function
  public.start_first_turn(uuid, uuid)
to service_role;