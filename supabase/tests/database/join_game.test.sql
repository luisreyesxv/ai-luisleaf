
create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(18);


-- ============================================================
-- Standard Six vs Six admission
-- ============================================================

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
  'join-game-test@example.com',
  '{}'::jsonb,
  '{}'::jsonb
);

insert into public.games (id, host_id, join_code, mode)
values (
  '11111111-1111-4111-8111-111111111111',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'JG1234',
  'six_v_six'
);

select extensions.lives_ok(
  $$
    select *
    from public.join_game(
      'jg1234',
      'Ada Lovelace',
      repeat('a', 64)
    );
  $$,
  'A Six vs Six guest can join using a case-insensitive join code'
);

select extensions.is(
  (
    select count(*)::integer
    from public.participants
    where game_id = '11111111-1111-4111-8111-111111111111'
  ),
  1,
  'Successful Six vs Six admission creates one participant'
);

select extensions.throws_ok(
  $$
    select *
    from public.join_game(
      'NO9999',
      'Grace Hopper',
      repeat('b', 64)
    );
  $$,
  'P0001',
  'Game is unavailable for joining.',
  'Unknown join codes are rejected'
);

update public.games
set phase = 'word_submission'
where id = '11111111-1111-4111-8111-111111111111';

select extensions.ok(
  (
    select joining_closed_at is not null
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'Leaving the lobby records permanent admission closure'
);

select extensions.throws_ok(
  $$
    select *
    from public.join_game(
      'JG1234',
      'Grace Hopper',
      repeat('c', 64)
    );
  $$,
  'P0001',
  'Game is unavailable for joining.',
  'Guests cannot join after the game leaves the lobby'
);

select extensions.is(
  (
    select count(*)::integer
    from public.participants
    where game_id = '11111111-1111-4111-8111-111111111111'
  ),
  1,
  'Rejected admission does not create another participant'
);


-- ============================================================
-- Hot Seat automatic device assignment
-- ============================================================

insert into auth.users (
  id,
  aud,
  role,
  email,
  raw_app_meta_data,
  raw_user_meta_data
)
values (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'authenticated',
  'authenticated',
  'hot-seat-join-game-test@example.com',
  '{}'::jsonb,
  '{}'::jsonb
);

insert into public.games (id, host_id, join_code, mode)
values (
  '22222222-2222-4222-8222-222222222222',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'HS1234',
  'hot_seat'
);

insert into public.teams (id, game_id, name)
values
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

-- First player automatically receives Team 1.
select extensions.lives_ok(
  $$
    select *
    from public.join_game(
      'HS1234',
      'First Player',
      repeat('d', 64)
    );
  $$,
  'The first Hot Seat player can join'
);

-- Second player automatically receives Team 2.
select extensions.lives_ok(
  $$
    select *
    from public.join_game(
      'HS1234',
      'Second Player',
      repeat('e', 64)
    );
  $$,
  'The second Hot Seat player can join'
);

select extensions.is(
  (
    select t.name
    from public.hot_seat_team_devices as d
    inner join public.teams as t
      on t.game_id = d.game_id
      and t.id = d.team_id
    inner join public.participants as p
      on p.game_id = d.game_id
      and p.id = d.participant_id
    where d.game_id = '22222222-2222-4222-8222-222222222222'
      and p.session_token_hash = repeat('d', 64)
  ),
  'Team 1',
  'The first Hot Seat player receives Team 1'
);

select extensions.is(
  (
    select t.name
    from public.hot_seat_team_devices as d
    inner join public.teams as t
      on t.game_id = d.game_id
      and t.id = d.team_id
    inner join public.participants as p
      on p.game_id = d.game_id
      and p.id = d.participant_id
    where d.game_id = '22222222-2222-4222-8222-222222222222'
      and p.session_token_hash = repeat('e', 64)
  ),
  'Team 2',
  'The second Hot Seat player receives Team 2'
);

select extensions.is(
  (
    select count(*)::integer
    from public.hot_seat_team_devices
    where game_id = '22222222-2222-4222-8222-222222222222'
  ),
  2,
  'The first two players reserve exactly two team devices'
);


-- ============================================================
-- Hot Seat: Reject a third player while both devices are held
-- ============================================================

select extensions.throws_ok(
  $$
    select *
    from public.join_game(
      'HS1234',
      'Third Player',
      repeat('f', 64)
    );
  $$,
  'P0001',
  'Game is unavailable for joining.',
  'A third Hot Seat player cannot join while both devices are reserved'
);

select extensions.is(
  (
    select count(*)::integer
    from public.participants
    where game_id = '22222222-2222-4222-8222-222222222222'
  ),
  2,
  'Rejected third admission does not create a participant'
);


-- ============================================================
-- Hot Seat: Host removal releases a device for the next player
-- ============================================================

select extensions.is(
  public.remove_participant(
    '22222222-2222-4222-8222-222222222222',
    (
      select id
      from public.participants
      where game_id = '22222222-2222-4222-8222-222222222222'
        and session_token_hash = repeat('d', 64)
    )
  ),
  true,
  'The first Hot Seat device holder can be permanently removed'
);

select extensions.is(
  (
    select count(*)::integer
    from public.hot_seat_team_devices
    where game_id = '22222222-2222-4222-8222-222222222222'
  ),
  1,
  'Host removal releases the removed player device reservation'
);

-- The next player should receive the freed Team 1 device.
select extensions.lives_ok(
  $$
    select *
    from public.join_game(
      'HS1234',
      'New Player',
      repeat('1', 64)
    );
  $$,
  'A replacement player can join after a device is released'
);

select extensions.is(
  (
    select t.name
    from public.hot_seat_team_devices as d
    inner join public.teams as t
      on t.game_id = d.game_id
      and t.id = d.team_id
    inner join public.participants as p
      on p.game_id = d.game_id
      and p.id = d.participant_id
    where d.game_id = '22222222-2222-4222-8222-222222222222'
      and p.session_token_hash = repeat('1', 64)
  ),
  'Team 1',
  'The replacement player receives the released Team 1 device'
);

select extensions.is(
  (
    select t.name
    from public.hot_seat_team_devices as d
    inner join public.teams as t
      on t.game_id = d.game_id
      and t.id = d.team_id
    inner join public.participants as p
      on p.game_id = d.game_id
      and p.id = d.participant_id
    where d.game_id = '22222222-2222-4222-8222-222222222222'
      and p.session_token_hash = repeat('e', 64)
  ),
  'Team 2',
  'The original Team 2 device reservation remains intact'
);

select * from extensions.finish();

rollback;
