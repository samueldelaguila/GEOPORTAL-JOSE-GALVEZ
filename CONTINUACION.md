# Continuacion del trabajo (GEOPORTAL)

## Estado actual (ya hecho)
- Dashboard interactivo creado en `web/index.html` (Leaflet + Esri World Imagery + Supabase RPC).
- Muestra usuarios/clientes AP/ALC con filtros por servicio, estado, distrito y busqueda (cliente, DNI, Mz, Lt, asentamiento).
- Campos visibles: cliente, DNI, Mz, Lt, servicio, estado (proyectado/rehabilitado/mejorado o a mejorar), distrito, asentamiento.
- SQL de soporte en `db/migrations/001_dashboard_usuarios.sql`:
  - `public.geoportal_usuarios_resumen()`
  - `public.geoportal_usuarios(p_servicio, p_estado, p_distrito, p_busqueda)`
- La migracion ya fue aplicada en la base Supabase (probada con publishable key).
- Visor original `geoportal.html` sigue funcionando (capas AP/ALC/estructuras/habilitaciones via `geoportal_layer`).

## Archivos clave
- `web/index.html` -> dashboard nuevo (usar este).
- `geoportal.html` -> visor anterior.
- `db/migrations/001_dashboard_usuarios.sql` -> funciones RPC del dashboard.
- `geoportal_rpc.sql` -> RPC original del visor.
- `DOCUMENTACION.md` -> contexto tecnico.
- `.env.local` -> credenciales locales (NO esta en Git).

## Como continuar en otra maquina (manana)
1. Clonar el repo:
   - `git clone https://github.com/samueldelaguila/geoportal-usuarios-dashboard.git`
   - `cd geoportal-usuarios-dashboard`
2. Restaurar credenciales locales (no viajan en Git):
   - copiar `.env.local` de forma segura a la raiz del proyecto, o recrearlo desde `.env.example`.
3. Levantar el dashboard localmente:
   - opcion Node: `npx serve web -l 3100`
   - opcion Python: `python -m http.server 3100 --directory web`
4. Abrir en navegador:
   - `http://localhost:3100`

## Como seguir desarrollando
- Cambios de UI/filtros/mapa: editar `web/index.html`.
- Cambios de datos/logica SQL: crear nueva migracion en `db/migrations/` (no editar la aplicada; agregar `002_...`).
- Aplicar SQL en Supabase (SQL editor o psql) antes de usar el cambio en frontend.
- Probar localmente y luego:
  - `git add .`
  - `git commit -m "describe el cambio"`
  - `git push`

## Notas importantes
- El frontend usa solo la publishable key de Supabase (publica). No poner secretos en `web/`.
- `.env.local` contiene credenciales privadas/locales y esta ignorado por Git.
- Los shapefiles pesados estan ignorados por Git; el dashboard consume datos desde Supabase.
- Si se necesita mover tambien datos locales/shapefiles a la otra maquina, copiarlos aparte (USB/carpeta compartida).
