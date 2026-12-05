
create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(23);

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
  'process-turn-timeout-test@example.com',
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
  'TO1001',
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
    'dddddddd-dddd-4ddd-8ddd-dddddddddd01',
    'Bicycle',
    'bicycle'
  ),
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee03',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd03',
    'Mountain',
    'mountain'
  ),
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee04',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd03',
    'Guitar',
    'guitar'
  );

-- Initialize gameplay through the existing phase trigger.
update public.games
set phase = 'team_setup'
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

create temporary table test_turn (
  id uuid not null,
  team_id uuid not null,
  round_player_id uuid not null,
  current_word_id uuid not null
) on commit drop;

insert into test_turn
select
  g.current_turn_id,
  g.current_team_id,
  t.round_player_id,
  w.id
from public.games as g
join public.game_turns as t
  on t.id = g.current_turn_id
join public.game_round_words as w
  on w.game_id = g.id
 and w.round_number = g.current_round
 and w.status = 'current'
where g.id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

select extensions.ok(
  pg_catalog.has_function_privilege(
    'service_role',
    'public.process_turn_timeout(uuid,uuid)',
    'EXECUTE'
  ),
  'Service role can execute process_turn_timeout'
);

select extensions.ok(
  not pg_catalog.has_function_privilege(
    'anon',
    'public.process_turn_timeout(uuid,uuid)',
    'EXECUTE'
  ),
  'Anonymous users cannot execute process_turn_timeout'
);

select extensions.ok(
  not pg_catalog.has_function_privilege(
    'authenticated',
    'public.process_turn_timeout(uuid,uuid)',
    'EXECUTE'
  ),
  'Authenticated users cannot execute process_turn_timeout'
);


-- ------------------------------------------------------------
-- Input and expiration validation
-- ------------------------------------------------------------

select extensions.throws_ok(
  $$
    select *
    from public.process_turn_timeout(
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
    from public.process_turn_timeout(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  'P0001',
  'CONFLICT',
  'A stale turn ID is rejected'
);

select extensions.throws_ok(
  $$
    select *
    from public.process_turn_timeout(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      (select id from test_turn)
    );
  $$,
  'P0001',
  'TURN_NOT_EXPIRED',
  'An unexpired turn cannot time out'
);


-- ------------------------------------------------------------
-- First timeout
-- ------------------------------------------------------------

-- Move both timestamps into the past while preserving
-- the deadline > started_at constraint.
update public.game_turns
set
  started_at = pg_catalog.clock_timestamp() - interval '2 seconds',
  deadline = pg_catalog.clock_timestamp() - interval '1 second'
where id = (select id from test_turn);

-- Keep the game deadline synchronized with the turn.
update public.games
set turn_deadline = (
  select deadline
  from public.game_turns
  where id = (select id from test_turn)
)
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

create temporary table first_timeout_result
on commit drop
as
select *
from public.process_turn_timeout(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  (select id from test_turn)
);

select extensions.is(
  (select team_id from first_timeout_result),
  (
    select case
      when team_id = 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'
        then 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2'::uuid
      else 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid
    end
    from test_turn
  ),
  'The first timeout switches to the opposing team'
);

select extensions.ok(
  (
    select turn_id is distinct from (select id from test_turn)
    from first_timeout_result
  ),
  'A new turn is created'
);

select extensions.is(
  (select turn_number from first_timeout_result),
  2,
  'The next turn number increments'
);

select extensions.is(
  (
    select end_reason
    from public.game_turns
    where id = (select id from test_turn)
  ),
  'timeout',
  'The expired turn records timeout as its end reason'
);

select extensions.ok(
  (
    select
      status in ('available', 'current')
      and guessed_at is null
    from public.game_round_words
    where id = (select current_word_id from test_turn)
  ),
  'The timed-out word returns to the unguessed word pool'
);

select extensions.ok(
  (select current_word_id is not null from first_timeout_result),
  'A new current word is selected'
);

select extensions.is(
  (
    select coalesce(sum(score), 0)::integer
    from public.game_round_scores
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 1
  ),
  0,
  'A timeout awards no points'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  ),
  'in_progress',
  'A timeout does not end the round'
);

select extensions.is(
  (select remaining_words from first_timeout_result),
  3,
  'Three words remain available after selecting the next current word'
);

select extensions.ok(
  (
    select
      current_team_id = (select team_id from first_timeout_result)
      and current_turn_id = (select turn_id from first_timeout_result)
      and turn_deadline = (select turn_deadline from first_timeout_result)
      and current_participant_id = (
        select participant_id from first_timeout_result
      )
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
  ),
  'The game state matches the newly created turn'
);

select extensions.ok(
  (
    select
      turn_deadline > pg_catalog.clock_timestamp()
      and turn_deadline <= pg_catalog.clock_timestamp() + interval '60 seconds'
    from first_timeout_result
  ),
  'The new turn receives a fresh 60-second deadline'
);


-- ------------------------------------------------------------
-- Second timeout: switch back and advance Team 1 rotation
-- ------------------------------------------------------------

update public.game_turns
set
  started_at = pg_catalog.clock_timestamp() - interval '2 seconds',
  deadline = pg_catalog.clock_timestamp() - interval '1 second'
where id = (select turn_id from first_timeout_result);

update public.games
set turn_deadline = (
  select deadline
  from public.game_turns
  where id = (select turn_id from first_timeout_result)
)
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

create temporary table second_timeout_result
on commit drop
as
select *
from public.process_turn_timeout(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  (select turn_id from first_timeout_result)
);

select extensions.is(
  (select team_id from second_timeout_result),
  (select team_id from test_turn),
  'The second timeout switches back to the original team'
);

select extensions.is(
  (select round_player_id from second_timeout_result),
  (
    select next_player.id
    from public.game_round_players as current_player
    join public.game_round_players as next_player
      on next_player.game_id = current_player.game_id
     and next_player.round_number = current_player.round_number
     and next_player.team_id = current_player.team_id
    where current_player.id = (select round_player_id from test_turn)
    order by
      case
        when next_player.position > current_player.position then 0
        else 1
      end,
      next_player.position
    limit 1
  ),
  'The original team advances to its next player'
);


-- ------------------------------------------------------------
-- Third timeout: alternate again and advance Team 2 rotation
-- ------------------------------------------------------------

update public.game_turns
set
  started_at = pg_catalog.clock_timestamp() - interval '2 seconds',
  deadline = pg_catalog.clock_timestamp() - interval '1 second'
where id = (select turn_id from second_timeout_result);

update public.games
set turn_deadline = (
  select deadline
  from public.game_turns
  where id = (select turn_id from second_timeout_result)
)
where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

create temporary table third_timeout_result
on commit drop
as
select *
from public.process_turn_timeout(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  (select turn_id from second_timeout_result)
);

select extensions.is(
  (select team_id from third_timeout_result),
  (select team_id from first_timeout_result),
  'The third timeout switches back to the opposing team'
);

select extensions.is(
  (select round_player_id from third_timeout_result),
  (
    select next_player.id
    from public.game_round_players as current_player
    join public.game_round_players as next_player
      on next_player.game_id = current_player.game_id
     and next_player.round_number = current_player.round_number
     and next_player.team_id = current_player.team_id
    where current_player.id = (
      select round_player_id from first_timeout_result
    )
    order by
      case
        when next_player.position > current_player.position then 0
        else 1
      end,
      next_player.position
    limit 1
  ),
  'The opposing team advances its own player rotation independently'
);


-- ------------------------------------------------------------
-- Final state
-- ------------------------------------------------------------

select extensions.is(
  (
    select count(*)::integer
    from public.game_turns
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 1
  ),
  4,
  'The initial turn and three timeout turns are recorded'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_words
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
      and round_number = 1
      and status = 'guessed'
  ),
  0,
  'No words are marked guessed after timeouts alone'
);

select * from extensions.finish();

rollback;
