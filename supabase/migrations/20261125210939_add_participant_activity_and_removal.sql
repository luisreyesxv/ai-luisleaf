-- ============================================================
-- Luis-leaf: Participant activity and removal
-- ============================================================


-- ------------------------------------------------------------
-- Internal removal helper
-- ------------------------------------------------------------

create or replace function public.remove_participant_records(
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
  v_removed_count integer := 0;
  v_required_count integer;
  v_active_participant_count integer;
  v_completed_participant_count integer;
begin
  if p_game_id is null
     or p_participant_ids is null
     or pg_catalog.cardinality(p_participant_ids) = 0 then
    return 0;
  end if;

  select g.phase
  into v_phase
  from public.games as g
  where g.id = p_game_id;

  if not found then
    return 0;
  end if;

  -- Words are released only when a player leaves during
  -- word submission. Outside this phase, their words remain.
  if v_phase = 'word_submission' then
    delete from public.game_words as w
    where w.game_id = p_game_id
      and w.participant_id = any(p_participant_ids);
  end if;

  -- Revoke the session and soft-remove active participants.
  update public.participants as p
  set
    removed_at = pg_catalog.now(),
    session_token_hash = null
  where p.game_id = p_game_id
    and p.id = any(p_participant_ids)
    and p.removed_at is null;

  get diagnostics v_removed_count = row_count;

  if v_removed_count = 0 or v_phase <> 'word_submission' then
    return v_removed_count;
  end if;

  -- Recalculate completion using only remaining participants.
  select coalesce(
    (g.settings ->> 'words_per_player')::integer,
    3
  )
  into v_required_count
  from public.games as g
  where g.id = p_game_id;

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
    and p.removed_at is null;

  if v_active_participant_count > 0
     and v_completed_participant_count = v_active_participant_count then
    update public.games as g
    set phase = 'team_setup'
    where g.id = p_game_id
      and g.status = 'active'
      and g.phase = 'word_submission';
  end if;

  return v_removed_count;
end;
$$;


-- This helper is only callable by its owning security-definer
-- functions, never directly by application roles.
revoke all on function public.remove_participant_records(uuid, uuid[])
  from public, anon, authenticated, service_role;


-- ------------------------------------------------------------
-- Remove participants inactive for 180 seconds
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

  -- Serialize cleanup with submissions, heartbeats, and removals.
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
    and p.last_seen_at < pg_catalog.now() - interval '180 seconds';

  return public.remove_participant_records(
    p_game_id,
    v_inactive_ids
  );
end;
$$;


-- ------------------------------------------------------------
-- Player heartbeat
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

  -- Serialize the heartbeat with cleanup and word submission.
  select g.status
  into v_status
  from public.games as g
  where g.id = p_game_id
  for update;

  if not found or v_status <> 'active' then
    return false;
  end if;

  -- Expire stale participants before accepting this heartbeat.
  -- An expired session must never be able to revive itself.
  select pg_catalog.array_agg(p.id)
  into v_inactive_ids
  from public.participants as p
  where p.game_id = p_game_id
    and p.removed_at is null
    and p.last_seen_at < pg_catalog.now() - interval '180 seconds';

  perform public.remove_participant_records(
    p_game_id,
    v_inactive_ids
  );

  -- Refresh only a still-active participant with this credential.
  update public.participants as p
  set last_seen_at = pg_catalog.now()
  where p.game_id = p_game_id
    and p.session_token_hash = p_session_token_hash
    and p.removed_at is null;

  get diagnostics v_updated_count = row_count;

  return v_updated_count = 1;
end;
$$;


-- ------------------------------------------------------------
-- Explicit host removal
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
  v_status text;
  v_removed_count integer;
begin
  if p_game_id is null or p_participant_id is null then
    raise exception using
      message = 'INVALID_INPUT',
      errcode = 'P0001';
  end if;

  -- Serialize removal with submissions and heartbeats.
  select g.status
  into v_status
  from public.games as g
  where g.id = p_game_id
  for update;

  if not found or v_status <> 'active' then
    return false;
  end if;

  v_removed_count := public.remove_participant_records(
    p_game_id,
    array[p_participant_id]
  );

  return v_removed_count = 1;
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

grant execute on function public.remove_inactive_participants(uuid)
  to service_role;

grant execute on function public.heartbeat_participant(uuid, text)
  to service_role;

grant execute on function public.remove_participant(uuid, uuid)
  to service_role;
