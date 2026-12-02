
-- ============================================================
-- Luis-leaf: Reserve one device for each Hot Seat team
-- ============================================================

-- The composite foreign key below requires this unique key.
-- The participant primary key remains unchanged.
alter table public.participants
  add constraint participants_game_id_id_unique
  unique (game_id, id);


-- ------------------------------------------------------------
-- Hot Seat team devices
-- ------------------------------------------------------------

create table public.hot_seat_team_devices (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null,
  team_id uuid not null,
  participant_id uuid not null,
  created_at timestamptz not null default now(),

  constraint hot_seat_team_devices_team_unique
    unique (team_id),

  constraint hot_seat_team_devices_participant_unique
    unique (participant_id),

  constraint hot_seat_team_devices_team_same_game_fk
    foreign key (game_id, team_id)
    references public.teams (game_id, id)
    on delete cascade,

  constraint hot_seat_team_devices_participant_same_game_fk
    foreign key (game_id, participant_id)
    references public.participants (game_id, id)
    on delete cascade
);

create index hot_seat_team_devices_game_idx
  on public.hot_seat_team_devices (game_id);


-- ------------------------------------------------------------
-- Security
-- ------------------------------------------------------------

alter table public.hot_seat_team_devices enable row level security;

revoke all on table public.hot_seat_team_devices
  from public, anon, authenticated;

grant all on table public.hot_seat_team_devices
  to service_role;
