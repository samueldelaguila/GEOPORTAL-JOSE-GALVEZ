-- 004_validacion_lotes.sql
-- Validacion manual de cada lote (Mz/Lt): PROYECTADO o REHABILITADO,
-- con nombre del responsable (sin autenticacion ni clave de edicion).
-- La tabla queda protegida por RLS sin politicas directas; todo acceso se hace
-- por RPCs SECURITY DEFINER con la clave publishable, igual que el resto del
-- geoportal.

create table if not exists public.validacion_lotes (
  id bigint generated always as identity primary key,
  cod_hab integer not null default 0,
  zona_key text not null default '',
  mz text not null default '',
  lt text not null default '',
  tipo text not null check (tipo in ('PROYECTADO', 'REHABILITADO')),
  responsable text,
  observacion text,
  nombre_hab text,
  distrito text,
  validado_en timestamptz not null default now(),
  constraint validacion_lotes_lote_key unique (cod_hab, zona_key, mz, lt)
);

-- Migracion idempotente si la tabla fue creada con una version previa
alter table public.validacion_lotes
  alter column cod_hab set default 0;
alter table public.validacion_lotes
  add column if not exists zona_key text not null default '';
alter table public.validacion_lotes
  add column if not exists responsable text;
alter table public.validacion_lotes
  add column if not exists nombre_hab text;
alter table public.validacion_lotes
  add column if not exists distrito text;

do $$
begin
  if exists (
    select 1
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'validacion_lotes'
      and c.conname = 'validacion_lotes_lote_key'
      and pg_get_constraintdef(c.oid) not like '%zona_key%'
  ) then
    alter table public.validacion_lotes drop constraint validacion_lotes_lote_key;
  end if;

  if not exists (
    select 1
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'validacion_lotes'
      and c.conname = 'validacion_lotes_lote_key'
  ) then
    alter table public.validacion_lotes
      add constraint validacion_lotes_lote_key unique (cod_hab, zona_key, mz, lt);
  end if;
end $$;

create index if not exists validacion_lotes_cod_hab_idx
  on public.validacion_lotes (cod_hab);

alter table public.validacion_lotes enable row level security;
revoke all on public.validacion_lotes from anon, authenticated;

-- Limpia firmas previas para evitar ambiguedad en PostgREST
drop function if exists public.geoportal_validacion_lotes(integer);
drop function if exists public.geoportal_validacion_guardar(integer, text, text, text, text);
drop function if exists public.geoportal_validacion_guardar(integer, text, text, text, text, text);
drop function if exists public.geoportal_validacion_guardar(integer, text, text, text, text, text, text, text, text);
drop function if exists public.geoportal_validacion_borrar(integer, text, text);
drop function if exists public.geoportal_validacion_borrar(integer, text, text, text);
drop function if exists public.geoportal_validacion_resumen(integer);
drop function if exists public.geoportal_validacion_listar(text, text);

-- Lectura de validaciones (de una habilitacion o todas si p_cod_hab is null)
create or replace function public.geoportal_validacion_lotes(
  p_cod_hab integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $fn$
declare
  v_result jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', v.id,
    'cod_hab', v.cod_hab,
    'zona_key', v.zona_key,
    'mz', v.mz,
    'lt', v.lt,
    'tipo', v.tipo,
    'responsable', v.responsable,
    'observacion', v.observacion,
    'nombre_hab', coalesce(nullif(btrim(v.nombre_hab), ''), h."name"),
    'distrito', v.distrito,
    'validado_en', v.validado_en
  ) order by v.cod_hab, v.zona_key, v.mz,
    nullif(regexp_replace(v.lt, '[^0-9]', '', 'g'), '')::int nulls last,
    v.lt), '[]'::jsonb)
  into v_result
  from public.validacion_lotes v
  left join lateral (
    select h1."name"
    from public."Habilitaciones" h1
    where v.cod_hab > 0 and round(h1."cod_hab"::numeric)::int = v.cod_hab
    limit 1
  ) h on true
  where p_cod_hab is null or v.cod_hab = p_cod_hab;

  return v_result;
end;
$fn$;

-- Alta o actualizacion de la validacion de un lote (upsert por cod_hab+zona_key+mz+lt)
create or replace function public.geoportal_validacion_guardar(
  p_cod_hab integer,
  p_mz text,
  p_lt text,
  p_tipo text,
  p_responsable text default null,
  p_observacion text default null,
  p_zona_key text default '',
  p_nombre_hab text default null,
  p_distrito text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $fn$
declare
  v_cod integer := coalesce(p_cod_hab, 0);
  v_zona text := case when coalesce(p_cod_hab, 0) > 0 then '' else upper(btrim(coalesce(p_zona_key, ''))) end;
  v_tipo text := upper(btrim(coalesce(p_tipo, '')));
  v_mz text := btrim(coalesce(p_mz, ''));
  v_lt text := btrim(coalesce(p_lt, ''));
  v_resp text := nullif(btrim(coalesce(p_responsable, '')), '');
  v_obs text := nullif(btrim(coalesce(p_observacion, '')), '');
  v_nhab text := nullif(btrim(coalesce(p_nombre_hab, '')), '');
  v_dist text := nullif(btrim(coalesce(p_distrito, '')), '');
  v_row public.validacion_lotes%rowtype;
begin
  if v_tipo not in ('PROYECTADO', 'REHABILITADO') then
    raise exception 'Tipo invalido: debe seleccionar PROYECTADO o REHABILITADO';
  end if;
  if v_resp is null then
    raise exception 'Debe ingresar el nombre del responsable';
  end if;

  insert into public.validacion_lotes (
    cod_hab, zona_key, mz, lt, tipo, responsable, observacion, nombre_hab, distrito
  )
  values (
    v_cod, v_zona, v_mz, v_lt, v_tipo, v_resp, v_obs, v_nhab, v_dist
  )
  on conflict (cod_hab, zona_key, mz, lt) do update
    set tipo = excluded.tipo,
        responsable = excluded.responsable,
        observacion = excluded.observacion,
        nombre_hab = coalesce(excluded.nombre_hab, public.validacion_lotes.nombre_hab),
        distrito = coalesce(excluded.distrito, public.validacion_lotes.distrito),
        validado_en = now()
  returning * into v_row;

  return jsonb_build_object(
    'id', v_row.id,
    'cod_hab', v_row.cod_hab,
    'zona_key', v_row.zona_key,
    'mz', v_row.mz,
    'lt', v_row.lt,
    'tipo', v_row.tipo,
    'responsable', v_row.responsable,
    'observacion', v_row.observacion,
    'nombre_hab', v_row.nombre_hab,
    'distrito', v_row.distrito,
    'validado_en', v_row.validado_en
  );
end;
$fn$;

-- Quitar la validacion de un lote (volver a "Sin validar")
create or replace function public.geoportal_validacion_borrar(
  p_cod_hab integer,
  p_mz text,
  p_lt text,
  p_zona_key text default ''
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $fn$
declare
  v_cod integer := coalesce(p_cod_hab, 0);
  v_zona text := case when coalesce(p_cod_hab, 0) > 0 then '' else upper(btrim(coalesce(p_zona_key, ''))) end;
begin
  delete from public.validacion_lotes
  where cod_hab = v_cod
    and zona_key = v_zona
    and mz = btrim(coalesce(p_mz, ''))
    and lt = btrim(coalesce(p_lt, ''));
  return found;
end;
$fn$;

-- Resumen global o de una habilitacion
create or replace function public.geoportal_validacion_resumen(p_cod_hab integer default null)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $fn$
declare
  v_result jsonb;
begin
  select jsonb_build_object(
    'total', count(*),
    'proyectados', count(*) filter (where v.tipo = 'PROYECTADO'),
    'rehabilitados', count(*) filter (where v.tipo = 'REHABILITADO')
  ) into v_result
  from public.validacion_lotes v
  where p_cod_hab is null or v.cod_hab = p_cod_hab;

  return v_result;
end;
$fn$;

-- Listado de resultados de validacion (ordenado del mas reciente al mas antiguo)
create or replace function public.geoportal_validacion_listar(
  p_tipo text default null,
  p_busqueda text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $fn$
declare
  v_tipo text := nullif(upper(btrim(coalesce(p_tipo, ''))), '');
  v_busq text := nullif(btrim(coalesce(p_busqueda, '')), '');
  v_result jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', v.id,
    'cod_hab', v.cod_hab,
    'zona_key', v.zona_key,
    'mz', v.mz,
    'lt', v.lt,
    'tipo', v.tipo,
    'responsable', v.responsable,
    'observacion', v.observacion,
    'nombre_hab', coalesce(nullif(btrim(v.nombre_hab), ''), h."name", nullif(v.zona_key, '')),
    'distrito', v.distrito,
    'validado_en', v.validado_en
  ) order by v.validado_en desc, v.id desc), '[]'::jsonb)
  into v_result
  from public.validacion_lotes v
  left join lateral (
    select h1."name"
    from public."Habilitaciones" h1
    where v.cod_hab > 0 and round(h1."cod_hab"::numeric)::int = v.cod_hab
    limit 1
  ) h on true
  where (v_tipo is null or v_tipo = 'TODOS' or v.tipo = v_tipo)
    and (
      v_busq is null
      or v.mz ilike '%' || v_busq || '%'
      or v.lt ilike '%' || v_busq || '%'
      or coalesce(v.responsable, '') ilike '%' || v_busq || '%'
      or coalesce(v.observacion, '') ilike '%' || v_busq || '%'
      or coalesce(v.nombre_hab, '') ilike '%' || v_busq || '%'
      or coalesce(h."name", '') ilike '%' || v_busq || '%'
      or coalesce(v.distrito, '') ilike '%' || v_busq || '%'
      or v.cod_hab::text = v_busq
    );

  return v_result;
end;
$fn$;

revoke all on function public.geoportal_validacion_lotes(integer) from public;
revoke all on function public.geoportal_validacion_guardar(integer, text, text, text, text, text, text, text, text) from public;
revoke all on function public.geoportal_validacion_borrar(integer, text, text, text) from public;
revoke all on function public.geoportal_validacion_resumen(integer) from public;
revoke all on function public.geoportal_validacion_listar(text, text) from public;

grant execute on function public.geoportal_validacion_lotes(integer) to anon, authenticated, service_role;
grant execute on function public.geoportal_validacion_guardar(integer, text, text, text, text, text, text, text, text) to anon, authenticated, service_role;
grant execute on function public.geoportal_validacion_borrar(integer, text, text, text) to anon, authenticated, service_role;
grant execute on function public.geoportal_validacion_resumen(integer) to anon, authenticated, service_role;
grant execute on function public.geoportal_validacion_listar(text, text) to anon, authenticated, service_role;

insert into public.schema_migraciones (version)
values ('004_validacion_lotes.sql')
on conflict do nothing;
