
-- ============================================================
-- Luis-leaf: Support per-member Hot Seat word submissions
-- ============================================================

drop function if exists public.submit_word(uuid, uuid, text);

create function public.submit_word(
  p_game_id uuid,
  p_participant_id uuid,
  p_word text
)
returns table (
  game_id uuid,
  participant_id uuid,
  submitted_count integer,
  required_count integer,
  phase text,
  game_mode text,
  submitted_display_name text,
  next_display_name text,
  next_submitted_count integer,
  member_complete boolean,
  team_complete boolean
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

  v_hot_seat_team_id uuid;
  v_hot_seat_member_id uuid;

  v_active_count integer;
  v_completed_count integer;

  v_submitted_display_name text;
  v_next_display_name text;
  v_next_submitted_count integer;

  v_member_complete boolean := false;
  v_team_complete boolean := false;

  v_team_active_count integer;
  v_team_completed_count integer;
begin
  -- ----------------------------------------------------------
  -- Normalize and validate input
  -- ----------------------------------------------------------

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


  -- ----------------------------------------------------------
  -- Lock the game
  -- ----------------------------------------------------------

  -- Serializes submissions, duplicate detection, submission
  -- limits, roster progression, and phase changes.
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


  -- ----------------------------------------------------------
  -- Verify participant
  -- ----------------------------------------------------------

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


  -- ----------------------------------------------------------
  -- Read the configured word limit
  -- ----------------------------------------------------------

  v_required_count := coalesce(
    (v_game.settings ->> 'words_per_player')::integer,
    3
  );


  -- ----------------------------------------------------------
  -- Six vs Six submission
  -- ----------------------------------------------------------

  if v_game.mode = 'six_v_six' then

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

    -- Insert the word without a Hot Seat roster attribution.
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

    v_submitted_display_name := v_participant.display_name;
    v_member_complete := v_submitted_count >= v_required_count;


  -- ----------------------------------------------------------
  -- Hot Seat submission
  -- ----------------------------------------------------------

  elsif v_game.mode = 'hot_seat' then

    -- Verify that this participant owns a reserved team device.
    select d.team_id
    into v_hot_seat_team_id
    from public.hot_seat_team_devices as d
    where d.game_id = p_game_id
      and d.participant_id = p_participant_id;

    if not found then
      raise exception using
        message = 'UNAUTHORIZED',
        errcode = 'P0001';
    end if;

    -- Select the first roster member who has not submitted
    -- the required number of words.
    --
    -- Members submit in saved roster order. A member finishes
    -- their words before the next member begins.
    select m.id
    into v_hot_seat_member_id
    from public.hot_seat_team_members as m
    where m.game_id = p_game_id
      and m.team_id = v_hot_seat_team_id
      and (
        select count(*)
        from public.game_words as w
        where w.game_id = p_game_id
          and w.hot_seat_team_member_id = m.id
      ) < v_required_count
    order by m.sort_order, m.created_at, m.id
    limit 1;

    if not found then
      raise exception using
        message = 'SUBMISSION_LIMIT_REACHED',
        errcode = 'P0001';
    end if;

    -- Get the name of the roster member receiving this word.
    select m.display_name
    into v_submitted_display_name
    from public.hot_seat_team_members as m
    where m.id = v_hot_seat_member_id
      and m.game_id = p_game_id;

    -- Count this member's existing submissions.
    select count(*)::integer
    into v_submitted_count
    from public.game_words as w
    where w.game_id = p_game_id
      and w.hot_seat_team_member_id = v_hot_seat_member_id;

    -- Insert the word with its actual roster-member attribution.
    begin
      insert into public.game_words (
        game_id,
        participant_id,
        hot_seat_team_member_id,
        word,
        normalized_word
      )
      values (
        p_game_id,
        p_participant_id,
        v_hot_seat_member_id,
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

    v_member_complete := v_submitted_count >= v_required_count;

    -- Find the next roster member who still needs words.
    -- Only hand off after the current member is finished.
    if v_member_complete then
      select
        m.display_name,
        (
          select count(*)::integer
          from public.game_words as w
          where w.game_id = p_game_id
            and w.hot_seat_team_member_id = m.id
        )
      into
        v_next_display_name,
        v_next_submitted_count
      from public.hot_seat_team_members as m
      where m.game_id = p_game_id
        and m.team_id = v_hot_seat_team_id
        and (
          select count(*)
          from public.game_words as w
          where w.game_id = p_game_id
            and w.hot_seat_team_member_id = m.id
        ) < v_required_count
      order by m.sort_order, m.created_at, m.id
      limit 1;
    end if;

    -- Determine whether this team's entire roster is finished.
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
      v_team_active_count,
      v_team_completed_count
    from public.hot_seat_team_members as m
    where m.game_id = p_game_id
      and m.team_id = v_hot_seat_team_id;

    v_team_complete :=
      v_team_active_count > 0
      and v_team_completed_count = v_team_active_count;

  else
    raise exception using
      message = 'INVALID_GAME_MODE',
      errcode = 'P0001';
  end if;


  -- ----------------------------------------------------------
  -- Check whether every eligible player is finished
  -- ----------------------------------------------------------

  if v_game.mode = 'hot_seat' then

    -- Count roster members belonging to connected,
    -- non-removed team devices.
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

    -- Six vs Six: count connected, non-removed participants.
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

  -- Advance only when at least one eligible submitter exists
  -- and everyone eligible has completed their submissions.
  if v_active_count > 0
     and v_completed_count = v_active_count then

    update public.games as g
    set phase = 'team_setup'
    where g.id = p_game_id
      and g.status = 'active'
      and g.phase = 'word_submission';

    v_game.phase := 'team_setup';
  end if;


  -- ----------------------------------------------------------
  -- Return updated progress
  -- ----------------------------------------------------------

  return query
  select
    p_game_id,
    p_participant_id,
    v_submitted_count,
    v_required_count,
    v_game.phase,
    v_game.mode::text,
    v_submitted_display_name,
    v_next_display_name,
    v_next_submitted_count,
    v_member_complete,
    v_team_complete;
end;
$$;


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

revoke all on function public.submit_word(uuid, uuid, text)
  from public, anon, authenticated;

grant execute on function public.submit_word(uuid, uuid, text)
  to service_role;
