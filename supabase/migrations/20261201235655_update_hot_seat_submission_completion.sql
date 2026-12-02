-- ============================================================
-- Luis-leaf: Update word-submission completion for Hot Seat
-- ============================================================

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
  v_mode text;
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
    g.mode,
    g.phase,
    coalesce((g.settings ->> 'words_per_player')::integer, 3)
  into
    v_mode,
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
  -- Hot Seat device reservations remain in place.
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

  if v_mode = 'hot_seat' then

    -- Each roster member assigned to a connected team device
    -- must submit the configured number of words.
    select
      count(*)::integer,
      count(*) filter (
        where (
          select count(*)
          from public.game_words as w
          where w.game_id = p_game_id
            and w.hot_seat_team_member_id = m.id
        ) >= v_required_count
      )::integer
    into
      v_active_count,
      v_completed_count
    from public.hot_seat_team_members as m
    inner join public.hot_seat_team_devices as d
      on d.game_id = m.game_id
      and d.team_id = m.team_id
    inner join public.participants as p
      on p.game_id = d.game_id
      and p.id = d.participant_id
    where m.game_id = p_game_id
      and p.removed_at is null
      and p.disconnected_at is null;

  else

    -- Six vs Six: each connected participant submits their
    -- configured number of words.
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

  end if;

  -- Disconnected players or team devices do not block
  -- phase progression.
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

revoke all on function public.disconnect_inactive_participants(uuid, uuid[])
  from public, anon, authenticated, service_role;