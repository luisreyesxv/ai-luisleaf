
-- ============================================================
-- Luis-leaf: Game teams and participant assignments
-- ============================================================


-- ------------------------------------------------------------
-- Teams
-- ------------------------------------------------------------

create table public.teams (
  id uuid primary key default gen_random_uuid(),

  game_id uuid not null
    references public.games(id) on delete cascade,

  name text not null,

  created_at timestamptz not null default now(),

  constraint teams_name_check
    check (char_length(btrim(name)) between 1 and 32),

  constraint teams_game_id_id_unique
    unique (game_id, id),

  constraint teams_game_name_unique
    unique (game_id, name)
);

create index teams_game_id_idx
  on public.teams (game_id);


-- ------------------------------------------------------------
-- Participant assignments
-- ------------------------------------------------------------

alter table public.participants
  add column team_id uuid;

alter table public.participants
  add constraint participants_team_same_game_fk
    foreign key (game_id, team_id)
    references public.teams (game_id, id);


-- ------------------------------------------------------------
-- Game current team reference
-- ------------------------------------------------------------

alter table public.games
  add constraint games_current_team_same_game_fk
    foreign key (id, current_team_id)
    references public.teams (game_id, id);


-- ------------------------------------------------------------
-- Security
-- ------------------------------------------------------------

alter table public.teams enable row level security;

revoke all on table public.teams
  from public, anon, authenticated;

-- Team access is managed through trusted server-side operations.
