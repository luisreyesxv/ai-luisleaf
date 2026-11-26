-- ============================================================
-- Luis-leaf: Intentional game ending
-- ============================================================

-- ------------------------------------------------------------
-- Allow the distinct "ended" lifecycle status
-- ------------------------------------------------------------

alter table public.games
  drop constraint games_status_check;

alter table public.games
  add constraint games_status_check
  check (
    status in ('active', 'completed', 'cancelled', 'abandoned', 'ended')
  );


-- ------------------------------------------------------------
-- Enforce lifecycle consistency
-- ------------------------------------------------------------

alter table public.games
  drop constraint games_lifecycle_check;

alter table public.games
  add constraint games_lifecycle_check
  check (
    (
      status = 'active'
      and phase not in ('completed', 'cancelled')
      and closed_at is null
    )
    or
    (
      status = 'completed'
      and phase = 'completed'
      and completed_at is not null
      and closed_at is not null
    )
    or
    (
      status in ('cancelled', 'abandoned', 'ended')
      and phase = 'cancelled'
      and closed_at is not null
    )
  );


-- ------------------------------------------------------------
-- Transactionally end an active game
-- ------------------------------------------------------------

create or replace function public.end_game(
  p_game_id uuid
)
returns table (
  game_id uuid,
  status text,
  phase text,
  closed_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_host_id uuid;
  v_host_role text;
  v_game public.games%rowtype;
begin
  -- Authentication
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

  -- Lock and verify ownership.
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

  -- Only active games can be intentionally ended.
  if v_game.status <> 'active'
     or v_game.phase in ('completed', 'cancelled')
     or v_game.closed_at is not null then
    raise exception using
      message = 'CONFLICT',
      errcode = 'P0001';
  end if;

  -- Preserve all game and participant records.
  -- The admission trigger permanently closes the lobby.
  update public.games as g
  set
    status = 'ended',
    phase = 'cancelled',
    closed_at = pg_catalog.now()
  where g.id = p_game_id;

  return query
  select
    g.id,
    g.status,
    g.phase,
    g.closed_at
  from public.games as g
  where g.id = p_game_id;
end;
$$;


-- ------------------------------------------------------------
-- Function permissions
-- ------------------------------------------------------------

revoke all on function public.end_game(uuid)
  from public, anon, authenticated;

grant execute on function public.end_game(uuid)
  to authenticated;
