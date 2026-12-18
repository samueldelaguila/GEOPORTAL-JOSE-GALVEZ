# Documentación del geoportal (Supabase + PostGIS)

Fecha: 2026-12-17  
Carpeta del proyecto: `E:\GEOPORTAL`

> Reaplicado después de que eliminaras el esquema `geo`. Estado verificado en la base:
> solo existen las tablas de `public` y la función `geoportal_layer`. Ya no hay capas de
> provincias, cantones, parroquias ni resultados electorales.

## 1. Lo que funcionó correctamente

### 1.1 Conexión directa a PostgreSQL/PostGIS

| Parámetro | Valor |
|---|---|
| Host | `aws-2-us-east-1.pooler.supabase.com` |
| Puerto | `6543` |
| Base de datos | `postgres` |
| Usuario | `postgres.lshyffpgnepbzaujxhjr` |
| Usuario efectivo | `postgres` |
| SSL | requerido (`rejectUnauthorized: false`) |

Versión confirmada:

```
PostgreSQL 17.12 on aarch64-unknown-linux-gnu
POSTGIS="3.3.7"  PGSQL="170"  GEOS="3.14.1"  PROJ="9.7.1"
```

### 1.2 API REST de Supabase

- Endpoint: `https://lshyffpgnepbzaujxhjr.supabase.co/rest/v1/`
- Con la **secret key** desde un entorno de servidor funciona la introspección OpenAPI.
- Con la **publishable key** las tablas `public` devuelven `permission denied ... TO anon`, porque tienen **RLS habilitado y no hay policies ni permisos SELECT** para `anon`/`authenticated`.
- Solución: una función RPC `SECURITY DEFINER`, que permite al navegador leer GeoJSON usando únicamente la clave publishable (pública por diseño).

### 1.3 RPC reaplicada

Archivo: `geoportal_rpc.sql` (aplicado nuevamente en la base de datos).

```sql
public.geoportal_layer(p_layer text, p_dignidad text default 'ALCALDE') → jsonb
```

- `SECURITY DEFINER`, con `search_path = public, extensions`.
- Devuelve siempre un `FeatureCollection` de GeoJSON.
- Lista blanca actual (4 capas): `cnx_ap`, `cnx_alc`, `estructuras`, `habilitaciones`.
- Cualquier otro valor devuelve una colección vacía.
- Permisos: `EXECUTE` para `anon`, `authenticated` y `service_role`.
- El parámetro `p_dignidad` se conserva solo por compatibilidad de firma; ya no se usa.

Pruebas con la publishable key:

| Capa | Entidades | Tamaño aprox. |
|---|---:|---:|
| `cnx_ap` | 2,826 | 1.5 MB |
| `cnx_alc` | 1,312 | 0.67 MB |
| `estructuras` | 50 | 26 KB |
| `habilitaciones` | 92 | 95 KB |

## 2. Filtro aplicado: conexiones domiciliarias rehabilitadas / mejoradas

Se mantienen **ambos criterios** sobre agua potable y alcantarillado.

### Agua potable — `public."CnxDomAp"` (2,826 registros)

```sql
"ap_1"      ilike 'A REHAB%'
or "alc_1"  ilike 'A REHAB%'
or "ap_12_13" ilike 'A REHAB%'
or "alc_12" ilike 'A REHAB%'
or "obs"    ilike '%REHAB%'
or "obs"    ilike '%MEJOR%'
```

### Alcantarillado — `public."CnxDomAlc"` (1,312 registros)

```sql
"alc_12" ilike 'A REHAB%'
or "obs" ilike '%REHAB%'
or "obs_1" ilike '%REHAB%'
or "obs" = 'MEJORADO'
or "alc_12" = 'A MEJORAR'
```

## 3. Inventario actual de la base

### Esquema `public`

| Tabla | Registros | Geometría |
|---|---:|---|
| `CnxDomAp` | 21,914 | MULTIPOLYGON, 4D, SRID 4326 |
| `CnxDomAlc` | 19,804 | MULTIPOLYGON, 4D, SRID 4326 |
| `Estructuras` | 50 | MULTIPOLYGON, SRID 4326 |
| `Habilitaciones` | 92 | MULTIPOLYGON, SRID 4326 |
| `schema_migraciones` | 3 | — |

Las cuatro tablas con geometría tienen **RLS habilitado**.

### Esquema `geo`

Eliminado por el usuario. Ya no existen `provincias`, `cantones`, `parroquias`, `territorios`, `resultados` ni las vistas `v_*`. El visor ya no las solicita.

### Funciones en `public`

- `geoportal_layer` — activa, usada por el visor.
- `geojson_cnx_dom_alc`, `geojson_cnx_dom_alc_page`, `geojson_habilitaciones` — siguen existiendo pero están **rotas** (referencian tablas antiguas que ya no existen). No fueron modificadas.
- `rls_auto_enable` — event trigger del proyecto.

## 4. Archivos entregados

| Archivo | Uso |
|---|---|
| `geoportal.html` | Visor Leaflet. Consulta Supabase por REST/RPC en tiempo real; no descarga shapefiles ni GeoJSON al equipo. |
| `geoportal_rpc.sql` | Definición de la función RPC aplicada. Respaldo para volver a aplicarla. |
| `DOCUMENTACION.md` | Este archivo. |

Los shapefiles existentes en la carpeta (`CNX_ALC_GEO`, `CNX_AP_GEO`, `Estructuras`, `Habilitaciones`, `Frentes`, `qgisproject.qgz`) **no fueron modificados ni usados como fuente** del visor.

## 5. Cómo usar el visor

1. Abrir `geoportal.html` en un navegador (requiere internet para Leaflet, teselas satelitales de Esri World Imagery y Supabase).
2. Por defecto se muestran **AP** y **ALC** filtradas y el mapa se ajusta a Lima.
3. Activar/desactivar **Estructuras** y **Habilitaciones** con el control de la derecha; al activarlas el mapa se centra en su extensión.
4. El botón **Zoom a las capas** ajusta el mapa a todas las capas visibles.
5. Clic en cualquier geometría muestra sus atributos.

### Verificación después de reaplicar

- RPC por publishable key: `cnx_ap (2826)`, `cnx_alc (1312)`, `estructuras (50)`, `habilitaciones (92)`, todas HTTP 200.
- Capas eliminadas (`provincias`, `ganadores`) devuelven `features: []` sin error.
- Navegador: carga inicial correcta, centro en Lima (zoom 14), sin errores en consola.
- Base satelital verificada: 100 teselas de `arcgisonline.com` cargadas, 0 solicitudes a OpenStreetMap.
- Al activar `estructuras` y `habilitaciones`, cargaron y el mapa ajustó su extensión; estado final:
  `cnx_ap (2826) · cnx_alc (1312) · estructuras (50) · habilitaciones (92)`.

### Simbología

| Capa | Criterio | Color |
|---|---|---|
| AP | Conexiones rehabilitables de agua | Azul (`#2b8cbe`) |
| ALC | A rehabilitar | Verde (`#31a354`) |
| ALC | Mejorado / a mejorar | Naranja (`#fdae6b`) |
| Estructuras | Severo / Moderada / Despreciable / sin dato | Rojo / naranja / amarillo / celeste |
| Habilitaciones | Distrito | Morado / lila / verde claro |

## 6. Consideraciones

- La **secret key no se guardó** en ningún archivo del proyecto; solo se usa temporalmente para administrar la base. Tampoco está en el HTML.
- La clave publishable sí está incluida en el HTML: es pública por diseño y es la correcta para navegador.
- No se alteró ningún dato de `public`; solo se actualizó la función RPC.
- Si se necesita exponer las tablas crudas por REST con la publishable key, habría que crear policies RLS o conceder SELECT a `anon`. El enfoque RPC evita cambiar la seguridad de las tablas.
- La base cartográfica es **Esri World Imagery** (satelital). Se quitó OpenStreetMap porque no se visualizaba en el navegador.
