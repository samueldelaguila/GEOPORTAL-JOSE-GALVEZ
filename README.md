# GEOPORTAL - Dashboard de usuarios (basico)

Geoportal basico/interactivo para visualizar usuarios (clientes) de conexiones domiciliarias de agua potable y alcantarillado.

## Que muestra
- Mapa interactivo (Leaflet + Esri World Imagery).
- Dashboard con filtros por servicio (AP/ALC), estado, distrito y busqueda (cliente/DNI/Mz/Lt/asentamiento).
- Tarjetas de resumen y tabla de detalle.
- Campos visibles: cliente, DNI, manzana (Mz), lote (Lt), servicio, estado (proyectado/rehabilitado), tipo de conexion, distrito y asentamiento.

## Criterio de estado (dashboard)
- **AP**: usa el campo `ap_1` (`PROYECTADO` / `REHABILITADO`).
- **ALC**: usa el campo `alc_12` (`PROYECTADO` / `REHABILITADO`).
- La tabla muestra **Tipo de conexion** (convencional/condominial/sin dato) desde `tipo_cnx`.

## Fuente de datos
- Supabase/PostGIS.
- RPC publicas (solo lectura, SECURITY DEFINER):
  - `public.geoportal_usuarios_resumen()`
  - `public.geoportal_usuarios(p_servicio, p_estado, p_distrito, p_busqueda)`

La migracion SQL esta en `db/migrations/001_dashboard_usuarios.sql`.

## Visor por capas (adicional)
- Archivo: `geoportal.html`
- Capas: `cnx_ap`, `cnx_alc`, `estructuras`, `habilitaciones` (visados).
- Al hacer clic en una habilitacion/visado se muestra el **codigo de habilitacion** y la **cantidad de conexiones** (`con_cnx`), ademas de distrito, lotes, viviendas y area.
- RPC: `public.geoportal_layer(p_layer, p_dignidad)` (SQL en `geoportal_rpc.sql`).

## Ejecucion local
Este proyecto es estatico (sin build).

1. Abrir una terminal en la carpeta del proyecto.
2. Levantar un servidor local:
   - Dashboard solo: `npx serve web -l 3100`  (o `python -m http.server 3100 --directory web`)
   - Proyecto completo (dashboard + visor): `npx serve . -l 3100` (o `python -m http.server 3100`)
3. Abrir:
   - Dashboard: `http://localhost:3100/web/` (o `http://localhost:3100` si serviste `web/`)
   - Visor por capas: `http://localhost:3100/geoportal.html`

> Nota: el frontend usa solo la `publishable key` de Supabase (publica). No incluir claves secretas en HTML/JS.

## Preparado para GitHub / despliegue
- `.gitignore` excluye `.env*`, datos locales, shapefiles/QGZ y archivos sensibles.
- `.env.example` documenta variables (sin secretos).
- Para publicar como sitio estatico se puede usar GitHub Pages/Vercel.

## Seguridad
- No commitear `sb_secret_*`, password de Postgres ni tokens.
- No subir `.env.local`.
- Si una credencial se expuso en chat/captura, rotarla de inmediato.
