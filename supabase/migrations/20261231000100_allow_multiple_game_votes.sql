-- Allow one vote per student per game. Preserve all existing votes.
BEGIN;

ALTER TABLE public.game_votes
  DROP CONSTRAINT IF EXISTS game_votes_student_id_key;

CREATE UNIQUE INDEX IF NOT EXISTS game_votes_student_choice_key
ON public.game_votes (
  student_id,
  game_id,
  (CASE WHEN game_id = 'other'
    THEN lower(regexp_replace(trim(coalesce(custom_game_name, '')), '\s+', ' ', 'g'))
    ELSE '' END)
);

COMMIT;
