# GEOPORTAL - Dashboard de usuarios (basico)

Geoportal basico/interactivo para visualizar usuarios (clientes) de conexiones domiciliarias de agua potable y alcantarillado.

## Que muestra
- Mapa interactivo (Leaflet + Esri World Imagery).
- Dashboard con filtros por servicio (AP/ALC), estado, distrito y busqueda (cliente/DNI/Mz/Lt/asentamiento).
- Tarjetas de resumen y tabla de detalle.
- Campos visibles: cliente, DNI, manzana (Mz), lote (Lt), servicio, estado (proyectado/rehabilitado/mejorado a mejorar), distrito y asentamiento.

## Fuente de datos
- Supabase/PostGIS.
- RPC publicas (solo lectura, SECURITY DEFINER):
  - `public.geoportal_usuarios_resumen()`
  - `public.geoportal_usuarios(p_servicio, p_estado, p_distrito, p_busqueda)`

La migracion SQL esta en `db/migrations/001_dashboard_usuarios.sql`.

## Ejecucion local
Este dashboard es un sitio estatico (`web/index.html`).

1. Abrir una terminal en la carpeta del proyecto.
2. Levantar un servidor local (ejemplo):
   - `npx serve web -l 3100`
   - o `python -m http.server 3100 --directory web`
3. Abrir: `http://localhost:3100`

> Nota: el frontend usa solo la `publishable key` de Supabase (publica). No incluir claves secretas en `web/`.

## Preparado para GitHub / despliegue
- `.gitignore` excluye `.env*`, datos locales y archivos sensibles.
- `.env.example` documenta variables (sin secretos).
- Para publicar como sitio estatico se puede usar GitHub Pages/Vercel apuntando a `web/`.

## Seguridad
- No commitear `sb_secret_*`, password de Postgres ni tokens.
- Si una credencial se expuso en chat/captura, rotarla de inmediato.
