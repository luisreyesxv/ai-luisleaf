-- ============================================================
-- Luis-leaf: Record a correct guess
-- ============================================================

create or replace function public.record_correct_guess(
  p_game_id uuid,
  p_expected_turn_id uuid
)
returns table (
  game_id uuid,
  round_number smallint,
  team_id uuid,
  score integer,
  remaining_words integer,
  phase text,
  current_word_id uuid,
  round_break_deadline timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_turn public.game_turns%rowtype;
  v_word public.game_round_words%rowtype;

  v_now timestamptz;
  v_next_word_id uuid;
  v_score integer;
  v_remaining_words integer;
  v_phase text;
  v_current_word_id uuid;
  v_round_break_deadline timestamptz;
begin
  -- ----------------------------------------------------------
  -- Validate input.
  -- ----------------------------------------------------------

  if p_game_id is null or p_expected_turn_id is null then
    raise exception using
      message = 'INVALID_INPUT',
      errcode = 'P0001';
  end if;

  v_now := pg_catalog.clock_timestamp();

  -- ----------------------------------------------------------
  -- Lock the game to serialize gameplay actions.
  -- ----------------------------------------------------------

  select *
  into v_game
  from public.games
  where id = p_game_id
  for update;

  if not found then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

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
    and ended_at is null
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

  if v_turn.deadline <= v_now then
    raise exception using
      message = 'TURN_EXPIRED',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Lock the current word.
  -- ----------------------------------------------------------

  select *
  into v_word
  from public.game_round_words
  where public.game_round_words.game_id = p_game_id
    and public.game_round_words.round_number = v_game.current_round
    and status = 'current'
  for update;

  if not found then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Record the guess and mark the word as guessed.
  -- ----------------------------------------------------------

  update public.game_round_words
  set
    status = 'guessed',
    guessed_at = v_now
  where id = v_word.id;

  insert into public.game_word_guesses (
    game_id,
    round_number,
    word_id,
    turn_id,
    guessed_at
  )
  values (
    p_game_id,
    v_game.current_round,
    v_word.word_id,
    p_expected_turn_id,
    v_now
  );

  -- ----------------------------------------------------------
  -- Award one point to the current team.
  -- ----------------------------------------------------------

  update public.game_round_scores
  set
    score = public.game_round_scores.score + 1,
    updated_at = v_now
  where game_round_scores.game_id = p_game_id
    and game_round_scores.round_number = v_game.current_round
    and game_round_scores.team_id = v_game.current_team_id
  returning game_round_scores.score
  into v_score;

  if not found then
    raise exception using
      message = 'SCORE_NOT_INITIALIZED',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Check whether words remain in this round.
  -- ----------------------------------------------------------

  select count(*)::integer
  into v_remaining_words
  from public.game_round_words
  where public.game_round_words.game_id = p_game_id
    and public.game_round_words.round_number = v_game.current_round
    and status = 'available';

  if v_remaining_words > 0 then
    -- --------------------------------------------------------
    -- Select the next word without changing the active turn.
    -- --------------------------------------------------------

    select id
    into v_next_word_id
    from public.game_round_words
    where public.game_round_words.game_id = p_game_id
      and public.game_round_words.round_number = v_game.current_round
      and status = 'available'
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
    where id = v_next_word_id;

    v_current_word_id := v_next_word_id;
    v_phase := 'in_progress';
    v_round_break_deadline := null;
  else
    -- --------------------------------------------------------
    -- The round is complete. End the turn and start the break.
    -- --------------------------------------------------------

    update public.game_turns
    set
      ended_at = v_now,
      end_reason = 'round_complete'
    where public.game_turns.id = p_expected_turn_id
      and ended_at is null;

    if not found then
      raise exception using
        message = 'CONFLICT',
        errcode = 'P0001';
    end if;

    v_round_break_deadline := v_now + interval '10 seconds';

    update public.games
    set
      phase = 'round_break',
      current_team_id = null,
      current_participant_id = null,
      current_turn_id = null,
      turn_deadline = null,
      round_break_deadline = v_round_break_deadline,
      updated_at = v_now
    where id = p_game_id;

    v_current_word_id := null;
    v_phase := 'round_break';
  end if;

  -- ----------------------------------------------------------
  -- Return the resulting authoritative gameplay state.
  -- ----------------------------------------------------------

  return query
  select
    p_game_id,
    v_game.current_round,
    v_game.current_team_id,
    v_score,
    v_remaining_words,
    v_phase,
    v_current_word_id,
    v_round_break_deadline;
end;
$$;

revoke all on function public.record_correct_guess(uuid, uuid)
  from public, anon, authenticated;

grant execute on function public.record_correct_guess(uuid, uuid)
  to service_role;