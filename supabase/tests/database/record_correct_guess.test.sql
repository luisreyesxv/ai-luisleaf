create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(18);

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
  'record-correct-guess-test@example.com',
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
  'RG1001',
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
    'Player One',
    repeat('a', 64)
  ),
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd02',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
    'Player Two',
    repeat('b', 64)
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
    'dddddddd-dddd-4ddd-8ddd-dddddddddd01',
    'Bicycle',
    'bicycle'
  );

-- Initialize gameplay through the existing phase trigger.
update public.games
set phase = 'team_setup'
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

create temporary table test_turn (
  id uuid not null
) on commit drop;

insert into test_turn (id)
select current_turn_id
from public.games
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

select extensions.ok(
  pg_catalog.has_function_privilege(
    'service_role',
    'public.record_correct_guess(uuid,uuid)',
    'EXECUTE'
  ),
  'Service role can execute record_correct_guess'
);

select extensions.ok(
  not pg_catalog.has_function_privilege(
    'anon',
    'public.record_correct_guess(uuid,uuid)',
    'EXECUTE'
  ),
  'Anonymous users cannot execute record_correct_guess'
);

select extensions.ok(
  not pg_catalog.has_function_privilege(
    'authenticated',
    'public.record_correct_guess(uuid,uuid)',
    'EXECUTE'
  ),
  'Authenticated users cannot execute record_correct_guess'
);


-- ------------------------------------------------------------
-- Input and stale-turn validation
-- ------------------------------------------------------------

select extensions.throws_ok(
  $$
    select *
    from public.record_correct_guess(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      null
    );
  $$,
  'P0001',
  'INVALID_INPUT',
  'A null expected turn ID is rejected'
);

select extensions.throws_ok(
  $$
    select *
    from public.record_correct_guess(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  'P0001',
  'CONFLICT',
  'A stale turn ID is rejected'
);


-- ------------------------------------------------------------
-- First correct guess
-- ------------------------------------------------------------

create temporary table first_guess_result
on commit drop
as
select *
from public.record_correct_guess(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  (select id from test_turn)
);

select extensions.is(
  (select score from first_guess_result),
  1,
  'The first correct guess awards one point'
);

select extensions.is(
  (select remaining_words from first_guess_result),
  1,
  'One available word remains after the first guess'
);

select extensions.ok(
  (select current_word_id is not null from first_guess_result),
  'A new current word is selected'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  ),
  'in_progress',
  'The game remains in progress while words remain'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_turns
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and ended_at is null
  ),
  1,
  'The active turn continues after a correct guess'
);


-- ------------------------------------------------------------
-- Second correct guess: round completion
-- ------------------------------------------------------------

create temporary table second_guess_result
on commit drop
as
select *
from public.record_correct_guess(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  (select id from test_turn)
);

select extensions.is(
  (select score from second_guess_result),
  2,
  'The second correct guess awards another point'
);

select extensions.is(
  (select remaining_words from second_guess_result),
  0,
  'No available words remain after the second guess'
);

select extensions.is(
  (select phase from second_guess_result),
  'round_break',
  'The final correct guess starts the round break'
);

select extensions.ok(
  (
    select round_break_deadline is not null
    from second_guess_result
  ),
  'The round break receives a deadline'
);

select extensions.ok(
  (
    select
      current_team_id is null
      and current_participant_id is null
      and current_turn_id is null
      and turn_deadline is null
      and round_break_deadline is not null
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  ),
  'Active turn fields are cleared during the round break'
);

select extensions.is(
  (
    select end_reason
    from public.game_turns
    where id = (select id from test_turn)
  ),
  'round_complete',
  'The completed turn records round_complete'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_word_guesses
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 1
  ),
  2,
  'Both correct guesses are recorded exactly once'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_words
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 1
      and status = 'guessed'
  ),
  2,
  'Both words are marked as guessed'
);

select * from extensions.finish();

rollback;
