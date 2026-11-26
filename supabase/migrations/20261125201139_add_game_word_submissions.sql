
-- ============================================================
-- Luis-leaf: Game word submissions
-- ============================================================

-- ------------------------------------------------------------
-- Submitted words
-- ------------------------------------------------------------

create table public.game_words (
  id uuid primary key default gen_random_uuid(),

  game_id uuid not null
    references public.games(id) on delete cascade,

  participant_id uuid not null
    references public.participants(id) on delete cascade,

  word text not null,

  normalized_word text not null,

  submitted_at timestamptz not null default pg_catalog.now(),

  constraint game_words_word_not_empty_check
    check (word = btrim(word) and char_length(word) > 0),

  constraint game_words_normalized_word_check
    check (
      normalized_word =
        pg_catalog.lower(
          pg_catalog.btrim(
            pg_catalog.regexp_replace(word, '[[:space:]]+', ' ', 'g')
          )
        )
    )
);

-- A normalized word may only appear once in a game.
create unique index game_words_game_normalized_word_idx
  on public.game_words (game_id, normalized_word);

-- Efficient participant progress lookups.
create index game_words_participant_idx
  on public.game_words (game_id, participant_id);

alter table public.game_words enable row level security;

-- All access goes through trusted server-side operations.
revoke all on table public.game_words
  from public, anon, authenticated;

grant all on table public.game_words to service_role;


-- ------------------------------------------------------------
-- Transactional word submission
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

  -- Serializes all submissions for this game. This protects
  -- duplicate detection, submission limits, and phase changes.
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
    and p.removed_at is null;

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
  -- Enforce the participant's submission limit
  -- ----------------------------------------------------------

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


  -- ----------------------------------------------------------
  -- Reject duplicate words across the entire game
  -- ----------------------------------------------------------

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


  -- ----------------------------------------------------------
  -- Insert the word
  -- ----------------------------------------------------------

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
      -- The unique index remains the final safeguard.
      raise exception using
        message = 'DUPLICATE_WORD',
        errcode = 'P0001';
  end;

  v_submitted_count := v_submitted_count + 1;


  -- ----------------------------------------------------------
  -- Check whether every active participant is finished
  -- ----------------------------------------------------------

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
    v_game.phase;
end;
$$;


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

revoke all on function public.submit_word(uuid, uuid, text)
  from public, anon, authenticated;

grant execute on function public.submit_word(uuid, uuid, text)
  to service_role;
