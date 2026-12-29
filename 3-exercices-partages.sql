-- FH Pulse : les exercices ajoutés par un utilisateur sont visibles par tout le monde.
-- À exécuter une fois dans Supabase → SQL Editor. Ne touche à aucune donnée existante.

create table if not exists public.tempo_exercises (
  owner_key  text not null check (owner_key ~ '^[0-9a-f]{64}$'),
  id         text not null check (char_length(id) between 1 and 120),
  name       text not null check (char_length(name) between 1 and 60),
  cat        text not null check (char_length(cat) between 1 and 30),
  created_at timestamptz not null default now(),
  primary key (owner_key, id)
);

-- aucune lecture ni écriture directe : tout passe par la fonction ci-dessous
alter table public.tempo_exercises enable row level security;
revoke all on public.tempo_exercises from anon, authenticated;

-- Reçoit la liste complète des exercices créés par ce compte (ajouts, renommages, suppressions)
-- et renvoie ceux de tout le monde, sans jamais renvoyer les clés des comptes.
create or replace function public.tempo_exercises_sync(p_key text, p_rows jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_key is null or p_key !~ '^[0-9a-f]{64}$' then raise exception 'cle invalide'; end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 200 then raise exception 'donnees invalides'; end if;

  delete from public.tempo_exercises t
  where t.owner_key = p_key
    and t.id not in (select r.id from jsonb_to_recordset(p_rows) as r(id text) where r.id is not null);

  insert into public.tempo_exercises (owner_key, id, name, cat)
  select p_key, r.id, r.name, r.cat
  from jsonb_to_recordset(p_rows) as r(id text, name text, cat text)
  on conflict (owner_key, id) do update set name = excluded.name, cat = excluded.cat;

  return coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'cat', x.cat) order by x.created_at)
    from (select e.id, e.name, e.cat, e.created_at from public.tempo_exercises e order by e.created_at limit 2000) x
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.tempo_exercises_sync(text, jsonb) from public, anon, authenticated;
grant execute on function public.tempo_exercises_sync(text, jsonb) to anon;
