select conname
from pg_constraint
where conrelid = 'public.teams'::regclass
  and contype = 'u';
  