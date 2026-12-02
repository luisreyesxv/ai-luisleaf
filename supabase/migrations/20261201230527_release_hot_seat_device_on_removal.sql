-- ============================================================
-- Luis-leaf: Release Hot Seat device on permanent removal
-- ============================================================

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

  -- Release the device's Hot Seat team reservation.
  -- Temporary disconnections never reach this function.
  delete from public.hot_seat_team_devices as d
  where d.game_id = p_game_id
    and d.participant_id = p_participant_id;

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

    if v_game.mode = 'hot_seat' then

      -- Only roster members belonging to remaining connected
      -- Hot Seat devices are included in completion.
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

      -- Six vs Six: completion is counted per connected,
      -- non-removed participant.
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