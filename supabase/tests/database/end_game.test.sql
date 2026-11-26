begin;

create extension if not exists pgtap with schema extensions;

select plan(8);

select is(
  has_function_privilege('anon', 'public.end_game(uuid)', 'EXECUTE'),
  false,
  'anon cannot execute end_game'
);

select is(
  has_function_privilege('authenticated', 'public.end_game(uuid)', 'EXECUTE'),
  true,
  'authenticated can execute end_game'
);

insert into auth.users (
  id, aud, role, email, encrypted_password,
  email_confirmed_at, created_at, updated_at
)
values
(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'authenticated', 'authenticated', 'end-host-a@example.com',
  '', now(), now(), now()
),
(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'authenticated', 'authenticated', 'end-host-b@example.com',
  '', now(), now(), now()
);

insert into public.games (
  id, host_id, join_code, mode, status, phase
)
values
(
  '11111111-1111-4111-8111-111111111111',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'EG1234', 'six_v_six', 'active', 'lobby'
),
(
  '22222222-2222-4222-8222-222222222222',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'EG5678', 'six_v_six', 'active', 'lobby'
);

set local role authenticated;

select set_config('request.jwt.claim.sub', '', true);

select throws_ok(
  $$ select * from public.end_game('11111111-1111-4111-8111-111111111111') $$,
  'P0001',
  'UNAUTHORIZED',
  'unauthenticated caller cannot end a game'
);

select set_config(
  'request.jwt.claim.sub',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  true
);

select throws_ok(
  $$ select * from public.end_game('22222222-2222-4222-8222-222222222222') $$,
  'P0001',
  'UNAUTHORIZED',
  'host cannot end another host game'
);

select lives_ok(
  $$ select * from public.end_game('11111111-1111-4111-8111-111111111111') $$,
  'host can end their own active game'
);

select is(
  (
    select status
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'ended',
  'game status becomes ended'
);

select ok(
  (
    select phase = 'cancelled' and closed_at is not null
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'ended game has cancelled phase and closed_at'
);

select throws_ok(
  $$ select * from public.end_game('11111111-1111-4111-8111-111111111111') $$,
  'P0001',
  'CONFLICT',
  'ending an already ended game is rejected'
);

select * from extensions.finish();

rollback;
