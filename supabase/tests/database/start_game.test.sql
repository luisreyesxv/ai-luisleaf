
create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(19);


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
values
(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'authenticated',
  'authenticated',
  'start-game-host-a@example.com',
  '{}'::jsonb,
  '{}'::jsonb
),
(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'authenticated',
  'authenticated',
  'start-game-host-b@example.com',
  '{}'::jsonb,
  '{}'::jsonb
);

insert into public.games (
  id,
  host_id,
  join_code,
  mode
)
values
(
  '11111111-1111-4111-8111-111111111111',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'SG1234',
  'six_v_six'
),
(
  '22222222-2222-4222-8222-222222222222',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'SG5678',
  'hot_seat'
);

insert into public.teams (
  id,
  game_id,
  name
)
values
(
  '41111111-1111-4111-8111-111111111111',
  '11111111-1111-4111-8111-111111111111',
  'Team 1'
),
(
  '41111111-1111-4111-8111-111111111112',
  '11111111-1111-4111-8111-111111111111',
  'Team 2'
),
(
  '42222222-2222-4222-8222-222222222221',
  '22222222-2222-4222-8222-222222222222',
  'Team 1'
),
(
  '42222222-2222-4222-8222-222222222222',
  '22222222-2222-4222-8222-222222222222',
  'Team 2'
);


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

select extensions.ok(
  not has_function_privilege(
    'anon',
    'public.start_game(uuid)',
    'EXECUTE'
  ),
  'Anonymous users cannot execute start_game'
);

select extensions.ok(
  has_function_privilege(
    'authenticated',
    'public.start_game(uuid)',
    'EXECUTE'
  ),
  'Authenticated users can execute start_game'
);


-- ------------------------------------------------------------
-- Authentication and ownership
-- ------------------------------------------------------------

set local role authenticated;

select set_config('request.jwt.claim.sub', '', true);

select extensions.throws_ok(
  $$
    select * from public.start_game(
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  'P0001',
  'UNAUTHORIZED',
  'Unauthenticated callers cannot start a game'
);

select set_config(
  'request.jwt.claim.sub',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  true
);

select extensions.throws_ok(
  $$
    select * from public.start_game(
      '22222222-2222-4222-8222-222222222222'
    );
  $$,
  'P0001',
  'UNAUTHORIZED',
  'A host cannot start another host’s game'
);


-- ------------------------------------------------------------
-- Six vs Six: Player requirement
-- ------------------------------------------------------------

select extensions.throws_ok(
  $$
    select * from public.start_game(
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  'P0001',
  'INSUFFICIENT_PLAYERS',
  'A host cannot start a game without guests'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'lobby',
  'A game remains in the lobby when the player requirement is not met'
);


-- ------------------------------------------------------------
-- Six vs Six: Successful start
-- ------------------------------------------------------------

reset role;

insert into public.participants (
  id,
  game_id,
  display_name,
  session_token_hash,
  team_id
)
values
(
  '33333333-3333-4333-8333-333333333333',
  '11111111-1111-4111-8111-111111111111',
  'Ada Lovelace',
  repeat('a', 64),
  '41111111-1111-4111-8111-111111111111'
),
(
  '33333333-3333-4333-8333-333333333334',
  '11111111-1111-4111-8111-111111111111',
  'Grace Hopper',
  repeat('b', 64),
  '41111111-1111-4111-8111-111111111112'
);

set local role authenticated;

select extensions.lives_ok(
  $$
    select * from public.start_game(
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  'A host can start a game with players assigned to both teams'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'word_submission',
  'Starting a Six vs Six game moves it into word submission'
);

select extensions.ok(
  (
    select joining_closed_at is not null
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'Starting a Six vs Six game permanently closes guest admission'
);


-- ------------------------------------------------------------
-- Six vs Six: Admission and repeat-start protection
-- ------------------------------------------------------------

reset role;

select extensions.throws_ok(
  $$
    select * from public.join_game(
      'SG1234',
      'Grace Hopper',
      repeat('b', 64)
    );
  $$,
  'P0001',
  'Game is unavailable for joining.',
  'New guests cannot join after the game starts'
);

set local role authenticated;

select extensions.throws_ok(
  $$
    select * from public.start_game(
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  'P0001',
  'CONFLICT',
  'A game cannot be started a second time'
);


-- ------------------------------------------------------------
-- Hot Seat: Guest fixtures
-- ------------------------------------------------------------

reset role;

insert into public.participants (
  id,
  game_id,
  display_name,
  session_token_hash,
  team_id
)
values
(
  '53333333-3333-4333-8333-333333333331',
  '22222222-2222-4222-8222-222222222222',
  'Team One Device',
  repeat('c', 64),
  '42222222-2222-4222-8222-222222222221'
),
(
  '53333333-3333-4333-8333-333333333332',
  '22222222-2222-4222-8222-222222222222',
  'Team Two Device',
  repeat('d', 64),
  '42222222-2222-4222-8222-222222222222'
);


-- ------------------------------------------------------------
-- Hot Seat: Both devices are required
-- ------------------------------------------------------------

set local role authenticated;

select set_config(
  'request.jwt.claim.sub',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  true
);

select extensions.throws_ok(
  $$
    select * from public.start_game(
      '22222222-2222-4222-8222-222222222222'
    );
  $$,
  'P0001',
  'HOT_SEAT_DEVICES_REQUIRED',
  'A Hot Seat game cannot start without both team devices'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = '22222222-2222-4222-8222-222222222222'
  ),
  'lobby',
  'A Hot Seat game remains in the lobby when devices are missing'
);


-- ------------------------------------------------------------
-- Hot Seat: One device is insufficient
-- ------------------------------------------------------------

reset role;

insert into public.hot_seat_team_devices (
  game_id,
  team_id,
  participant_id
)
values (
  '22222222-2222-4222-8222-222222222222',
  '42222222-2222-4222-8222-222222222221',
  '53333333-3333-4333-8333-333333333331'
);

set local role authenticated;

select extensions.throws_ok(
  $$
    select * from public.start_game(
      '22222222-2222-4222-8222-222222222222'
    );
  $$,
  'P0001',
  'HOT_SEAT_DEVICES_REQUIRED',
  'A Hot Seat game cannot start with only one team device'
);


-- ------------------------------------------------------------
-- Hot Seat: Both devices but missing rosters
-- ------------------------------------------------------------

reset role;

insert into public.hot_seat_team_devices (
  game_id,
  team_id,
  participant_id
)
values (
  '22222222-2222-4222-8222-222222222222',
  '42222222-2222-4222-8222-222222222222',
  '53333333-3333-4333-8333-333333333332'
);

set local role authenticated;

select extensions.throws_ok(
  $$
    select * from public.start_game(
      '22222222-2222-4222-8222-222222222222'
    );
  $$,
  'P0001',
  'HOT_SEAT_ROSTERS_REQUIRED',
  'A Hot Seat game cannot start without members on both team rosters'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = '22222222-2222-4222-8222-222222222222'
  ),
  'lobby',
  'A Hot Seat game remains in the lobby when rosters are missing'
);


-- ------------------------------------------------------------
-- Hot Seat: Complete team setup
-- ------------------------------------------------------------

reset role;

insert into public.hot_seat_team_members (
  game_id,
  team_id,
  display_name,
  sort_order
)
values
(
  '22222222-2222-4222-8222-222222222222',
  '42222222-2222-4222-8222-222222222221',
  'Ada Lovelace',
  0
),
(
  '22222222-2222-4222-8222-222222222222',
  '42222222-2222-4222-8222-222222222222',
  'Grace Hopper',
  0
);

set local role authenticated;

select extensions.lives_ok(
  $$
    select * from public.start_game(
      '22222222-2222-4222-8222-222222222222'
    );
  $$,
  'A Hot Seat game can start with both devices and both rosters configured'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = '22222222-2222-4222-8222-222222222222'
  ),
  'word_submission',
  'Starting a Hot Seat game moves it into word submission'
);

select extensions.ok(
  (
    select joining_closed_at is not null
    from public.games
    where id = '22222222-2222-4222-8222-222222222222'
  ),
  'Starting a Hot Seat game permanently closes guest admission'
);


select * from extensions.finish();

rollback;
