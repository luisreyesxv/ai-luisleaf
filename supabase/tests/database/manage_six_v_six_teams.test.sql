create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(20);

-- ------------------------------------------------------------
-- Fixtures
-- ------------------------------------------------------------

insert into auth.users (
  id, aud, role, email, raw_app_meta_data, raw_user_meta_data
)
values
(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'authenticated', 'authenticated',
  'team-management-host-a@example.com', '{}'::jsonb, '{}'::jsonb
),
(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'authenticated', 'authenticated',
  'team-management-host-b@example.com', '{}'::jsonb, '{}'::jsonb
);

insert into public.games (id, host_id, join_code, mode)
values
(
  '11111111-1111-4111-8111-111111111111',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'TM1234', 'six_v_six'
),
(
  '22222222-2222-4222-8222-222222222222',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'TM5678', 'hot_seat'
);

insert into public.teams (id, game_id, name)
values
(
  '41111111-1111-4111-8111-111111111111',
  '11111111-1111-4111-8111-111111111111', 'Team 1'
),
(
  '41111111-1111-4111-8111-111111111112',
  '11111111-1111-4111-8111-111111111111', 'Team 2'
),
(
  '42222222-2222-4222-8222-222222222221',
  '22222222-2222-4222-8222-222222222222', 'Team 1'
),
(
  '42222222-2222-4222-8222-222222222222',
  '22222222-2222-4222-8222-222222222222', 'Team 2'
);

insert into public.participants (
  id, game_id, display_name, session_token_hash, disconnected_at
)
values
(
  '33333333-3333-4333-8333-333333333331',
  '11111111-1111-4111-8111-111111111111',
  'Player 1', repeat('1', 64), null
),
(
  '33333333-3333-4333-8333-333333333332',
  '11111111-1111-4111-8111-111111111111',
  'Player 2', repeat('2', 64), null
),
(
  '33333333-3333-4333-8333-333333333333',
  '11111111-1111-4111-8111-111111111111',
  'Player 3', repeat('3', 64), null
),
(
  '33333333-3333-4333-8333-333333333334',
  '11111111-1111-4111-8111-111111111111',
  'Player 4', repeat('4', 64), now()
);

insert into public.participants (
  id, game_id, display_name, session_token_hash, removed_at
)
values (
  '33333333-3333-4333-8333-333333333335',
  '11111111-1111-4111-8111-111111111111',
  'Removed Player', null, now()
);

-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

select extensions.ok(
  not has_function_privilege(
    'anon',
    'public.manage_six_v_six_teams(uuid,text,uuid,uuid)',
    'EXECUTE'
  ),
  'Anonymous users cannot manage teams'
);

select extensions.ok(
  has_function_privilege(
    'authenticated',
    'public.manage_six_v_six_teams(uuid,text,uuid,uuid)',
    'EXECUTE'
  ),
  'Authenticated users can manage teams'
);

-- ------------------------------------------------------------
-- Authentication and ownership
-- ------------------------------------------------------------

set local role authenticated;

select set_config('request.jwt.claim.sub', '', true);

select extensions.throws_ok(
  $$ select public.manage_six_v_six_teams(
    '11111111-1111-4111-8111-111111111111', 'randomize'
  ); $$,
  'P0001', 'UNAUTHORIZED',
  'Unauthenticated callers cannot manage teams'
);

select set_config(
  'request.jwt.claim.sub',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  true
);

select extensions.throws_ok(
  $$ select public.manage_six_v_six_teams(
    '11111111-1111-4111-8111-111111111111', 'randomize'
  ); $$,
  'P0001', 'UNAUTHORIZED',
  'A host cannot manage another host’s teams'
);

select extensions.throws_ok(
  $$ select public.manage_six_v_six_teams(
    '22222222-2222-4222-8222-222222222222', 'randomize'
  ); $$,
  'P0001', 'INVALID_GAME_MODE',
  'Team management is unavailable in Hot Seat mode'
);

select set_config(
  'request.jwt.claim.sub',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  true
);

-- ------------------------------------------------------------
-- Randomize four players: 2 / 2
-- ------------------------------------------------------------

select extensions.is(
  public.manage_six_v_six_teams(
    '11111111-1111-4111-8111-111111111111', 'randomize'
  ),
  true,
  'The host can randomize four players'
);

reset role;

select extensions.is(
  (
    select count(*)
    from public.participants
    where game_id = '11111111-1111-4111-8111-111111111111'
      and removed_at is null
      and team_id = '41111111-1111-4111-8111-111111111111'
  ),
  2::bigint,
  'Four players are evenly split with two on Team 1'
);

select extensions.ok(
  (
    select team_id is not null
    from public.participants
    where id = '33333333-3333-4333-8333-333333333334'
  ),
  'Disconnected players are included in random assignment'
);

select extensions.ok(
  (
    select team_id is null
    from public.participants
    where id = '33333333-3333-4333-8333-333333333335'
  ),
  'Removed players are excluded from random assignment'
);

-- ------------------------------------------------------------
-- Manual assignment
-- ------------------------------------------------------------

select extensions.is(
  public.manage_six_v_six_teams(
    '11111111-1111-4111-8111-111111111111',
    'assign',
    '33333333-3333-4333-8333-333333333331',
    '41111111-1111-4111-8111-111111111112'
  ),
  true,
  'The host can manually move a player to the other team'
);

select extensions.is(
  (
    select team_id
    from public.participants
    where id = '33333333-3333-4333-8333-333333333331'
  ),
  '41111111-1111-4111-8111-111111111112'::uuid,
  'Manual team assignment is persisted'
);

-- ------------------------------------------------------------
-- Randomize five players: 3 / 2
-- ------------------------------------------------------------

insert into public.participants (
  id, game_id, display_name, session_token_hash
)
values (
  '33333333-3333-4333-8333-333333333336',
  '11111111-1111-4111-8111-111111111111',
  'Player 5', repeat('6', 64)
);

select extensions.is(
  public.manage_six_v_six_teams(
    '11111111-1111-4111-8111-111111111111', 'randomize'
  ),
  true,
  'The host can randomize five players'
);

select extensions.is(
  (
    select count(*)
    from public.participants
    where game_id = '11111111-1111-4111-8111-111111111111'
      and removed_at is null
      and team_id = '41111111-1111-4111-8111-111111111111'
  ),
  3::bigint,
  'Five players produce a three-player Team 1'
);

-- ------------------------------------------------------------
-- Randomize twelve players: 6 / 6
-- ------------------------------------------------------------

insert into public.participants (
  id, game_id, display_name, session_token_hash
)
select
  (
    '33333333-3333-4333-8333-' ||
    lpad((333333333337::bigint + n)::text, 12, '0')
  )::uuid,
  '11111111-1111-4111-8111-111111111111',
  'Player ' || n,
  repeat(md5(n::text), 2)
from generate_series(6, 12) as n;

select extensions.is(
  public.manage_six_v_six_teams(
    '11111111-1111-4111-8111-111111111111', 'randomize'
  ),
  true,
  'The host can randomize twelve players'
);

select extensions.is(
  (
    select count(*)
    from public.participants
    where game_id = '11111111-1111-4111-8111-111111111111'
      and removed_at is null
      and team_id = '41111111-1111-4111-8111-111111111111'
  ),
  6::bigint,
  'Twelve players produce six players on Team 1'
);

select extensions.is(
  (
    select count(*)
    from public.participants
    where game_id = '11111111-1111-4111-8111-111111111111'
      and removed_at is null
      and team_id = '41111111-1111-4111-8111-111111111112'
  ),
  6::bigint,
  'Twelve players produce six players on Team 2'
);

-- ------------------------------------------------------------
-- Capacity limits
-- ------------------------------------------------------------

insert into public.participants (
  id, game_id, display_name, session_token_hash
)
values (
  '33333333-3333-4333-8333-333333333350',
  '11111111-1111-4111-8111-111111111111',
  'Player 13', repeat('b', 64)
);

select extensions.throws_ok(
  $$ select public.manage_six_v_six_teams(
    '11111111-1111-4111-8111-111111111111', 'randomize'
  ); $$,
  'P0001', 'TEAM_CAPACITY_EXCEEDED',
  'Randomization rejects more than twelve active players'
);

select extensions.throws_ok(
  $$
    select public.manage_six_v_six_teams(
      '11111111-1111-4111-8111-111111111111',
      'assign',
      (
        select id
        from public.participants
        where game_id = '11111111-1111-4111-8111-111111111111'
          and team_id = '41111111-1111-4111-8111-111111111112'
          and removed_at is null
        limit 1
      ),
      '41111111-1111-4111-8111-111111111111'
    );
  $$,
  'P0001', 'TEAM_SIZE_EXCEEDED',
  'Manual assignment cannot exceed six players per team'
);

-- ------------------------------------------------------------
-- Start game and lock team editing
-- ------------------------------------------------------------

delete from public.participants
where id = '33333333-3333-4333-8333-333333333350';

select extensions.lives_ok(
  $$ select * from public.start_game(
    '11111111-1111-4111-8111-111111111111'
  ); $$,
  'The host can start after all twelve players are assigned'
);

set local role authenticated;

select extensions.throws_ok(
  $$ select public.manage_six_v_six_teams(
    '11111111-1111-4111-8111-111111111111', 'randomize'
  ); $$,
  'P0001', 'TEAM_EDITING_CLOSED',
  'Team assignments cannot be changed after the game starts'
);

reset role;

select * from extensions.finish();

rollback;