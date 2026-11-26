
-- ============================================================
-- Luis-leaf: Player reconnection and permanent host removal
-- ============================================================


-- ------------------------------------------------------------
-- Participant disconnection state
-- ------------------------------------------------------------

alter table public.participants
  add column disconnected_at timestamptz;

-- Disconnected participants retain their session hash.
-- The existing session revocation constraint already supports
-- this because disconnected participants are not removed.
alter table public.participants
  add constraint participants_disconnection_state_check
  check (
    disconnected_at is null
    or removed_at is null
  );

create index participants_active_activity_idx
  on public.participants (game_id, last_seen_at)
  where removed_at is null
    and disconnected_at is null;


-- ------------------------------------------------------------
-- Internal disconnection helper
-- ------------------------------------------------------------

create or replace function public.disconnect_inactive_participants(
  p_game_id uuid,
  p_participant_ids uuid[]
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_phase text;
  v_required_count integer;
  v_disconnected_count integer := 0;
  v_active_count integer := 0;
  v_completed_count integer := 0;
begin
  if p_game_id is null
     or p_participant_ids is null
     or pg_catalog.cardinality(p_participant_ids) = 0 then
    return 0;
  end if;

  select
    g.phase,
    coalesce((g.settings ->> 'words_per_player')::integer, 3)
  into
    v_phase,
    v_required_count
  from public.games as g
  where g.id = p_game_id;

  if not found then
    return 0;
  end if;

  -- Words are released only when inactivity is detected
  -- during word submission.
  if v_phase = 'word_submission' then
    delete from public.game_words as w
    where w.game_id = p_game_id
      and w.participant_id = any(p_participant_ids);
  end if;

  -- Mark disconnected without revoking the session.
  update public.participants as p
  set disconnected_at = pg_catalog.now()
  where p.game_id = p_game_id
    and p.id = any(p_participant_ids)
    and p.removed_at is null
    and p.disconnected_at is null;

  get diagnostics v_disconnected_count = row_count;

  if v_disconnected_count = 0
     or v_phase <> 'word_submission' then
    return v_disconnected_count;
  end if;

  -- Count connected participants and their completed submissions.
  select
    count(*)::integer,
    count(*) filter (
      where (
        select count(*)
        from public.game_words as w
        where w.game_id = p_game_id
          and w.participant_id = p.id
      ) >= v_required_count
    )::integer
  into
    v_active_count,
    v_completed_count
  from public.participants as p
  where p.game_id = p_game_id
    and p.removed_at is null
    and p.disconnected_at is null;

  -- Disconnected participants do not block phase progression.
  if v_active_count > 0
     and v_completed_count = v_active_count then
    update public.games as g
    set phase = 'team_setup'
    where g.id = p_game_id
      and g.status = 'active'
      and g.phase = 'word_submission';
  end if;

  return v_disconnected_count;
end;
$$;


-- This helper is called only by trusted security-definer functions.
revoke all on function public.disconnect_inactive_participants(uuid, uuid[])
  from public, anon, authenticated, service_role;


-- ------------------------------------------------------------
-- Mark inactive participants as disconnected
-- ------------------------------------------------------------

create or replace function public.remove_inactive_participants(
  p_game_id uuid
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_inactive_ids uuid[];
begin
  if p_game_id is null then
    raise exception using
      message = 'INVALID_INPUT',
      errcode = 'P0001';
  end if;

  -- Serialize inactivity cleanup with heartbeats, submissions,
  -- and host removals for this game.
  select g.status
  into v_status
  from public.games as g
  where g.id = p_game_id
  for update;

  if not found or v_status <> 'active' then
    return 0;
  end if;

  select pg_catalog.array_agg(p.id)
  into v_inactive_ids
  from public.participants as p
  where p.game_id = p_game_id
    and p.removed_at is null
    and p.disconnected_at is null
    and p.last_seen_at < pg_catalog.now() - interval '180 seconds';

  return public.disconnect_inactive_participants(
    p_game_id,
    v_inactive_ids
  );
end;
$$;


-- ------------------------------------------------------------
-- Player heartbeat and reconnection
-- ------------------------------------------------------------

create or replace function public.heartbeat_participant(
  p_game_id uuid,
  p_session_token_hash text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_inactive_ids uuid[];
  v_updated_count integer;
begin
  if p_game_id is null
     or p_session_token_hash is null
     or p_session_token_hash !~ '^[0-9a-f]{64}$' then
    return false;
  end if;

  -- Serialize heartbeat, cleanup, and host removal.
  select g.status
  into v_status
  from public.games as g
  where g.id = p_game_id
  for update;

  if not found or v_status <> 'active' then
    return false;
  end if;

  -- Include every stale participant, including the participant
  -- sending this heartbeat. If their inactivity exceeded 180
  -- seconds during word submission, their old words are released
  -- before their connection is restored.
  select pg_catalog.array_agg(p.id)
  into v_inactive_ids
  from public.participants as p
  where p.game_id = p_game_id
    and p.removed_at is null
    and p.disconnected_at is null
    and p.last_seen_at < pg_catalog.now() - interval '180 seconds';

  perform public.disconnect_inactive_participants(
    p_game_id,
    v_inactive_ids
  );

  -- Restore this participant using their existing session.
  -- Host-removed participants cannot match because their hash
  -- has been permanently revoked.
  update public.participants as p
  set
    last_seen_at = pg_catalog.now(),
    disconnected_at = null
  where p.game_id = p_game_id
    and p.session_token_hash = p_session_token_hash
    and p.removed_at is null;

  get diagnostics v_updated_count = row_count;

  return v_updated_count = 1;
end;
$$;


-- ------------------------------------------------------------
-- Permanent host removal
-- ------------------------------------------------------------

create or replace function public.remove_participant(
  p_game_id uuid,
  p_participant_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_required_count integer;
  v_active_count integer := 0;
  v_completed_count integer := 0;
  v_removed_count integer := 0;
begin
  if p_game_id is null or p_participant_id is null then
    raise exception using
      message = 'INVALID_INPUT',
      errcode = 'P0001';
  end if;

  select g.*
  into v_game
  from public.games as g
  where g.id = p_game_id
  for update;

  if not found or v_game.status <> 'active' then
    return false;
  end if;

  -- Permanently revoke the participant's session.
  update public.participants as p
  set
    removed_at = pg_catalog.now(),
    disconnected_at = null,
    session_token_hash = null
  where p.game_id = p_game_id
    and p.id = p_participant_id
    and p.removed_at is null;

  get diagnostics v_removed_count = row_count;

  if v_removed_count = 0 then
    return false;
  end if;

  -- Host removal always deletes submitted words,
  -- regardless of the current game phase.
  delete from public.game_words as w
  where w.game_id = p_game_id
    and w.participant_id = p_participant_id;

  if v_game.phase = 'word_submission' then
    v_required_count := coalesce(
      (v_game.settings ->> 'words_per_player')::integer,
      3
    );

    select
      count(*)::integer,
      count(*) filter (
        where (
          select count(*)
          from public.game_words as w
          where w.game_id = p_game_id
            and w.participant_id = p.id
        ) >= v_required_count
      )::integer
    into
      v_active_count,
      v_completed_count
    from public.participants as p
    where p.game_id = p_game_id
      and p.removed_at is null
      and p.disconnected_at is null;

    if v_active_count > 0
       and v_completed_count = v_active_count then
      update public.games as g
      set phase = 'team_setup'
      where g.id = p_game_id
        and g.status = 'active'
        and g.phase = 'word_submission';
    end if;
  end if;

  return true;
end;
$$;


-- ------------------------------------------------------------
-- Word submission
-- ------------------------------------------------------------

create or replace function public.submit_word(
  p_game_id uuid,
  p_participant_id uuid,
  p_word text
)
returns table (
  game_id uuid,
  participant_id uuid,
  submitted_count integer,
  required_count integer,
  phase text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_participant public.participants%rowtype;

  v_word text;
  v_normalized_word text;

  v_required_count integer;
  v_submitted_count integer;

  v_active_participant_count integer;
  v_completed_participant_count integer;
begin
  -- Normalize and validate input.
  if p_game_id is null
     or p_participant_id is null
     or p_word is null then
    raise exception using
      message = 'INVALID_INPUT',
      errcode = 'P0001';
  end if;

  v_word := pg_catalog.btrim(
    pg_catalog.regexp_replace(p_word, '[[:space:]]+', ' ', 'g')
  );

  v_normalized_word := pg_catalog.lower(v_word);

  if v_word = '' then
    raise exception using
      message = 'INVALID_WORD',
      errcode = 'P0001';
  end if;

  -- Lock the game to serialize submissions and phase changes.
  select g.*
  into v_game
  from public.games as g
  where g.id = p_game_id
  for update;

  if not found
     or v_game.status <> 'active'
     or v_game.phase <> 'word_submission'
     or v_game.closed_at is not null then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- Disconnected and permanently removed participants cannot submit.
  select p.*
  into v_participant
  from public.participants as p
  where p.id = p_participant_id
    and p.game_id = p_game_id
    and p.removed_at is null
    and p.disconnected_at is null;

  if not found then
    raise exception using
      message = 'UNAUTHORIZED',
      errcode = 'P0001';
  end if;

  v_required_count := coalesce(
    (v_game.settings ->> 'words_per_player')::integer,
    3
  );

  -- Enforce the participant's submission limit.
  select count(*)::integer
  into v_submitted_count
  from public.game_words as w
  where w.game_id = p_game_id
    and w.participant_id = p_participant_id;

  if v_submitted_count >= v_required_count then
    raise exception using
      message = 'SUBMISSION_LIMIT_REACHED',
      errcode = 'P0001';
  end if;

  -- Reject duplicate words across the entire game.
  if exists (
    select 1
    from public.game_words as w
    where w.game_id = p_game_id
      and w.normalized_word = v_normalized_word
  ) then
    raise exception using
      message = 'DUPLICATE_WORD',
      errcode = 'P0001';
  end if;

  -- Insert the word.
  begin
    insert into public.game_words (
      game_id,
      participant_id,
      word,
      normalized_word
    )
    values (
      p_game_id,
      p_participant_id,
      v_word,
      v_normalized_word
    );

  exception
    when unique_violation then
      raise exception using
        message = 'DUPLICATE_WORD',
        errcode = 'P0001';
  end;

  v_submitted_count := v_submitted_count + 1;

  -- Check completion among connected, nonremoved participants only.
  select
    count(*)::integer,
    count(*) filter (
      where (
        select count(*)
        from public.game_words as w
        where w.game_id = p_game_id
          and w.participant_id = p.id
      ) >= v_required_count
    )::integer
  into
    v_active_participant_count,
    v_completed_participant_count
  from public.participants as p
  where p.game_id = p_game_id
    and p.removed_at is null
    and p.disconnected_at is null;

  if v_active_participant_count > 0
     and v_completed_participant_count = v_active_participant_count then
    update public.games as g
    set phase = 'team_setup'
    where g.id = p_game_id
      and g.status = 'active'
      and g.phase = 'word_submission';

    v_game.phase := 'team_setup';
  end if;

  return query
  select
    p_game_id,
    p_participant_id,
    v_submitted_count,
    v_required_count,
    v_game.phase;
end;
$$;


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

revoke all on function public.remove_inactive_participants(uuid)
  from public, anon, authenticated;

revoke all on function public.heartbeat_participant(uuid, text)
  from public, anon, authenticated;

revoke all on function public.remove_participant(uuid, uuid)
  from public, anon, authenticated;

revoke all on function public.submit_word(uuid, uuid, text)
  from public, anon, authenticated;

grant execute on function public.remove_inactive_participants(uuid)
  to service_role;

grant execute on function public.heartbeat_participant(uuid, text)
  to service_role;

grant execute on function public.remove_participant(uuid, uuid)
  to service_role;

grant execute on function public.submit_word(uuid, uuid, text)
  to service_role;
