-- ============================================================
-- Luis-leaf: Process a completed round break
-- ============================================================

create or replace function public.process_round_break(
  p_game_id uuid
)
returns table (
  game_id uuid,
  status text,
  phase text,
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

  v_now timestamptz;
  v_next_round smallint;

  v_original_starting_team_id uuid;
  v_next_team_id uuid;

  v_last_position integer;
  v_next_player public.game_round_players%rowtype;

  v_turn_duration integer;
  v_next_turn_id uuid;
  v_next_turn_deadline timestamptz;
  v_next_word_id uuid;

  v_remaining_words integer;
  v_inserted_count integer;
begin
  -- ----------------------------------------------------------
  -- Validate input.
  -- ----------------------------------------------------------

  if p_game_id is null then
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
    or v_game.phase <> 'round_break'
    or v_game.current_round is null
    or v_game.current_round not between 1 and 3
    or v_game.round_break_deadline is null
  then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  if v_game.round_break_deadline > v_now then
    raise exception using
      message = 'ROUND_BREAK_NOT_EXPIRED',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Verify that the round is fully complete.
  -- ----------------------------------------------------------

  if not exists (
    select 1
    from public.game_round_words
    where public.game_round_words.game_id = p_game_id
      and public.game_round_words.round_number = v_game.current_round
  ) then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  if exists (
    select 1
    from public.game_round_words
    where public.game_round_words.game_id = p_game_id
      and public.game_round_words.round_number = v_game.current_round
      and public.game_round_words.status <> 'guessed'
  ) then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  if exists (
    select 1
    from public.game_turns
    where public.game_turns.game_id = p_game_id
      and public.game_turns.ended_at is null
  ) then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Round 3 is the final round.
  -- Complete and close the game.
  -- ----------------------------------------------------------

  if v_game.current_round = 3 then
    update public.games
    set
      status = 'completed',
      phase = 'completed',
      completed_at = v_now,
      closed_at = v_now,
      current_round = 3,
      current_team_id = null,
      current_participant_id = null,
      current_turn_id = null,
      turn_deadline = null,
      round_break_deadline = null,
      updated_at = v_now
    where public.games.id = p_game_id;

    return query
    select
      p_game_id,
      'completed'::text,
      'completed'::text,
      3::smallint,
      null::uuid,
      null::uuid,
      null::integer,
      null::uuid,
      null::uuid,
      null::uuid,
      null::uuid,
      null::timestamptz,
      0;

    return;
  end if;

  -- ----------------------------------------------------------
  -- Validate and read the turn duration.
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
  -- Find the team that originally started Round 1.
  -- ----------------------------------------------------------

  select public.game_turns.team_id
  into v_original_starting_team_id
  from public.game_turns
  where public.game_turns.game_id = p_game_id
    and public.game_turns.round_number = 1
    and public.game_turns.turn_number = 1;

  if v_original_starting_team_id is null then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- Round 2 starts with the opposing team.
  -- Round 3 starts with the original Round 1 team.
  if v_game.current_round = 1 then
    select public.teams.id
    into v_next_team_id
    from public.teams
    where public.teams.game_id = p_game_id
      and public.teams.id <> v_original_starting_team_id
    order by public.teams.id
    limit 1;
  else
    v_next_team_id := v_original_starting_team_id;
  end if;

  if v_next_team_id is null then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  v_next_round := v_game.current_round + 1;

  -- ----------------------------------------------------------
  -- Copy the original randomized player order into the next
  -- round. Positions and player identities remain unchanged.
  -- ----------------------------------------------------------

  insert into public.game_round_players (
    game_id,
    round_number,
    team_id,
    position,
    participant_id,
    hot_seat_team_member_id
  )
  select
    round_player.game_id,
    v_next_round,
    round_player.team_id,
    round_player.position,
    round_player.participant_id,
    round_player.hot_seat_team_member_id
  from public.game_round_players as round_player
  where round_player.game_id = p_game_id
    and round_player.round_number = 1;

  get diagnostics v_inserted_count = row_count;

  if v_inserted_count = 0 then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Create a fresh copy of the complete word pool.
  -- ----------------------------------------------------------

  insert into public.game_round_words (
    game_id,
    round_number,
    word_id,
    status
  )
  select
    game_word.game_id,
    v_next_round,
    game_word.id,
    'available'
  from public.game_words as game_word
  where game_word.game_id = p_game_id;

  get diagnostics v_inserted_count = row_count;

  if v_inserted_count = 0 then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Initialize both team scores for the new round.
  -- ----------------------------------------------------------

  insert into public.game_round_scores (
    game_id,
    round_number,
    team_id,
    score
  )
  select
    public.teams.game_id,
    v_next_round,
    public.teams.id,
    0
  from public.teams
  where public.teams.game_id = p_game_id;

  get diagnostics v_inserted_count = row_count;

  if v_inserted_count <> 2 then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Continue the starting team's independent player rotation.
  -- Find its most recently used position across earlier rounds.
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
    and previous_turn.round_number < v_next_round
    and previous_turn.team_id = v_next_team_id
  order by
    previous_turn.round_number desc,
    previous_turn.turn_number desc
  limit 1;

  -- Select the next position, wrapping to position 1 when needed.
  select round_player.*
  into v_next_player
  from public.game_round_players as round_player
  where round_player.game_id = p_game_id
    and round_player.round_number = v_next_round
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
  -- Select a random word for the new round.
  -- ----------------------------------------------------------

  select round_word.id
  into v_next_word_id
  from public.game_round_words as round_word
  where round_word.game_id = p_game_id
    and round_word.round_number = v_next_round
    and round_word.status = 'available'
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
  -- Create the first turn of the new round.
  -- ----------------------------------------------------------

  v_next_turn_deadline :=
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
    v_next_round,
    v_next_team_id,
    v_next_player.id,
    1,
    v_now,
    v_next_turn_deadline
  )
  returning id into v_next_turn_id;

  -- ----------------------------------------------------------
  -- Update the authoritative active game state.
  -- ----------------------------------------------------------

  update public.games
  set
    phase = 'in_progress',
    current_round = v_next_round,
    current_team_id = v_next_team_id,
    current_participant_id = v_next_player.participant_id,
    current_turn_id = v_next_turn_id,
    turn_deadline = v_next_turn_deadline,
    round_break_deadline = null,
    updated_at = v_now
  where public.games.id = p_game_id;

  -- ----------------------------------------------------------
  -- Count words remaining in the new round.
  -- ----------------------------------------------------------

  select count(*)::integer
  into v_remaining_words
  from public.game_round_words
  where public.game_round_words.game_id = p_game_id
    and public.game_round_words.round_number = v_next_round
    and public.game_round_words.status = 'available';

  -- ----------------------------------------------------------
  -- Return the resulting authoritative gameplay state.
  -- ----------------------------------------------------------

  return query
  select
    p_game_id,
    'active'::text,
    'in_progress'::text,
    v_next_round,
    v_next_team_id,
    v_next_turn_id,
    1,
    v_next_player.id,
    v_next_player.participant_id,
    v_next_player.hot_seat_team_member_id,
    v_next_word_id,
    v_next_turn_deadline,
    v_remaining_words;
end;
$$;

revoke all on function public.process_round_break(uuid)
  from public, anon, authenticated;

grant execute on function public.process_round_break(uuid)
  to service_role;
