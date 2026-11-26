-- ============================================================
-- Luis-leaf: Transactional game start
-- ============================================================

create or replace function public.start_game(
  p_game_id uuid
)
returns table (
  game_id uuid,
  phase text,
  joining_closed_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_host_id uuid;
  v_host_role text;
  v_game public.games%rowtype;
  v_guest_count integer;
begin
  -- ----------------------------------------------------------
  -- Authentication
  -- ----------------------------------------------------------

  v_host_id := auth.uid();

  if v_host_id is null then
    raise exception using
      message = 'UNAUTHORIZED',
      errcode = 'P0001';
  end if;

  select p.role
  into v_host_role
  from public.profiles as p
  where p.id = v_host_id;

  if not found or v_host_role <> 'host' then
    raise exception using
      message = 'UNAUTHORIZED',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Lock and verify the game
  -- ----------------------------------------------------------

  -- This uses the same game-row lock as join_game.
  -- A guest admission and a game start cannot race.
  select g.*
  into v_game
  from public.games as g
  where g.id = p_game_id
    and g.host_id = v_host_id
  for update;

  if not found then
    raise exception using
      message = 'UNAUTHORIZED',
      errcode = 'P0001';
  end if;

  if v_game.status <> 'active'
     or v_game.phase <> 'lobby'
     or v_game.joining_closed_at is not null then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Require at least one active guest
  -- ----------------------------------------------------------

  select count(*)::integer
  into v_guest_count
  from public.participants as p
  where p.game_id = p_game_id
    and p.removed_at is null;

  if v_guest_count < 1 then
    raise exception using
      message = 'INSUFFICIENT_PLAYERS',
      errcode = 'P0001';
  end if;

  -- ----------------------------------------------------------
  -- Start the game
  -- ----------------------------------------------------------

  -- The existing trigger sets joining_closed_at automatically.
  update public.games as g
  set phase = 'word_submission'
  where g.id = p_game_id;

  return query
  select
    g.id,
    g.phase,
    g.joining_closed_at
  from public.games as g
  where g.id = p_game_id;
end;
$$;


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

revoke all on function public.start_game(uuid)
  from public, anon, authenticated;

grant execute on function public.start_game(uuid)
  to authenticated;
