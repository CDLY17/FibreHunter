-- Fibre Hunter: laps on the scoreboard. Safe to run more than once.
-- Lets "reached" hold the lap too, e.g. "3-1 S L2".
alter table public.scores drop constraint if exists scores_reached_check;
alter table public.scores add constraint scores_reached_check check (char_length(reached) <= 12);
alter table public.runs drop constraint if exists runs_reached_check;
alter table public.runs add constraint runs_reached_check check (char_length(reached) <= 12);

create or replace function public.submit_score(
  p_id uuid,
  p_tag text,
  p_team text,
  p_score integer,
  p_reached text,
  p_count_run boolean default true
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_best integer;
begin
  if p_id is null then
    raise exception 'player id required';
  end if;
  if p_score is null or p_score < 0 or p_score > 10000000 then
    raise exception 'score out of range';
  end if;

  p_tag := left(btrim(coalesce(p_tag, '')), 14);
  if p_tag = '' then p_tag := 'ANON'; end if;
  p_team := left(btrim(coalesce(p_team, '')), 20);
  p_reached := left(coalesce(nullif(btrim(p_reached), ''), '1-1'), 12);

  insert into public.scores as s (id, tag, team, best, reached, runs, updated_at)
  values (p_id, p_tag, p_team, p_score, p_reached,
          case when p_count_run then 1 else 0 end, now())
  on conflict (id) do update set
    tag        = excluded.tag,
    team       = excluded.team,
    reached    = case when excluded.best > s.best then excluded.reached else s.reached end,
    best       = greatest(s.best, excluded.best),
    runs       = s.runs + case when p_count_run then 1 else 0 end,
    updated_at = now()
  returning best into v_best;

  insert into public.runs (player, score, reached) values (p_id, p_score, p_reached);

  return v_best;
end;
$$;

revoke all on function public.submit_score(uuid, text, text, integer, text, boolean) from public;
grant execute on function public.submit_score(uuid, text, text, integer, text, boolean) to anon, authenticated;


-- Leeeeroooy's best run (23 Nov) went past the world 5 boss into lap 2.
update public.scores set reached = '3-1 S L2' where tag = 'Leeeeroooy' and best = 434449 and reached = '3-1 S';
update public.runs r set reached = r.reached || ' L2' from public.scores s
  where s.id = r.player and s.tag = 'Leeeeroooy' and s.best = 434449 and r.score > 265235 and r.reached not like '% L%';
select tag, best, reached from public.scores order by best desc limit 3;
