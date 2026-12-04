
-- ============================================================
-- Luis-leaf: Gameplay state
-- ============================================================

-- ------------------------------------------------------------
-- Composite keys used to enforce same-game relationships
-- ------------------------------------------------------------

alter table public.participants
  add constraint participants_game_team_id_unique
  unique (game_id, team_id, id);

alter table public.hot_seat_team_members
  add constraint hot_seat_members_game_team_id_unique
  unique (game_id, team_id, id);

alter table public.game_words
  add constraint game_words_game_id_id_unique
  unique (game_id, id);


-- ------------------------------------------------------------
-- Randomized player order for each round
-- ------------------------------------------------------------

create table public.game_round_players (
  id uuid primary key default gen_random_uuid(),

  game_id uuid not null,
  round_number smallint not null,
  team_id uuid not null,

  position integer not null,

  participant_id uuid,
  hot_seat_team_member_id uuid,

  created_at timestamptz not null default now(),

  constraint game_round_players_round_check
    check (round_number between 1 and 3),

  constraint game_round_players_position_check
    check (position >= 1),

  constraint game_round_players_identity_check
    check (
      (participant_id is not null and hot_seat_team_member_id is null)
      or
      (participant_id is null and hot_seat_team_member_id is not null)
    ),

  constraint game_round_players_game_id_id_unique
    unique (game_id, id),

  constraint game_round_players_game_round_team_id_unique
    unique (game_id, round_number, team_id, id),

  constraint game_round_players_team_position_unique
    unique (game_id, round_number, team_id, position),

  constraint game_round_players_participant_fk
    foreign key (game_id, team_id, participant_id)
    references public.participants (game_id, team_id, id)
    on delete cascade,

  constraint game_round_players_hot_seat_member_fk
    foreign key (game_id, team_id, hot_seat_team_member_id)
    references public.hot_seat_team_members (game_id, team_id, id)
    on delete cascade
);

create unique index game_round_players_participant_round_idx
  on public.game_round_players (game_id, round_number, participant_id)
  where participant_id is not null;

create unique index game_round_players_hot_seat_member_round_idx
  on public.game_round_players (
    game_id, round_number, hot_seat_team_member_id
  )
  where hot_seat_team_member_id is not null;


-- ------------------------------------------------------------
-- Word state for each round
-- ------------------------------------------------------------

create table public.game_round_words (
  id uuid primary key default gen_random_uuid(),

  game_id uuid not null,
  round_number smallint not null,
  word_id uuid not null,

  status text not null default 'available'
    check (status in ('available', 'current', 'guessed')),

  selected_at timestamptz,
  guessed_at timestamptz,

  created_at timestamptz not null default now(),

  constraint game_round_words_round_check
    check (round_number between 1 and 3),

  constraint game_round_words_status_timestamps_check
    check (
      (status = 'available'
        and selected_at is null
        and guessed_at is null)
      or
      (status = 'current'
        and selected_at is not null
        and guessed_at is null)
      or
      (status = 'guessed'
        and selected_at is not null
        and guessed_at is not null)
    ),

  constraint game_round_words_game_round_word_unique
    unique (game_id, round_number, word_id),

  constraint game_round_words_game_id_id_unique
    unique (game_id, id),

  constraint game_round_words_source_word_fk
    foreign key (game_id, word_id)
    references public.game_words (game_id, id)
    on delete cascade
);

-- A game can have only one currently displayed word.
create unique index game_round_words_one_current_idx
  on public.game_round_words (game_id)
  where status = 'current';

create index game_round_words_round_status_idx
  on public.game_round_words (game_id, round_number, status);


-- ------------------------------------------------------------
-- Turns
-- ------------------------------------------------------------

create table public.game_turns (
  id uuid primary key default gen_random_uuid(),

  game_id uuid not null,
  round_number smallint not null,
  team_id uuid not null,
  round_player_id uuid not null,

  turn_number integer not null,

  started_at timestamptz not null default now(),
  deadline timestamptz not null,
  ended_at timestamptz,

  end_reason text
    check (end_reason in ('timeout', 'round_complete')),

  created_at timestamptz not null default now(),

  constraint game_turns_round_check
    check (round_number between 1 and 3),

  constraint game_turns_number_check
    check (turn_number >= 1),

  constraint game_turns_deadline_check
    check (deadline > started_at),

  constraint game_turns_end_state_check
    check (
      (ended_at is null and end_reason is null)
      or
      (ended_at is not null and end_reason is not null)
    ),

  constraint game_turns_game_id_id_unique
    unique (game_id, id),

  constraint game_turns_game_round_id_unique
    unique (game_id, round_number, id),

  constraint game_turns_round_number_unique
    unique (game_id, round_number, turn_number),

  constraint game_turns_team_same_game_fk
    foreign key (game_id, team_id)
    references public.teams (game_id, id)
    on delete cascade,

  constraint game_turns_round_player_fk
    foreign key (game_id, round_number, team_id, round_player_id)
    references public.game_round_players (
      game_id, round_number, team_id, id
    )
    on delete cascade
);

-- Only one unfinished turn can exist in a game.
create unique index game_turns_one_active_idx
  on public.game_turns (game_id)
  where ended_at is null;

create index game_turns_game_round_idx
  on public.game_turns (game_id, round_number, turn_number);


-- The existing games.current_turn_id now references its turn.
alter table public.games
  add constraint games_current_turn_same_game_fk
  foreign key (id, current_turn_id)
  references public.game_turns (game_id, id);


-- ------------------------------------------------------------
-- Correct guesses
-- ------------------------------------------------------------

create table public.game_word_guesses (
  id uuid primary key default gen_random_uuid(),

  game_id uuid not null,
  round_number smallint not null,
  word_id uuid not null,
  turn_id uuid not null,

  guessed_at timestamptz not null default now(),

  constraint game_word_guesses_round_check
    check (round_number between 1 and 3),

  -- A word can score only once in a round.
  constraint game_word_guesses_word_round_unique
    unique (game_id, round_number, word_id),

  constraint game_word_guesses_turn_fk
    foreign key (game_id, round_number, turn_id)
    references public.game_turns (game_id, round_number, id)
    on delete cascade,

  constraint game_word_guesses_round_word_fk
    foreign key (game_id, round_number, word_id)
    references public.game_round_words (game_id, round_number, word_id)
    on delete cascade
);

create index game_word_guesses_turn_idx
  on public.game_word_guesses (game_id, turn_id);


-- ------------------------------------------------------------
-- Scores
-- ------------------------------------------------------------

create table public.game_round_scores (
  game_id uuid not null,
  round_number smallint not null,
  team_id uuid not null,

  score integer not null default 0,

  updated_at timestamptz not null default now(),

  constraint game_round_scores_pkey
    primary key (game_id, round_number, team_id),

  constraint game_round_scores_round_check
    check (round_number between 1 and 3),

  constraint game_round_scores_score_check
    check (score >= 0),

  constraint game_round_scores_team_fk
    foreign key (game_id, team_id)
    references public.teams (game_id, id)
    on delete cascade
);


-- ------------------------------------------------------------
-- Security
-- ------------------------------------------------------------

alter table public.game_round_players enable row level security;
alter table public.game_round_words enable row level security;
alter table public.game_turns enable row level security;
alter table public.game_word_guesses enable row level security;
alter table public.game_round_scores enable row level security;

revoke all on table
  public.game_round_players,
  public.game_round_words,
  public.game_turns,
  public.game_word_guesses,
  public.game_round_scores
from public, anon, authenticated;

grant all on table
  public.game_round_players,
  public.game_round_words,
  public.game_turns,
  public.game_word_guesses,
  public.game_round_scores
to service_role;
