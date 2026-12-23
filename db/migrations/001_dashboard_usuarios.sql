-- 001_dashboard_usuarios.sql
-- RPC para dashboard de usuarios (clientes) AP/ALC.
-- Devuelve GeoJSON con campos de identificacion y clasificacion de estado.
-- Ejecutar en Supabase (SQL editor) o por psql.

create or replace function public.geoportal_usuarios(
  p_servicio text default 'AP',        -- 'AP' | 'ALC' | 'AMBOS'
  p_estado   text default 'TODOS',     -- 'PROYECTADO' | 'REHABILITADO' | 'TODOS'
  p_distrito text default 'TODOS',
  p_busqueda text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $fn$
declare
  v_features jsonb := '[]'::jsonb;
  v_busqueda text := trim(coalesce(p_busqueda,''));
begin
  if p_servicio in ('AP','AMBOS') then
    v_features := v_features || coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'type','Feature',
          'geometry', extensions.st_asgeojson(extensions.st_pointonsurface(extensions.st_force2d(g."geom")))::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
            'servicio', 'AP',
            'mz', g."mz",
            'lt', g."lt",
            'cliente', g."nombre_ben",
            'dni', g."dni",
            'asentamiento', g."nombre_ah",
            'distrito', g."distrito",
            'estado', case
              when coalesce(g."ap_1",'') ilike '%REHAB%' then 'REHABILITADO'
              when coalesce(g."ap_1",'') ilike '%PROYECT%' then 'PROYECTADO'
              else 'OTRO'
            end,
            'detalle_estado', coalesce(nullif(g."ap_1",''), nullif(g."ap_12_13",''), nullif(g."obs",''), ''),
            'tipo_conexion', case
              when upper(coalesce(trim(g."tipo_cnx"),'')) like '%CONDOM%' then 'CONDOMINIAL'
              when upper(coalesce(trim(g."tipo_cnx"),'')) like '%CONVEN%' then 'CONVENCIONAL'
              else 'SIN DATO'
            end,
            'ejecutado', g."ejecutado",
            'apto', g."apto",
            'habitado', g."habitado"
          )
        )
      )
      from public."CnxDomAp" g
      where g."geom" is not null
        and (p_distrito = 'TODOS' or g."distrito" = p_distrito)
        and (
          v_busqueda = ''
          or coalesce(g."nombre_ben",'') ilike '%'||v_busqueda||'%'
          or coalesce(g."dni",'') ilike '%'||v_busqueda||'%'
          or coalesce(g."mz",'') ilike '%'||v_busqueda||'%'
          or coalesce(g."lt"::text,'') ilike '%'||v_busqueda||'%'
          or coalesce(g."nombre_ah",'') ilike '%'||v_busqueda||'%'
        )
        and (
          p_estado = 'TODOS'
          or (p_estado = 'REHABILITADO' and coalesce(g."ap_1",'') ilike '%REHAB%')
          or (p_estado = 'PROYECTADO' and coalesce(g."ap_1",'') ilike '%PROYECT%')
        )
        -- por defecto mostrar foco del usuario: proyectado/rehabilitado (segun ap_1)
        and (
          p_estado <> 'TODOS'
          or coalesce(g."ap_1",'') ilike '%PROYECT%'
          or coalesce(g."ap_1",'') ilike '%REHAB%'
        )
    ), '[]'::jsonb);
  end if;

  if p_servicio in ('ALC','AMBOS') then
    v_features := v_features || coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'type','Feature',
          'geometry', extensions.st_asgeojson(extensions.st_pointonsurface(extensions.st_force2d(g."geom")))::jsonb,
          'properties', jsonb_build_object(
            'gid', g."gid",
            'servicio', 'ALC',
            'mz', g."mz",
            'lt', g."lt",
            'cliente', g."nombre_ben",
            'dni', g."dni",
            'asentamiento', g."nombre_ah",
            'distrito', g."distrito",
            'estado', case
              when coalesce(g."alc_12",'') ilike '%REHAB%' then 'REHABILITADO'
              when coalesce(g."alc_12",'') ilike '%PROYECT%' then 'PROYECTADO'
              else 'OTRO'
            end,
            'detalle_estado', coalesce(nullif(g."alc_12",''), nullif(g."obs",''), nullif(g."obs_1",''), ''),
            'tipo_conexion', case
              when upper(coalesce(trim(g."tipo_cnx"),'')) like '%CONDOM%' then 'CONDOMINIAL'
              when upper(coalesce(trim(g."tipo_cnx"),'')) like '%CONVEN%' then 'CONVENCIONAL'
              else 'SIN DATO'
            end,
            'ejecutado', g."ejecutado",
            'apto', g."apto",
            'habitado', g."habitado"
          )
        )
      )
      from public."CnxDomAlc" g
      where g."geom" is not null
        and (p_distrito = 'TODOS' or g."distrito" = p_distrito)
        and (
          v_busqueda = ''
          or coalesce(g."nombre_ben",'') ilike '%'||v_busqueda||'%'
          or coalesce(g."dni",'') ilike '%'||v_busqueda||'%'
          or coalesce(g."mz",'') ilike '%'||v_busqueda||'%'
          or coalesce(g."lt"::text,'') ilike '%'||v_busqueda||'%'
          or coalesce(g."nombre_ah",'') ilike '%'||v_busqueda||'%'
        )
        and (
          p_estado = 'TODOS'
          or (p_estado = 'REHABILITADO' and coalesce(g."alc_12",'') ilike '%REHAB%')
          or (p_estado = 'PROYECTADO' and coalesce(g."alc_12",'') ilike '%PROYECT%')
        )
        and (
          p_estado <> 'TODOS'
          or coalesce(g."alc_12",'') ilike '%PROYECT%'
          or coalesce(g."alc_12",'') ilike '%REHAB%'
        )
    ), '[]'::jsonb);
  end if;

  return jsonb_build_object('type','FeatureCollection','features',coalesce(v_features,'[]'::jsonb));
end;
$fn$;

-- Resumen para tarjetas/filtros del dashboard (liviano, sin geometria)
create or replace function public.geoportal_usuarios_resumen()
returns jsonb
language sql
security definer
set search_path = public, extensions
as $$
  with ap as (
    select
      'AP'::text as servicio,
      nullif(trim(distrito),'') as distrito,
      case
        when coalesce("ap_1",'') ilike '%REHAB%' then 'REHABILITADO'
        when coalesce("ap_1",'') ilike '%PROYECT%' then 'PROYECTADO'
        else 'OTRO'
      end as estado
    from public."CnxDomAp"
  ),
  alc as (
    select
      'ALC'::text as servicio,
      nullif(trim(distrito),'') as distrito,
      case
        when coalesce("alc_12",'') ilike '%REHAB%' then 'REHABILITADO'
        when coalesce("alc_12",'') ilike '%PROYECT%' then 'PROYECTADO'
        else 'OTRO'
      end as estado
    from public."CnxDomAlc"
  ),
  u as (select * from ap union all select * from alc)
  select jsonb_build_object(
    'total', (select count(*) from u),
    'por_estado', (select coalesce(jsonb_agg(jsonb_build_object('estado',estado,'n',n) order by n desc), '[]'::jsonb) from (select estado,count(*)::int n from u group by estado) s),
    'por_servicio_estado', (select coalesce(jsonb_agg(jsonb_build_object('servicio',servicio,'estado',estado,'n',n) order by servicio, n desc), '[]'::jsonb) from (select servicio,estado,count(*)::int n from u group by servicio,estado) s),
    'por_distrito', (select coalesce(jsonb_agg(jsonb_build_object('distrito',distrito,'n',n) order by n desc), '[]'::jsonb) from (select distrito,count(*)::int n from u group by distrito) s),
    'distritos', (select coalesce(jsonb_agg(distrito order by distrito), '[]'::jsonb) from (select distinct distrito from u) s)
  );
$$;

revoke all on function public.geoportal_usuarios(text,text,text,text) from public;
grant execute on function public.geoportal_usuarios(text,text,text,text) to anon, authenticated, service_role;
revoke all on function public.geoportal_usuarios_resumen() from public;
grant execute on function public.geoportal_usuarios_resumen() to anon, authenticated, service_role;
