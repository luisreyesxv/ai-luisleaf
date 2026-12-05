-- ============================================================
-- Luis-leaf: Process an expired turn
-- ============================================================

create or replace function public.process_turn_timeout(
  p_game_id uuid,
  p_expected_turn_id uuid
)
returns table (
  game_id uuid,
  round_number smallint,
  team_id uuid,
  turn_id uuid,
  turn_number integer,
  round_player_id uuid,
  participant_id uuid,
  hot_seat_team_member_id uuid,
  current_word_id uuid,
  turn_deadline timestamptz,
  remaining_words integer
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_turn public.game_turns%rowtype;
  v_word public.game_round_words%rowtype;
  v_next_player public.game_round_players%rowtype;

  v_now timestamptz;
  v_next_team_id uuid;
  v_last_position integer;
  v_next_turn_number integer;
  v_turn_duration integer;
  v_next_turn_id uuid;
  v_next_word_id uuid;
  v_next_deadline timestamptz;
  v_remaining_words integer;
begin
  -- ----------------------------------------------------------
  -- Validate input.
  -- ----------------------------------------------------------

  if p_game_id is null or p_expected_turn_id is null then
    raise exception using
      message = 'INVALID_INPUT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Lock the game to serialize gameplay actions.
  -- ----------------------------------------------------------

  select *
  into v_game
  from public.games
  where public.games.id = p_game_id
  for update;

  if not found then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- Capture time only after acquiring the game lock.
  v_now := pg_catalog.clock_timestamp();

  if v_game.status <> 'active'
    or v_game.closed_at is not null
    or v_game.phase <> 'in_progress'
    or v_game.current_turn_id is distinct from p_expected_turn_id
    or v_game.current_round is null
    or v_game.current_team_id is null
    or v_game.turn_deadline is null
  then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Lock and validate the expected active turn.
  -- ----------------------------------------------------------

  select *
  into v_turn
  from public.game_turns
  where public.game_turns.id = p_expected_turn_id
    and public.game_turns.game_id = p_game_id
    and public.game_turns.ended_at is null
  for update;

  if not found
    or v_turn.round_number <> v_game.current_round
    or v_turn.team_id <> v_game.current_team_id
    or v_turn.deadline is distinct from v_game.turn_deadline
  then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  if v_turn.deadline > v_now then
    raise exception using
      message = 'TURN_NOT_EXPIRED',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Read and validate the configured turn duration.
  -- ----------------------------------------------------------

  v_turn_duration :=
    (v_game.settings ->> 'turn_duration_seconds')::integer;

  if v_turn_duration is null
    or v_turn_duration not between 30 and 120
  then
    raise exception using
      message = 'INVALID_TURN_DURATION',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Lock the current word and return it to the available pool.
  -- ----------------------------------------------------------

  select *
  into v_word
  from public.game_round_words
  where public.game_round_words.game_id = p_game_id
    and public.game_round_words.round_number = v_game.current_round
    and public.game_round_words.status = 'current'
  for update;

  if not found then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  update public.game_round_words
  set
    status = 'available',
    selected_at = null,
    guessed_at = null
  where public.game_round_words.id = v_word.id;

  -- ----------------------------------------------------------
  -- Find the opposing team.
  -- ----------------------------------------------------------

  select public.teams.id
  into v_next_team_id
  from public.teams
  where public.teams.game_id = p_game_id
    and public.teams.id <> v_game.current_team_id
  order by public.teams.id
  limit 1;

  if v_next_team_id is null then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Find the last player used by the opposing team.
  -- Rotation advances independently for each team.
  -- ----------------------------------------------------------

  select round_player.position
  into v_last_position
  from public.game_turns as previous_turn
  join public.game_round_players as round_player
    on round_player.id = previous_turn.round_player_id
   and round_player.game_id = previous_turn.game_id
   and round_player.round_number = previous_turn.round_number
   and round_player.team_id = previous_turn.team_id
  where previous_turn.game_id = p_game_id
    and previous_turn.round_number = v_game.current_round
    and previous_turn.team_id = v_next_team_id
  order by previous_turn.turn_number desc
  limit 1;

  -- ----------------------------------------------------------
  -- Select the next player, wrapping to the first position.
  -- ----------------------------------------------------------

  select round_player.*
  into v_next_player
  from public.game_round_players as round_player
  where round_player.game_id = p_game_id
    and round_player.round_number = v_game.current_round
    and round_player.team_id = v_next_team_id
  order by
    case
      when round_player.position > coalesce(v_last_position, 0)
        then 0
      else 1
    end,
    round_player.position
  limit 1
  for update;

  if not found then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Select a random word from the available pool.
  -- The timed-out word is eligible for selection again.
  -- ----------------------------------------------------------

  select public.game_round_words.id
  into v_next_word_id
  from public.game_round_words
  where public.game_round_words.game_id = p_game_id
    and public.game_round_words.round_number = v_game.current_round
    and public.game_round_words.status = 'available'
  order by pg_catalog.random()
  limit 1
  for update;

  if v_next_word_id is null then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  update public.game_round_words
  set
    status = 'current',
    selected_at = v_now
  where public.game_round_words.id = v_next_word_id;

  -- ----------------------------------------------------------
  -- End the expired turn.
  -- ----------------------------------------------------------

  update public.game_turns
  set
    ended_at = v_now,
    end_reason = 'timeout'
  where public.game_turns.id = p_expected_turn_id
    and public.game_turns.ended_at is null;

  if not found then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Create the opposing team's turn with a fresh timer.
  -- ----------------------------------------------------------

  select
    coalesce(pg_catalog.max(public.game_turns.turn_number), 0) + 1
  into v_next_turn_number
  from public.game_turns
  where public.game_turns.game_id = p_game_id
    and public.game_turns.round_number = v_game.current_round;

  v_next_deadline :=
    v_now + pg_catalog.make_interval(secs => v_turn_duration);

  insert into public.game_turns (
    game_id,
    round_number,
    team_id,
    round_player_id,
    turn_number,
    started_at,
    deadline
  )
  values (
    p_game_id,
    v_game.current_round,
    v_next_team_id,
    v_next_player.id,
    v_next_turn_number,
    v_now,
    v_next_deadline
  )
  returning id into v_next_turn_id;

  -- ----------------------------------------------------------
  -- Update the authoritative active game state.
  -- ----------------------------------------------------------

  update public.games
  set
    current_team_id = v_next_team_id,
    current_participant_id = v_next_player.participant_id,
    current_turn_id = v_next_turn_id,
    turn_deadline = v_next_deadline,
    updated_at = v_now
  where public.games.id = p_game_id;

  -- ----------------------------------------------------------
  -- Count the words still available after selecting one.
  -- ----------------------------------------------------------

  select count(*)::integer
  into v_remaining_words
  from public.game_round_words
  where public.game_round_words.game_id = p_game_id
    and public.game_round_words.round_number = v_game.current_round
    and public.game_round_words.status = 'available';

  -- ----------------------------------------------------------
  -- Return the resulting authoritative gameplay state.
  -- ----------------------------------------------------------

  return query
  select
    p_game_id,
    v_game.current_round,
    v_next_team_id,
    v_next_turn_id,
    v_next_turn_number,
    v_next_player.id,
    v_next_player.participant_id,
    v_next_player.hot_seat_team_member_id,
    v_next_word_id,
    v_next_deadline,
    v_remaining_words;
end;
$$;

revoke all on function public.process_turn_timeout(uuid, uuid)
  from public, anon, authenticated;

grant execute on function public.process_turn_timeout(uuid, uuid)
  to service_role;