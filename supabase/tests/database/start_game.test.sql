create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(11);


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
-- Player requirement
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
-- Successful start
-- ------------------------------------------------------------

reset role;

insert into public.participants (
  id,
  game_id,
  display_name,
  session_token_hash
)
values (
  '33333333-3333-4333-8333-333333333333',
  '11111111-1111-4111-8111-111111111111',
  'Ada Lovelace',
  repeat('a', 64)
);

set local role authenticated;

select extensions.lives_ok(
  $$
    select * from public.start_game(
      '11111111-1111-4111-8111-111111111111'
    );
  $$,
  'A host can start a lobby containing at least one guest'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'word_submission',
  'Starting a game moves it into word submission'
);

select extensions.ok(
  (
    select joining_closed_at is not null
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'Starting a game permanently closes guest admission'
);


-- ------------------------------------------------------------
-- Admission and repeat-start protection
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


select * from extensions.finish();

rollback;
