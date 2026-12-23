-- 002_habilitaciones_avance.sql
-- Avance de ejecucion por habilitacion (visado), calculado en Supabase/PostGIS.
-- Fuente unica: public."CnxDomAp", public."CnxDomAlc" y public."Habilitaciones".
-- Refleja directamente las actualizaciones hechas por PostGIS, sin shapefiles ni
-- calculos en el navegador.
--
-- Criterio:
--   * "ejecutado" no vacio = conexion ejecutada (contiene la semana de ejecucion);
--     vacio = pendiente de ejecutar.
--   * Enlace con la habilitacion: "nombre_hab" (nombre de la habilitacion del lote)
--     y "cod_hab" (codigo numerico). Se usa cod_hab cuando es valido y, si no,
--     se recupera por coincidencia normalizada de "nombre_hab" contra
--     "driven01" / "driven02" / "name" de "Habilitaciones".
--   * Lote = combinacion ("mz", "lt"). Un lote se considera ejecutado si tiene
--     al menos una conexion AP/ALC con "ejecutado" no vacio.
--   * p_solo_rehab = false (defecto): todas las conexiones de la habilitacion.
--     p_solo_rehab = true: solo el subconjunto rehabilitacion/mejora del visor.
--   * "distrito" se adopta desde los lotes/conexiones (campo distrito de CnxDomAp/Alc),
--     por mayoria, ya que el analisis espacial confirmo que ese registro es el correcto.
--   * El campo "avance" almacenado en "Habilitaciones" NO se usa (esta obsoleto).

create or replace function public.geoportal_habilitaciones_resumen(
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
      h."tot_lt",
      h."con_cnx",
      translate(upper(btrim(regexp_replace(coalesce(h."driven01", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ ]+', ' ', 'g'))), 'ÁÉÍÓÚÑ', 'AEIOUN') as n_d1,
      translate(upper(btrim(regexp_replace(coalesce(h."driven02", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ ]+', ' ', 'g'))), 'ÁÉÍÓÚÑ', 'AEIOUN') as n_d2,
      translate(upper(btrim(regexp_replace(coalesce(regexp_replace(h."name", '^[0-9]+[.) -]*', ''), ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ ]+', ' ', 'g'))), 'ÁÉÍÓÚÑ', 'AEIOUN') as n_name
    from public."Habilitaciones" h
  ),
  pares as (
    select distinct
      g."nombre_hab" as nombre_hab,
      round(g."cod_hab"::numeric)::int as cod_hab_con,
      translate(upper(btrim(regexp_replace(coalesce(g."nombre_hab", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ ]+', ' ', 'g'))), 'ÁÉÍÓÚÑ', 'AEIOUN') as n_nh
    from public."CnxDomAp" g
    union
    select distinct
      g."nombre_hab",
      round(g."cod_hab"::numeric)::int,
      translate(upper(btrim(regexp_replace(coalesce(g."nombre_hab", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ ]+', ' ', 'g'))), 'ÁÉÍÓÚÑ', 'AEIOUN')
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
      m.hab_cod_hab,
      'AP'::text as servicio,
      btrim(coalesce(g."mz"::text, '')) || '|' || btrim(coalesce(g."lt"::text, '')) as lote,
      (nullif(btrim(coalesce(g."ejecutado", '')), '') is not null) as ejecutado,
      nullif(btrim(coalesce(g."distrito", '')), '') as distrito
    from public."CnxDomAp" g
    join mapa m on m.nombre_hab is not distinct from g."nombre_hab"
                and m.cod_hab_con = round(g."cod_hab"::numeric)::int
    where m.hab_cod_hab is not null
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
      m.hab_cod_hab,
      'ALC'::text as servicio,
      btrim(coalesce(g."mz"::text, '')) || '|' || btrim(coalesce(g."lt"::text, '')) as lote,
      (nullif(btrim(coalesce(g."ejecutado", '')), '') is not null) as ejecutado,
      nullif(btrim(coalesce(g."distrito", '')), '') as distrito
    from public."CnxDomAlc" g
    join mapa m on m.nombre_hab is not distinct from g."nombre_hab"
                and m.cod_hab_con = round(g."cod_hab"::numeric)::int
    where m.hab_cod_hab is not null
      and (
        not p_solo_rehab
        or g."alc_12" ilike 'A REHAB%'
        or g."obs" ilike '%REHAB%'
        or g."obs_1" ilike '%REHAB%'
        or g."obs" = 'MEJORADO'
        or g."alc_12" = 'A MEJORAR'
      )
  ),
  dist_moda as (
    select hab_cod_hab, distrito
    from (
      select hab_cod_hab, distrito, count(*) as n,
             row_number() over (partition by hab_cod_hab order by count(*) desc, distrito asc) as rn
      from cnx
      where distrito is not null
      group by hab_cod_hab, distrito
    ) s
    where rn = 1
  ),
  agg as (
    select
      h.cod_hab,
      h."tot_lt",
      h."con_cnx",
      count(c.servicio) filter (where c.servicio = 'AP') as ap_total,
      count(c.servicio) filter (where c.servicio = 'AP' and c.ejecutado) as ap_ejec,
      count(c.servicio) filter (where c.servicio = 'ALC') as alc_total,
      count(c.servicio) filter (where c.servicio = 'ALC' and c.ejecutado) as alc_ejec,
      count(distinct c.lote) as lotes_total,
      count(distinct c.lote) filter (where c.ejecutado) as lotes_ejec
    from hab h
    left join cnx c on c.hab_cod_hab = h.cod_hab
    group by h.cod_hab, h."tot_lt", h."con_cnx"
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'cod_hab', a.cod_hab,
    'distrito', dm.distrito,
    'tot_lt', a."tot_lt",
    'con_cnx', a."con_cnx",
    'lotes_total', a.lotes_total,
    'lotes_ejecutados', a.lotes_ejec,
    'lotes_pendientes', a.lotes_total - a.lotes_ejec,
    'pct_avance', case when a.lotes_total > 0
      then round(a.lotes_ejec::numeric / a.lotes_total * 100, 1) else null end,
    'ap_total', a.ap_total,
    'ap_ejecutados', a.ap_ejec,
    'ap_pendientes', a.ap_total - a.ap_ejec,
    'pct_ap', case when a.ap_total > 0
      then round(a.ap_ejec::numeric / a.ap_total * 100, 1) else null end,
    'alc_total', a.alc_total,
    'alc_ejecutados', a.alc_ejec,
    'alc_pendientes', a.alc_total - a.alc_ejec,
    'pct_alc', case when a.alc_total > 0
      then round(a.alc_ejec::numeric / a.alc_total * 100, 1) else null end,
    'cnx_total', a.ap_total + a.alc_total,
    'cnx_ejecutadas', a.ap_ejec + a.alc_ejec,
    'cnx_pendientes', (a.ap_total + a.alc_total) - (a.ap_ejec + a.alc_ejec),
    'pct_cnx', case when (a.ap_total + a.alc_total) > 0
      then round((a.ap_ejec + a.alc_ejec)::numeric / (a.ap_total + a.alc_total) * 100, 1) else null end
  ) order by a.cod_hab), '[]'::jsonb)
  into v_result
  from agg a
  left join dist_moda dm on dm.hab_cod_hab = a.cod_hab;

  return v_result;
end;
$fn$;

revoke all on function public.geoportal_habilitaciones_resumen(boolean) from public;
grant execute on function public.geoportal_habilitaciones_resumen(boolean) to anon, authenticated, service_role;
