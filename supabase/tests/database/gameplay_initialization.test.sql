create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(15);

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
  'gameplay-initialization-test@example.com',
  '{}'::jsonb,
  '{}'::jsonb
);

-- Six-v-Six game.
insert into public.games (
  id, host_id, join_code, mode, phase
)
values (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'GI1001',
  'six_v_six',
  'word_submission'
);

insert into public.teams (id, game_id, name)
values
  (
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
    'Team 1'
  ),
  (
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
    'Team 2'
  );

insert into public.participants (
  id, game_id, team_id, display_name,
  session_token_hash, disconnected_at
)
values
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd01',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
    'Disconnected One',
    repeat('a', 64),
    now()
  ),
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd02',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
    'Player Two',
    repeat('b', 64),
    null
  );

insert into public.game_words (
  id, game_id, participant_id, word, normalized_word
)
values
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee01',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd01',
    'Elephant',
    'elephant'
  ),
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee02',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd02',
    'Bicycle',
    'bicycle'
  );

insert into auth.users (
  id, aud, role, email,
  raw_app_meta_data, raw_user_meta_data
)
values (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab',
  'authenticated',
  'authenticated',
  'gameplay-initialization-hot-seat-test@example.com',
  '{}'::jsonb,
  '{}'::jsonb
);

insert into public.profiles (id)
values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab')
on conflict (id) do nothing;

-- Hot Seat game.
insert into public.games (
  id, host_id, join_code, mode, phase
)
values (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab',
  'GI1002',
  'hot_seat',
  'word_submission'
);

insert into public.teams (id, game_id, name)
values
  (
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc3',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    'Team 1'
  ),
  (
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc4',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    'Team 2'
  );

insert into public.participants (
  id, game_id, team_id, display_name,
  session_token_hash, disconnected_at
)
values
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd03',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    null,
    'Device One',
    repeat('c', 64),
    now()
  ),
  (
    'dddddddd-dddd-4ddd-8ddd-dddddddddd04',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    null,
    'Device Two',
    repeat('d', 64),
    null
  );

insert into public.hot_seat_team_devices (
  game_id, team_id, participant_id
)
values
  (
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc3',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd03'
  ),
  (
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc4',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd04'
  );

insert into public.hot_seat_team_members (
  id, game_id, team_id, display_name, sort_order
)
values
  (
    '99999999-9999-4999-8999-999999999901',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc3',
    'Roster One',
    0
  ),
  (
    '99999999-9999-4999-8999-999999999902',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    'cccccccc-cccc-4ccc-8ccc-ccccccccccc4',
    'Roster Two',
    0
  );

insert into public.game_words (
  id, game_id, participant_id,
  hot_seat_team_member_id, word, normalized_word
)
values
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee03',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd03',
    '99999999-9999-4999-8999-999999999901',
    'Rocket',
    'rocket'
  ),
  (
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee04',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    'dddddddd-dddd-4ddd-8ddd-dddddddddd04',
    '99999999-9999-4999-8999-999999999902',
    'Castle',
    'castle'
  );


-- ------------------------------------------------------------
-- Six-v-Six initialization
-- ------------------------------------------------------------

select extensions.lives_ok(
  $$
    update public.games
    set phase = 'team_setup'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1';
  $$,
  'Six-v-Six initializes when word submission completes'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
  ),
  'in_progress',
  'Six-v-Six enters gameplay immediately'
);

select extensions.is(
  (
    select current_round::integer
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
  ),
  1,
  'Six-v-Six starts on Round 1'
);

select extensions.ok(
  (
    select current_team_id in (
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc1'::uuid,
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc2'::uuid
    )
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
  ),
  'Round 1 randomly selects one of the two teams to start'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_players
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
      and round_number = 1
  ),
  2,
  'Six-v-Six includes disconnected non-removed players in rotation'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_words
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
      and round_number = 1
  ),
  2,
  'Six-v-Six initializes the complete shared word pool'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_scores
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
      and round_number = 1
  ),
  2,
  'Six-v-Six initializes both team scores'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_turns
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
      and round_number = 1
      and ended_at is null
  ),
  1,
  'Six-v-Six creates exactly one initial active turn'
);

select extensions.is(
  (
    select current_turn_id
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
  ),
  (
    select id
    from public.game_turns
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'
      and ended_at is null
  ),
  'Six-v-Six stores the initial turn reference on the game'
);


-- ------------------------------------------------------------
-- Hot Seat initialization
-- ------------------------------------------------------------

select extensions.lives_ok(
  $$
    update public.games
    set phase = 'team_setup'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2';
  $$,
  'Hot Seat initializes when word submission completes'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
  ),
  'in_progress',
  'Hot Seat enters gameplay immediately'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_players
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
      and round_number = 1
      and hot_seat_team_member_id is not null
      and participant_id is null
  ),
  2,
  'Hot Seat rotation contains roster members, not device holders'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_words
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
      and round_number = 1
  ),
  2,
  'Hot Seat initializes the shared word pool'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_round_scores
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
      and round_number = 1
  ),
  2,
  'Hot Seat initializes both team scores'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_turns
    where game_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
      and round_number = 1
      and ended_at is null
  ),
  1,
  'Hot Seat creates exactly one initial active turn'
);

select * from extensions.finish();

rollback;
