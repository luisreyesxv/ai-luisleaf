-- ============================================================
-- Luis-leaf: Hot Seat team rosters and word attribution
-- ============================================================

-- ------------------------------------------------------------
-- Hot Seat team members
-- ------------------------------------------------------------

create table public.hot_seat_team_members (
  id uuid primary key default gen_random_uuid(),

  game_id uuid not null,
  team_id uuid not null,

  display_name text not null,

  sort_order integer not null default 0,

  created_at timestamptz not null default now(),

  constraint hot_seat_team_members_display_name_check
    check (
      char_length(display_name) between 1 and 16
      and display_name = btrim(
        regexp_replace(display_name, '[[:space:]]+', ' ', 'g')
      )
    ),

  constraint hot_seat_team_members_sort_order_check
    check (sort_order >= 0),

  constraint hot_seat_team_members_game_id_id_unique
    unique (game_id, id),

  constraint hot_seat_team_members_team_order_unique
    unique (team_id, sort_order),

  constraint hot_seat_team_members_team_same_game_fk
    foreign key (game_id, team_id)
    references public.teams (game_id, id)
    on delete cascade
);

create index hot_seat_team_members_game_team_idx
  on public.hot_seat_team_members (game_id, team_id, sort_order);


-- ------------------------------------------------------------
-- Attribute submitted words to individual Hot Seat members
-- ------------------------------------------------------------

alter table public.game_words
  add column hot_seat_team_member_id uuid;

alter table public.game_words
  add constraint game_words_hot_seat_member_same_game_fk
  foreign key (game_id, hot_seat_team_member_id)
  references public.hot_seat_team_members (game_id, id)
  on delete cascade;

create index game_words_hot_seat_member_idx
  on public.game_words (game_id, hot_seat_team_member_id)
  where hot_seat_team_member_id is not null;


-- ------------------------------------------------------------
-- Security
-- ------------------------------------------------------------

alter table public.hot_seat_team_members enable row level security;

revoke all on table public.hot_seat_team_members
  from public, anon, authenticated;

grant all on table public.hot_seat_team_members
  to service_role;