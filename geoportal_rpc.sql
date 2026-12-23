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
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'type', 'Feature',
          'geometry', extensions.st_asgeojson(extensions.st_force2d(g."geom"))::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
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
      where g."geom" is not null
        and (
             coalesce(g."ap_1",'') ilike '%REHAB%'
          or coalesce(g."ap_1",'') ilike '%PROYECT%'
        );

    -- Alcantarillado: conexiones domesticas REHABILITADAS y PROYECTADAS (segun alc_12)
    when 'cnx_alc' then
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'type', 'Feature',
          'geometry', extensions.st_asgeojson(extensions.st_force2d(g."geom"))::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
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
