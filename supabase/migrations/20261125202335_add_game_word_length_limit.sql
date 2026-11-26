
-- ============================================================
-- Luis-leaf: Limit submitted word length
-- ============================================================

alter table public.game_words
  add constraint game_words_word_length_check
  check (pg_catalog.char_length(word) between 1 and 40);
