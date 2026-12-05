create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(25);

-- ------------------------------------------------------------
-- Fixtures
-- ------------------------------------------------------------

insert into auth.users (
  id,
  aud,
  role,
  email,
  raw_app_meta_data,
  raw_user_meta_data
)
values (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'authenticated',
  'authenticated',
  'process-round-break-test@example.com',
  '{}'::jsonb,
  '{}'::jsonb
);

insert into public.games (
  id,
  host_id,
  join_code,
  mode,
  phase,
  settings
)
values (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'RB1001',
  'six_v_six',
  'word_submission',
  '{"turn_duration_seconds": 60, "words_per_player": 2}'::jsonb
);

insert into public.teams (id, game_id, name)
values
  (
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'Team 1'
  ),
  (
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'Team 2'
  );

insert into public.participants (
  id,
  game_id,
  team_id,
  display_name,
  session_token_hash
)
values
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd01',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
    'Team 1 Player 1',
    repeat('a', 64)
  ),
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd02',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
    'Team 1 Player 2',
    repeat('b', 64)
  ),
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd03',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
    'Team 2 Player 1',
    repeat('c', 64)
  ),
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd04',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
    'Team 2 Player 2',
    repeat('d', 64)
  );

insert into public.game_words (
  id,
  game_id,
  participant_id,
  word,
  normalized_word
)
values
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee01',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd01',
    'Elephant',
    'elephant'
  ),
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee02',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd02',
    'Bicycle',
    'bicycle'
  );

-- Initialize Round 1 through the existing phase trigger.
update public.games
set phase = 'team_setup'
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

create temporary table test_context (
  original_team_id uuid not null,
  opposing_team_id uuid not null,
  initial_turn_id uuid not null
) on commit drop;

insert into test_context
select
  game.current_team_id,
  opposing_team.id,
  game.current_turn_id
from public.games game
join public.teams opposing_team
  on opposing_team.game_id = game.id
 and opposing_team.id <> game.current_team_id
where game.id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

-- Record that the opposing team previously used position 1.
-- This lets us verify that its Round 2 rotation continues at 2.
insert into public.game_turns (
  game_id,
  round_number,
  team_id,
  round_player_id,
  turn_number,
  started_at,
  deadline,
  ended_at,
  end_reason
)
select
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  1,
  context.opposing_team_id,
  round_player.id,
  2,
  pg_catalog.clock_timestamp() - interval '10 seconds',
  pg_catalog.clock_timestamp() - interval '9 seconds',
  pg_catalog.clock_timestamp() - interval '8 seconds',
  'timeout'
from test_context context
join public.game_round_players round_player
  on round_player.game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
 and round_player.round_number = 1
 and round_player.team_id = context.opposing_team_id
 and round_player.position = 1;

-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

select extensions.ok(
  pg_catalog.has_function_privilege(
    'service_role',
    'public.process_round_break(uuid)',
    'EXECUTE'
  ),
  'Service role can execute process_round_break'
);

select extensions.ok(
  not pg_catalog.has_function_privilege(
    'anon',
    'public.process_round_break(uuid)',
    'EXECUTE'
  ),
  'Anonymous users cannot execute process_round_break'
);

select extensions.ok(
  not pg_catalog.has_function_privilege(
    'authenticated',
    'public.process_round_break(uuid)',
    'EXECUTE'
  ),
  'Authenticated users cannot execute process_round_break'
);


-- ------------------------------------------------------------
-- Input and expiration validation
-- ------------------------------------------------------------

select extensions.throws_ok(
  $$
    select *
    from public.process_round_break(null);
  $$,
  'P0001',
  'INVALID_INPUT',
  'A null game ID is rejected'
);

select extensions.throws_ok(
  $$
    select *
    from public.process_round_break(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
    );
  $$,
  'P0001',
  'CONFLICT',
  'A round break cannot be processed while gameplay is active'
);


-- ------------------------------------------------------------
-- Prepare Round 1 completion
-- ------------------------------------------------------------

update public.game_turns
set
  ended_at = pg_catalog.clock_timestamp(),
  end_reason = 'round_complete'
where id = (select initial_turn_id from test_context);

update public.game_round_words
set
  status = 'guessed',
  selected_at = coalesce(
    selected_at,
    pg_catalog.clock_timestamp()
  ),
  guessed_at = pg_catalog.clock_timestamp()
where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  and round_number = 1;

update public.games
set
  phase = 'round_break',
  current_team_id = null,
  current_participant_id = null,
  current_turn_id = null,
  turn_deadline = null,
  round_break_deadline = pg_catalog.clock_timestamp() - interval '1 second'
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';


-- ------------------------------------------------------------
-- Round 1 -> Round 2
-- ------------------------------------------------------------

create temporary table round_two_result
on commit drop
as
select *
from public.process_round_break(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
);

select extensions.is(
  (select phase from round_two_result),
  'in_progress',
  'The game returns to in_progress for Round 2'
);

select extensions.is(
  (select round_number::integer from round_two_result),
  2,
  'The next round is Round 2'
);

select extensions.is(
  (select team_id from round_two_result),
  (select opposing_team_id from test_context),
  'Round 2 starts with the opposing team'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_players
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 2
  ),
  4,
  'Round 2 copies the complete player rotation'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_players round_one
    join public.game_round_players round_two
      on round_two.game_id = round_one.game_id
     and round_two.round_number = 2
     and round_two.team_id = round_one.team_id
     and round_two.position = round_one.position
     and round_two.participant_id
       is not distinct from round_one.participant_id
     and round_two.hot_seat_team_member_id
       is not distinct from round_one.hot_seat_team_member_id
    where round_one.game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_one.round_number = 1
  ),
  4,
  'Round 2 preserves the exact Round 1 player order and identities'
);

select extensions.is(
  (
    select round_player.position
    from public.game_turns turn
    join public.game_round_players round_player
      on round_player.id = turn.round_player_id
    where turn.id = (select turn_id from round_two_result)
  ),
  2,
  'Round 2 continues the opposing team rotation at position 2'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_words
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 2
  ),
  2,
  'Round 2 receives a fresh copy of the complete word pool'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_scores
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 2
      and score = 0
  ),
  2,
  'Both Round 2 team scores are initialized to zero'
);

select extensions.ok(
  (
    select
      current_round = 2
      and current_team_id = (select team_id from round_two_result)
      and current_turn_id = (select turn_id from round_two_result)
      and current_participant_id = (
        select participant_id from round_two_result
      )
      and turn_deadline = (select turn_deadline from round_two_result)
      and round_break_deadline is null
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  ),
  'The game stores the new Round 2 turn state'
);


-- ------------------------------------------------------------
-- Prepare Round 2 completion
-- ------------------------------------------------------------

update public.game_turns
set
  ended_at = pg_catalog.clock_timestamp(),
  end_reason = 'round_complete'
where id = (select turn_id from round_two_result);

update public.game_round_words
set
  status = 'guessed',
  selected_at = coalesce(
    selected_at,
    pg_catalog.clock_timestamp()
  ),
  guessed_at = pg_catalog.clock_timestamp()
where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  and round_number = 2;

update public.games
set
  phase = 'round_break',
  current_team_id = null,
  current_participant_id = null,
  current_turn_id = null,
  turn_deadline = null,
  round_break_deadline = pg_catalog.clock_timestamp() - interval '1 second'
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';


-- ------------------------------------------------------------
-- Round 2 -> Round 3
-- ------------------------------------------------------------

create temporary table round_three_result
on commit drop
as
select *
from public.process_round_break(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
);

select extensions.is(
  (select round_number::integer from round_three_result),
  3,
  'The next round is Round 3'
);

select extensions.is(
  (select team_id from round_three_result),
  (select original_team_id from test_context),
  'Round 3 starts with the original Round 1 starting team'
);

select extensions.is(
  (
    select round_player.position
    from public.game_turns turn
    join public.game_round_players round_player
      on round_player.id = turn.round_player_id
    where turn.id = (select turn_id from round_three_result)
  ),
  2,
  'Round 3 continues the original starting team rotation'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_words
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 3
  ),
  2,
  'Round 3 receives a fresh copy of the complete word pool'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_scores
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 3
      and score = 0
  ),
  2,
  'Both Round 3 team scores are initialized to zero'
);


-- ------------------------------------------------------------
-- Prepare Round 3 completion
-- ------------------------------------------------------------

update public.game_turns
set
  ended_at = pg_catalog.clock_timestamp(),
  end_reason = 'round_complete'
where id = (select turn_id from round_three_result);

update public.game_round_words
set
  status = 'guessed',
  selected_at = coalesce(
    selected_at,
    pg_catalog.clock_timestamp()
  ),
  guessed_at = pg_catalog.clock_timestamp()
where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  and round_number = 3;

update public.games
set
  phase = 'round_break',
  current_team_id = null,
  current_participant_id = null,
  current_turn_id = null,
  turn_deadline = null,
  round_break_deadline = pg_catalog.clock_timestamp() - interval '1 second'
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';


-- ------------------------------------------------------------
-- Round 3 -> Game completion
-- ------------------------------------------------------------

create temporary table final_result
on commit drop
as
select *
from public.process_round_break(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
);

select extensions.is(
  (select status from final_result),
  'completed',
  'The game status becomes completed after Round 3'
);

select extensions.is(
  (select phase from final_result),
  'completed',
  'The game phase becomes completed after Round 3'
);

select extensions.ok(
  (
    select
      status = 'completed'
      and phase = 'completed'
      and completed_at is not null
      and closed_at is not null
      and completed_at = closed_at
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  ),
  'Game completion timestamps satisfy the lifecycle requirements'
);

select extensions.ok(
  (
    select
      current_team_id is null
      and current_participant_id is null
      and current_turn_id is null
      and turn_deadline is null
      and round_break_deadline is null
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  ),
  'All active gameplay fields are cleared when the game completes'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_turns
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and ended_at is null
  ),
  0,
  'No active turns remain after game completion'
);

select extensions.throws_ok(
  $$
    select *
    from public.process_round_break(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
    );
  $$,
  'P0001',
  'CONFLICT',
  'A completed game cannot process another round break'
);

select * from extensions.finish();

rollback;
