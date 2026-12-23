-- 003_habilitaciones_lotes.sql
-- Detalle de TODOS los lotes de una habilitacion, ejecutados o no, calculado en
-- Supabase/PostGIS desde public."CnxDomAp" y public."CnxDomAlc".
-- Se usa al abrir el popup de una habilitacion (por cod_hab).
-- "ejecutado" no vacio = semana de ejecucion; vacio = pendiente.
-- Enlace por "nombre_hab" / "cod_hab" igual que en 002_habilitaciones_avance.sql.

create or replace function public.geoportal_habilitaciones_lotes(
  p_cod_hab integer,
  p_solo_rehab boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $fn$
declare
  v_result jsonb;
begin
  with hab as (
    select
      round(h."cod_hab"::numeric)::int as cod_hab,
      translate(upper(btrim(regexp_replace(coalesce(h."driven01", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_d1,
      translate(upper(btrim(regexp_replace(coalesce(h."driven02", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_d2,
      translate(upper(btrim(regexp_replace(coalesce(regexp_replace(h."name", '^[0-9]+[.) -]*', ''), ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_name
    from public."Habilitaciones" h
    where round(h."cod_hab"::numeric)::int = p_cod_hab
  ),
  pares as (
    select distinct
      g."nombre_hab" as nombre_hab,
      round(g."cod_hab"::numeric)::int as cod_hab_con,
      translate(upper(btrim(regexp_replace(coalesce(g."nombre_hab", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_nh
    from public."CnxDomAp" g
    union
    select distinct
      g."nombre_hab",
      round(g."cod_hab"::numeric)::int,
      translate(upper(btrim(regexp_replace(coalesce(g."nombre_hab", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU')
    from public."CnxDomAlc" g
  ),
  mapa as (
    select
      p.nombre_hab,
      p.cod_hab_con,
      coalesce(hc.cod_hab, hn.cod_hab) as hab_cod_hab
    from pares p
    left join hab hc on hc.cod_hab = p.cod_hab_con and p.cod_hab_con <> 0
    left join hab hn on p.n_nh <> '' and (p.n_nh = hn.n_d1 or p.n_nh = hn.n_d2 or p.n_nh = hn.n_name)
  ),
  cnx as (
    select
      'AP'::text as servicio,
      btrim(coalesce(g."mz"::text, '')) as mz,
      btrim(coalesce(g."lt"::text, '')) as lt,
      nullif(btrim(coalesce(g."ejecutado", '')), '') as ejecutado
    from public."CnxDomAp" g
    join mapa m on m.nombre_hab is not distinct from g."nombre_hab"
                and m.cod_hab_con = round(g."cod_hab"::numeric)::int
    where m.hab_cod_hab = p_cod_hab
      and (
        not p_solo_rehab
        or g."ap_1" ilike 'A REHAB%'
        or g."alc_1" ilike 'A REHAB%'
        or g."ap_12_13" ilike 'A REHAB%'
        or g."alc_12" ilike 'A REHAB%'
        or g."obs" ilike '%REHAB%'
        or g."obs" ilike '%MEJOR%'
      )
    union all
    select
      'ALC'::text as servicio,
      btrim(coalesce(g."mz"::text, '')) as mz,
      btrim(coalesce(g."lt"::text, '')) as lt,
      nullif(btrim(coalesce(g."ejecutado", '')), '') as ejecutado
    from public."CnxDomAlc" g
    join mapa m on m.nombre_hab is not distinct from g."nombre_hab"
                and m.cod_hab_con = round(g."cod_hab"::numeric)::int
    where m.hab_cod_hab = p_cod_hab
      and (
        not p_solo_rehab
        or g."alc_12" ilike 'A REHAB%'
        or g."obs" ilike '%REHAB%'
        or g."obs_1" ilike '%REHAB%'
        or g."obs" = 'MEJORADO'
        or g."alc_12" = 'A MEJORAR'
      )
  ),
  lotes as (
    select
      mz,
      lt,
      bool_or(servicio = 'AP') as ap_presente,
      bool_or(servicio = 'ALC') as alc_presente,
      max(ejecutado) filter (where servicio = 'AP') as ap_ejecutado,
      max(ejecutado) filter (where servicio = 'ALC') as alc_ejecutado
    from cnx
    group by mz, lt
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'mz', l.mz,
    'lt', l.lt,
    'ap_ejecutado', l.ap_ejecutado,
    'alc_ejecutado', l.alc_ejecutado,
    'parcial', (l.ap_ejecutado is not null or l.alc_ejecutado is not null)
      and (l.ap_presente and l.ap_ejecutado is null or l.alc_presente and l.alc_ejecutado is null),
    'estado', case
      when l.ap_ejecutado is not null or l.alc_ejecutado is not null then 'EJECUTADO'
      else 'PENDIENTE'
    end
  ) order by l.mz,
    nullif(regexp_replace(l.lt, '[^0-9]', '', 'g'), '')::int nulls last,
    l.lt), '[]'::jsonb)
  into v_result
  from lotes l;

  return v_result;
end;
$fn$;

revoke all on function public.geoportal_habilitaciones_lotes(integer, boolean) from public;
grant execute on function public.geoportal_habilitaciones_lotes(integer, boolean) to anon, authenticated, service_role;
