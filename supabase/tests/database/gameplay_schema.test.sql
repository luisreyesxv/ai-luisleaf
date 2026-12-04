
create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(15);

-- ------------------------------------------------------------
-- Test fixtures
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
  'gameplay-schema-test@example.com',
  '{}'::jsonb,
  '{}'::jsonb
);

insert into public.games (
  id, host_id, join_code, mode
)
values (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'GP1001',
  'six_v_six'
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
  id, game_id, team_id, display_name, session_token_hash
)
values
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
    'Player One',
    repeat('a', 64)
  ),
  (
    'dddddddd-dddd-4ddd-8ddd-ddddddddddde',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
    'Player Two',
    repeat('b', 64)
  );

insert into public.game_words (
  id, game_id, participant_id, word, normalized_word
)
values
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
    'Elephant',
    'elephant'
  ),
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee2',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
    'Bicycle',
    'bicycle'
  );


-- ------------------------------------------------------------
-- Table existence
-- ------------------------------------------------------------

select extensions.has_table(
  'public', 'game_round_players',
  'Round player order table exists'
);

select extensions.has_table(
  'public', 'game_round_words',
  'Round word state table exists'
);

select extensions.has_table(
  'public', 'game_turns',
  'Turn history table exists'
);

select extensions.has_table(
  'public', 'game_word_guesses',
  'Correct guess table exists'
);

select extensions.has_table(
  'public', 'game_round_scores',
  'Round scores table exists'
);


-- ------------------------------------------------------------
-- Round player order
-- ------------------------------------------------------------

select extensions.lives_ok(
  $$
    insert into public.game_round_players (
      id, game_id, round_number, team_id, position, participant_id
    )
    values (
      'ffffffff-ffff-4fff-8fff-ffffffffffff',
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
      1,
      'dddddddd-dddd-4ddd-8ddd-dddddddddddd'
    );
  $$,
  'A participant can be added to their team rotation'
);

select extensions.throws_ok(
  $$
    insert into public.game_round_players (
      game_id, round_number, team_id, position,
      participant_id, hot_seat_team_member_id
    )
    values (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
      2,
      'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
      '99999999-9999-4999-8999-999999999999'
    );
  $$,
  '23514',
  null,
  'A round player cannot reference both identity types'
);

select extensions.throws_ok(
  $$
    insert into public.game_round_players (
      game_id, round_number, team_id, position, participant_id
    )
    values (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
      1,
      'dddddddd-dddd-4ddd-8ddd-ddddddddddde'
    );
  $$,
  '23503',
  null,
  'A participant cannot be assigned to another team rotation'
);


-- ------------------------------------------------------------
-- Round words
-- ------------------------------------------------------------

select extensions.lives_ok(
  $$
    insert into public.game_round_words (
      game_id, round_number, word_id, status, selected_at
    )
    values (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1',
      'current',
      now()
    );
  $$,
  'A submitted word can become the current word'
);

select extensions.throws_ok(
  $$
    insert into public.game_round_words (
      game_id, round_number, word_id, status, selected_at
    )
    values (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee2',
      'current',
      now()
    );
  $$,
  '23505',
  null,
  'A game cannot have two current words'
);


-- ------------------------------------------------------------
-- Turns
-- ------------------------------------------------------------

select extensions.lives_ok(
  $$
    insert into public.game_turns (
      id, game_id, round_number, team_id,
      round_player_id, turn_number, deadline
    )
    values (
      '11111111-1111-4111-8111-111111111111',
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
      'ffffffff-ffff-4fff-8fff-ffffffffffff',
      1,
      now() + interval '60 seconds'
    );
  $$,
  'A turn can be created for a player in the correct rotation'
);

select extensions.throws_ok(
  $$
    insert into public.game_turns (
      game_id, round_number, team_id,
      round_player_id, turn_number, deadline
    )
    values (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
      'ffffffff-ffff-4fff-8fff-ffffffffffff',
      2,
      now() + interval '60 seconds'
    );
  $$,
  '23505',
  null,
  'A game cannot have two active turns'
);


-- ------------------------------------------------------------
-- Correct guesses and scoring
-- ------------------------------------------------------------

select extensions.lives_ok(
  $$
    insert into public.game_word_guesses (
      game_id, round_number, word_id, turn_id
    )
    values (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1',
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  'A correct guess can be recorded against its turn'
);

select extensions.throws_ok(
  $$
    insert into public.game_word_guesses (
      game_id, round_number, word_id, turn_id
    )
    values (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1',
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  '23505',
  null,
  'A word cannot score twice in the same round'
);

select extensions.lives_ok(
  $$
    insert into public.game_round_scores (
      game_id, round_number, team_id, score
    )
    values (
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      1,
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
      1
    );
  $$,
  'A team round score can be stored'
);

select * from extensions.finish();

rollback;
