
create extension if not exists pgtap with schema extensions;

begin;

select extensions.plan(30);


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
  'participant-activity-test@example.com',
  '{}'::jsonb,
  '{}'::jsonb
),
(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'authenticated',
  'authenticated',
  'participant-activity-test-2@example.com',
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
values
(
  '11111111-1111-4111-8111-111111111111',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  'PA1234',
  'six_v_six',
  'word_submission',
  '{"turn_duration_seconds": 60, "words_per_player": 2}'::jsonb
),
(
  '22222222-2222-4222-8222-222222222222',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'PA5678',
  'six_v_six',
  'team_setup',
  '{"turn_duration_seconds": 60, "words_per_player": 2}'::jsonb
);

insert into public.teams (
  id,
  game_id,
  name
)
values
(
  '66666666-6666-4666-8666-666666666661',
  '11111111-1111-4111-8111-111111111111',
  'Team 1'
),
(
  '66666666-6666-4666-8666-666666666662',
  '11111111-1111-4111-8111-111111111111',
  'Team 2'
);

insert into public.participants (
  id,
  game_id,
  team_id,
  display_name,
  session_token_hash,
  last_seen_at,
  disconnected_at
)
values
(
  '33333333-3333-4333-8333-333333333333',
  '11111111-1111-4111-8111-111111111111',
  '66666666-6666-4666-8666-666666666661',
  'Inactive Player',
  repeat('a', 64),
  now() - interval '181 seconds',
  null
),
(
  '44444444-4444-4444-8444-444444444444',
  '11111111-1111-4111-8111-111111111111',
  '66666666-6666-4666-8666-666666666661',
  'Active Player',
  repeat('b', 64),
  now(),
  null
),
(
  '77777777-7777-4777-8777-777777777777',
  '11111111-1111-4111-8111-111111111111',
  '66666666-6666-4666-8666-666666666662',
  'Team 2 Player',
  repeat('d', 64),
  now(),
  now()
),
(
  '55555555-5555-4555-8555-555555555555',
  '22222222-2222-4222-8222-222222222222',
  null,
  'Later Phase',
  repeat('c', 64),
  now(),
  null
);

insert into public.game_words (
  game_id,
  participant_id,
  word,
  normalized_word
)
values
(
  '11111111-1111-4111-8111-111111111111',
  '33333333-3333-4333-8333-333333333333',
  'Mountain',
  'mountain'
),
(
  '11111111-1111-4111-8111-111111111111',
  '44444444-4444-4444-8444-444444444444',
  'River',
  'river'
),
(
  '22222222-2222-4222-8222-222222222222',
  '55555555-5555-4555-8555-555555555555',
  'Forest',
  'forest'
);


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

select extensions.ok(
  not has_function_privilege(
    'anon',
    'public.remove_inactive_participants(uuid)',
    'EXECUTE'
  ),
  'Anonymous users cannot execute inactive participant cleanup'
);

select extensions.ok(
  not has_function_privilege(
    'anon',
    'public.heartbeat_participant(uuid,text)',
    'EXECUTE'
  ),
  'Anonymous users cannot execute participant heartbeats'
);

select extensions.ok(
  not has_function_privilege(
    'anon',
    'public.remove_participant(uuid,uuid)',
    'EXECUTE'
  ),
  'Anonymous users cannot execute participant removal'
);

select extensions.ok(
  has_function_privilege(
    'service_role',
    'public.heartbeat_participant(uuid,text)',
    'EXECUTE'
  ),
  'The service role can execute participant heartbeats'
);


-- ------------------------------------------------------------
-- Inactivity cleanup during word submission
-- ------------------------------------------------------------

select extensions.is(
  public.remove_inactive_participants(
    '11111111-1111-4111-8111-111111111111'
  ),
  1,
  'A participant inactive for more than 180 seconds is disconnected'
);

select extensions.ok(
  (
    select disconnected_at is not null
    from public.participants
    where id = '33333333-3333-4333-8333-333333333333'
  ),
  'Inactive participant receives a disconnection timestamp'
);

select extensions.is(
  (
    select removed_at
    from public.participants
    where id = '33333333-3333-4333-8333-333333333333'
  ),
  null,
  'Inactivity does not permanently remove the participant'
);

select extensions.is(
  (
    select session_token_hash
    from public.participants
    where id = '33333333-3333-4333-8333-333333333333'
  ),
  repeat('a', 64),
  'Inactivity preserves the participant session credentials'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_words
    where participant_id = '33333333-3333-4333-8333-333333333333'
  ),
  0,
  'Words are deleted when inactivity is detected during word submission'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_words
    where participant_id = '44444444-4444-4444-8444-444444444444'
  ),
  1,
  'Other participants’ submitted words are preserved'
);

select extensions.is(
  public.remove_inactive_participants(
    '11111111-1111-4111-8111-111111111111'
  ),
  0,
  'Already disconnected participants are not processed again'
);


-- ------------------------------------------------------------
-- Reconnection during word submission
-- ------------------------------------------------------------

select extensions.is(
  public.heartbeat_participant(
    '11111111-1111-4111-8111-111111111111',
    repeat('a', 64)
  ),
  true,
  'A disconnected participant can reconnect using their existing session'
);

select extensions.is(
  (
    select disconnected_at
    from public.participants
    where id = '33333333-3333-4333-8333-333333333333'
  ),
  null,
  'Reconnection clears the disconnection timestamp'
);

select extensions.is(
  (
    select session_token_hash
    from public.participants
    where id = '33333333-3333-4333-8333-333333333333'
  ),
  repeat('a', 64),
  'Reconnection preserves the original session credentials'
);


-- ------------------------------------------------------------
-- Host removal during word submission
-- ------------------------------------------------------------

select extensions.is(
  public.remove_participant(
    '11111111-1111-4111-8111-111111111111',
    '44444444-4444-4444-8444-444444444444'
  ),
  true,
  'The host can permanently remove a participant during word submission'
);

select extensions.ok(
  (
    select removed_at is not null
    from public.participants
    where id = '44444444-4444-4444-8444-444444444444'
  ),
  'Host removal records the removal timestamp'
);

select extensions.is(
  (
    select session_token_hash
    from public.participants
    where id = '44444444-4444-4444-8444-444444444444'
  ),
  null,
  'Host removal permanently revokes the participant session'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_words
    where participant_id = '44444444-4444-4444-8444-444444444444'
  ),
  0,
  'Host removal deletes the participant words during word submission'
);

select extensions.is(
  public.heartbeat_participant(
    '11111111-1111-4111-8111-111111111111',
    repeat('b', 64)
  ),
  false,
  'A host-removed participant cannot reconnect'
);


-- ------------------------------------------------------------
-- Reconnected participant can submit replacement words
-- ------------------------------------------------------------

select extensions.is(
  (
    select submitted_count
    from public.submit_word(
      '11111111-1111-4111-8111-111111111111',
      '33333333-3333-4333-8333-333333333333',
      'Desert'
    )
  ),
  1,
  'A reconnected participant can submit replacement words'
);

select extensions.is(
  (
    select submitted_count
    from public.submit_word(
      '11111111-1111-4111-8111-111111111111',
      '33333333-3333-4333-8333-333333333333',
      'Ocean'
    )
  ),
  2,
  'A reconnected participant can complete their required word count'
);

select extensions.is(
  (
    select phase
    from public.games
    where id = '11111111-1111-4111-8111-111111111111'
  ),
  'in_progress',
  'Word submission advances when all remaining connected participants finish'
);


-- ------------------------------------------------------------
-- Reconnection during a later game phase
-- ------------------------------------------------------------

update public.participants
set last_seen_at = now() - interval '181 seconds'
where id = '55555555-5555-4555-8555-555555555555';

select extensions.is(
  public.heartbeat_participant(
    '22222222-2222-4222-8222-222222222222',
    repeat('c', 64)
  ),
  true,
  'A participant can reconnect during a later active game phase'
);

select extensions.is(
  (
    select disconnected_at
    from public.participants
    where id = '55555555-5555-4555-8555-555555555555'
  ),
  null,
  'Later-phase reconnection clears the disconnection timestamp'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_words
    where participant_id = '55555555-5555-4555-8555-555555555555'
  ),
  1,
  'Inactivity during a later phase preserves previously submitted words'
);


-- ------------------------------------------------------------
-- Host removal during a later game phase
-- ------------------------------------------------------------

select extensions.is(
  public.remove_participant(
    '22222222-2222-4222-8222-222222222222',
    '55555555-5555-4555-8555-555555555555'
  ),
  true,
  'The host can permanently remove a participant during a later phase'
);

select extensions.ok(
  (
    select removed_at is not null
    from public.participants
    where id = '55555555-5555-4555-8555-555555555555'
  ),
  'Later-phase host removal records the removal timestamp'
);

select extensions.is(
  (
    select session_token_hash
    from public.participants
    where id = '55555555-5555-4555-8555-555555555555'
  ),
  null,
  'Later-phase host removal revokes the participant session'
);

select extensions.is(
  (
    select count(*)::integer
    from public.game_words
    where participant_id = '55555555-5555-4555-8555-555555555555'
  ),
  0,
  'Host removal deletes previously submitted words during later phases'
);

select extensions.is(
  public.heartbeat_participant(
    '22222222-2222-4222-8222-222222222222',
    repeat('c', 64)
  ),
  false,
  'A participant removed during a later phase cannot reconnect'
);


select * from extensions.finish();

rollback;
