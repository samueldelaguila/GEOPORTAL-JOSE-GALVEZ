-- geoportal_rpc.sql
-- Funcion unica de lectura para el geoportal.
-- Se ejecuta como postgres (security definer) y solo devuelve GeoJSON de capas
-- permitidas, por lo que funciona con la clave publishable (anon) desde el navegador.
-- Las capas se leen directamente desde Supabase; no se descargan archivos.
-- El esquema geo fue eliminado por el usuario, por lo que solo quedan las
-- capas del esquema public (Lima).

create or replace function public.geoportal_layer(
  p_layer text,
  p_dignidad text default 'ALCALDE'
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $fn$
declare
  v_features jsonb;
begin
  case p_layer

    -- Agua potable: conexiones domesticas REHABILITADAS y PROYECTADAS (segun ap_1)
    -- Criterio alineado con public.geoportal_usuarios (dashboard):
    --   AP/ALC se clasifican por ap_1 / alc_12 en REHABILITADO o PROYECTADO.
    when 'cnx_ap' then
      with hab as (
        select
          round(h."cod_hab"::numeric)::int as cod_hab,
          h."name",
          translate(upper(btrim(regexp_replace(coalesce(h."driven01", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_d1,
          translate(upper(btrim(regexp_replace(coalesce(h."driven02", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_d2,
          translate(upper(btrim(regexp_replace(coalesce(regexp_replace(h."name", '^[0-9]+[.) -]*', ''), ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_name
        from public."Habilitaciones" h
      )
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'type', 'Feature',
          'geometry', extensions.st_asgeojson(extensions.st_force2d(g."geom"))::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
            'cod_hab', coalesce(hc.cod_hab, hn.cod_hab, hs.cod_hab, nullif(round(coalesce(g."cod_hab", 0)::numeric)::int, 0), 0),
            'nombre_hab', coalesce(nullif(btrim(g."nombre_hab"), ''), hc."name", hn."name", hs."name", nullif(btrim(g."nombre_ah"), '')),
            'mz', g."mz",
            'lt', g."lt",
            'nombre_ah', g."nombre_ah",
            'distrito', g."distrito",
            'estado', case
              when coalesce(g."ap_1",'') ilike '%REHAB%' then 'REHABILITADO'
              when coalesce(g."ap_1",'') ilike '%PROYECT%' then 'PROYECTADO'
              else 'OTRO'
            end,
            'ap_1', g."ap_1",
            'alc_1', g."alc_1",
            'ap_12_13', g."ap_12_13",
            'alc_12', g."alc_12",
            'tipo_cnx', g."tipo_cnx",
            'ejecutado', g."ejecutado",
            'apto', g."apto",
            'habitado', g."habitado"
          )
        )
      ), '[]'::jsonb)
      into v_features
      from public."CnxDomAp" g
      left join lateral (
        select h.cod_hab, h."name"
        from hab h
        where round(coalesce(g."cod_hab", 0)::numeric)::int <> 0
          and h.cod_hab = round(g."cod_hab"::numeric)::int
        limit 1
      ) hc on true
      left join lateral (
        select h.cod_hab, h."name"
        from hab h
        where hc.cod_hab is null
          and coalesce(btrim(g."nombre_hab"), '') <> ''
          and translate(upper(btrim(regexp_replace(coalesce(g."nombre_hab", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') in (h.n_d1, h.n_d2, h.n_name)
        limit 1
      ) hn on true
      left join lateral (
        select round(h."cod_hab"::numeric)::int as cod_hab, h."name"
        from public."Habilitaciones" h
        where hc.cod_hab is null and hn.cod_hab is null
          and extensions.st_intersects(extensions.st_pointonsurface(extensions.st_force2d(g."geom")), h."geom")
        limit 1
      ) hs on true
      where g."geom" is not null
        and (
             coalesce(g."ap_1",'') ilike '%REHAB%'
          or coalesce(g."ap_1",'') ilike '%PROYECT%'
        );

    -- Alcantarillado: conexiones domesticas REHABILITADAS y PROYECTADAS (segun alc_12)
    when 'cnx_alc' then
      with hab as (
        select
          round(h."cod_hab"::numeric)::int as cod_hab,
          h."name",
          translate(upper(btrim(regexp_replace(coalesce(h."driven01", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_d1,
          translate(upper(btrim(regexp_replace(coalesce(h."driven02", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_d2,
          translate(upper(btrim(regexp_replace(coalesce(regexp_replace(h."name", '^[0-9]+[.) -]*', ''), ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') as n_name
        from public."Habilitaciones" h
      )
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'type', 'Feature',
          'geometry', extensions.st_asgeojson(extensions.st_force2d(g."geom"))::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
            'cod_hab', coalesce(hc.cod_hab, hn.cod_hab, hs.cod_hab, nullif(round(coalesce(g."cod_hab", 0)::numeric)::int, 0), 0),
            'nombre_hab', coalesce(nullif(btrim(g."nombre_hab"), ''), hc."name", hn."name", hs."name", nullif(btrim(g."nombre_ah"), '')),
            'mz', g."mz",
            'lt', g."lt",
            'nombre_ah', g."nombre_ah",
            'distrito', g."distrito",
            'estado', case
              when coalesce(g."alc_12",'') ilike '%REHAB%' then 'REHABILITADO'
              when coalesce(g."alc_12",'') ilike '%PROYECT%' then 'PROYECTADO'
              else 'OTRO'
            end,
            'alc_12', g."alc_12",
            'obs', g."obs",
            'obs_1', g."obs_1",
            'tipo_cnx', g."tipo_cnx",
            'ejecutado', g."ejecutado",
            'apto', g."apto",
            'habitado', g."habitado"
          )
        )
      ), '[]'::jsonb)
      into v_features
      from public."CnxDomAlc" g
      left join lateral (
        select h.cod_hab, h."name"
        from hab h
        where round(coalesce(g."cod_hab", 0)::numeric)::int <> 0
          and h.cod_hab = round(g."cod_hab"::numeric)::int
        limit 1
      ) hc on true
      left join lateral (
        select h.cod_hab, h."name"
        from hab h
        where hc.cod_hab is null
          and coalesce(btrim(g."nombre_hab"), '') <> ''
          and translate(upper(btrim(regexp_replace(coalesce(g."nombre_hab", ''), '[^A-Za-z0-9ÁÉÍÓÚÑáéíóúñ]+', ' ', 'g'))), 'ÁÉÍÓÚÑÜ', 'AEIOUNU') in (h.n_d1, h.n_d2, h.n_name)
        limit 1
      ) hn on true
      left join lateral (
        select round(h."cod_hab"::numeric)::int as cod_hab, h."name"
        from public."Habilitaciones" h
        where hc.cod_hab is null and hn.cod_hab is null
          and extensions.st_intersects(extensions.st_pointonsurface(extensions.st_force2d(g."geom")), h."geom")
        limit 1
      ) hs on true
      where g."geom" is not null
        and (
             coalesce(g."alc_12",'') ilike '%REHAB%'
          or coalesce(g."alc_12",'') ilike '%PROYECT%'
        );

    when 'estructuras' then
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'type', 'Feature',
          'geometry', extensions.st_asgeojson(g."geom")::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
            'nombre', g."nombre",
            'name', g."name",
            'kml_folder', g."kml_folder",
            'semaforo', g."semaforo",
            'tipo_trab', g."tipo_trab",
            'area', g."area",
            'nc_m', g."nc_m",
            'calicata', g."calicata"
          )
        )
      ), '[]'::jsonb)
      into v_features
      from public."Estructuras" g
      where g."geom" is not null;

    when 'habilitaciones' then
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'type', 'Feature',
          'geometry', extensions.st_asgeojson(g."geom")::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
            'name', g."name",
            'cod_hab', g."cod_hab",
            'distrito', g."distrito",
            'tot_lt', g."tot_lt",
            'num_vis', g."num_vis",
            'avance', g."avance",
            'area_m2', g."area_m2",
            'con_cnx', g."con_cnx"
          )
        )
      ), '[]'::jsonb)
      into v_features
      from public."Habilitaciones" g
      where g."geom" is not null;

    when 'frentes' then
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'type', 'Feature',
          'geometry', extensions.st_asgeojson(extensions.st_force2d(g."geom"))::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
            'objectid', g."objectid",
            'nombre', g."nombre"
          )
        )
      ), '[]'::jsonb)
      into v_features
      from public."Frentes" g
      where g."geom" is not null;

    else
      v_features := '[]'::jsonb;
  end case;

  return jsonb_build_object('type', 'FeatureCollection', 'features', v_features);
end;
$fn$;

revoke all on function public.geoportal_layer(text, text) from public;
grant execute on function public.geoportal_layer(text, text) to anon, authenticated, service_role;
