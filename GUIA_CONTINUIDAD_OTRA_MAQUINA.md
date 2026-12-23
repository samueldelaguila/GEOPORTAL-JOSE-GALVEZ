# Guía de continuidad — GEOPORTAL v2 (otra máquina)

**Fecha de corte:** 2026-12-22  
**Carpeta origen (raíz del proyecto):** `E:\GEOPORTALv2\GEOPORTALv2` (está anidada dentro de `E:\GEOPORTALv2`)  
**Repo GitHub:** `https://github.com/samueldelaguila/geoportal-usuarios-dashboard.git` (rama `main`)  
**Supabase:** `https://lshyffpgnepbzaujxhjr.supabase.co`  

> **Regla de oro:** primero validamos en local contigo; recién después de tu confirmación se revisa `git status` / `git diff` y se sube a GitHub. **Nunca** se sube `.env.local` ni secretos.

---

## 0) Resumen rápido

| Ítem | Valor |
|---|---|
| Dashboard | `http://localhost:3100/web/` (`web/index.html`) |
| Visor por capas | `http://localhost:3100/geoportal.html` (`geoportal.html`) |
| Servidor local (PowerShell con política restrictiva) | `& "C:\Program Files\nodejs\npx.cmd" --yes serve . -l 3100` |
| Servidor local (CMD / otra máquina sin bloqueo) | `npx serve . -l 3100` o `python -m http.server 3100` |
| Fuente de datos | 100 % Supabase/PostGIS vía RPC con **publishable key**; sin shapefiles ni GeoJSON locales en el navegador |
| Estado Git | Último commit remoto conocido `76ad905b93ca10fe102172604a78aec0e86942c2`; **hay cambios locales pendientes de commit/push** |

---

## 1) Qué está implementado al corte

### Dashboard de usuarios (`web/index.html`)
- 8,586 registros: 7,297 proyectados + 1,289 rehabilitados (criterio `ap_1` / `alc_12`).
- Filtros: servicio (AP/ALC/Ambos), estado (Proyectado/Rehabilitado/Todos), distrito, búsqueda (cliente/DNI/Mz/Lt/asentamiento).
- Columnas: cliente, DNI, Mz, Lt, servicio, estado, **tipo de conexión**, distrito, asentamiento.
- Tarjetas de resumen + tabla (hoy limitada a las primeras 500 filas); "Distritos (total base): 4".

### Visor por capas (`geoportal.html`)
- Capas: **AP**, **ALC**, **Estructuras**, **Habilitaciones (Visados)**.
- AP y ALC muestran **rehabilitadas y proyectadas** (`ap_1 ilike '%REHAB%' OR '%PROYECT%'`; `alc_12 ilike '%REHAB%' OR '%PROYECT%'`), alineado con el dashboard: **8,586 AP + 5,496 ALC**. Se añadió el campo `estado` a cada feature.
- Simbología: azul/verde intenso = rehabilitada; claro = proyectada (leyenda actualizada). Popup de conexiones muestra **Estado** y **Ejecutado**.
- Renderizado Canvas (`preferCanvas: true`) para manejar los 14,082 polígonos. Mientras *Habilitaciones (Visados)* está activa, su clic tiene prioridad para que siempre abra el popup de avance; al desactivarla vuelven a ser clicables las conexiones.
- **Popup de Habilitaciones (Visados)** (todo calculado en Supabase/PostGIS):
  - Datos del visado: código, nombre, distrito, lotes del visado (`tot_lt`), viviendas, área, conexiones (registro).
  - **Avance de ejecución**: barra + lotes ejecutados / pendientes y `%`, desglose AP y ALC, conexiones ejecutadas / total.
  - **Listado completo de TODOS los lotes `Mz/Lt`** de la habilitación, ejecutados o no, con `EJECUTADO` / `PENDIENTE`, semana de AP y ALC, y botones **Todos / Ejecutados / Pendientes**.
  - Si `tot_lt` difiere de los lotes con registro en AP/ALC, se muestra una nota aclarando sobre cuál se calcula el `%`.

### Criterios de datos (importante)
- **`ejecutado` no vacío** = semana de ejecución (ej. `S58`, `S105`) → conexión **ejecutada**; **vacío** → **pendiente**.
- Enlace de conexiones con habilitación: **`nombre_hab`** (normalizado contra `driven01` / `driven02` / `name` de `Habilitaciones`) y **`cod_hab`** como apoyo numérico.
- **Lote** = combinación `mz|lt`; se considera ejecutado si tiene al menos una conexión AP/ALC con `ejecutado` no vacío.
- El campo `AVANCE` almacenado en `Habilitaciones` **no se usa** (está obsoleto: siempre `37 / tot_lt * 100`).

---

## 2) Archivos clave y funciones RPC en Supabase

| Archivo | Función / rol | Estado |
|---|---|---|
| `web/index.html` | Dashboard principal | Local modificado (pendiente de push) |
| `geoportal.html` | Visor por capas, popups de avance y lotes | Local modificado (pendiente de push) |
| `geoportal_rpc.sql` | `public.geoportal_layer(p_layer, p_dignidad)` | **Reaplicado en Supabase** (filtro rehab + proyectado, campo `estado`) |
| `db/migrations/001_dashboard_usuarios.sql` | `geoportal_usuarios`, `geoportal_usuarios_resumen` | Aplicado previamente |
| `db/migrations/002_habilitaciones_avance.sql` | `geoportal_habilitaciones_resumen(p_solo_rehab boolean default false)` | **Aplicado en Supabase** (resumen por habilitación) |
| `db/migrations/003_habilitaciones_lotes.sql` | `geoportal_habilitaciones_lotes(p_cod_hab integer, p_solo_rehab boolean default false)` | **Aplicado en Supabase** (detalle de todos los lotes) |
| `.env.example` | Plantilla de variables, sin secretos | Versionable |
| `.env.local` | Credenciales locales (PG + Supabase) | **NO subir a Git ni compartir** |
| `.gitignore` | Excluye `.env.*`, shapefiles, QGZ, `GUIA_GEOPORTAL*.md` | Versionable |

Todas las RPC son `SECURITY DEFINER` de solo lectura con `EXECUTE` para `anon`, `authenticated` y `service_role`; el navegador usa solo la **publishable key**.

Si en la otra máquina la base es nueva o no se reflejan los cambios, aplicar **en este orden** en el SQL Editor de Supabase:
1. `db/migrations/001_dashboard_usuarios.sql`
2. `geoportal_rpc.sql`
3. `db/migrations/002_habilitaciones_avance.sql`
4. `db/migrations/003_habilitaciones_lotes.sql`

---

## 3) Descargar / llevar la carpeta a otra máquina

### Opción A — Copia exacta del estado actual (recomendada mientras haya cambios sin subir a GitHub)
1. No Zipees todo `E:\GEOPORTALv2` si solo quieres el proyecto: la raíz es **`E:\GEOPORTALv2\GEOPORTALv2`**.
2. Excluye archivos sensibles y pesados: `.env.local`, `.git`, `capas/`, `respaldos/`, `node_modules/`, `*.shp`, `*.dbf`, `*.shx`, `*.prj`, `*.qgz`, `*.lock`, `*.sr.lock` y temporales.
3. Ejemplo en PowerShell para generar un ZIP limpio:

```powershell
$src = 'E:\GEOPORTALv2\GEOPORTALv2'
$tmp = 'C:\Temp\GEOPORTALv2_export'
$zip = 'C:\Temp\GEOPORTALv2_2026-12-22.zip'
robocopy $src $tmp /E /XD .git capas respaldos node_modules /XF .env.local *.shp *.dbf *.shx *.prj *.qgz *.lock *.sr.lock
Compress-Archive -Path "$tmp\*" -DestinationPath $zip -Force
```

> `robocopy` devuelve códigos 0–7 cuando termina correctamente (no es error).

4. Copia el ZIP por USB/disco/canal seguro y descomprímelo en una ruta corta, ej. `C:\Proyectos\GEOPORTALv2`.
5. Si la otra máquina necesita credenciales locales, copia **`.env.local` por separado por canal seguro** (nunca dentro de un ZIP compartido ni en Git) o créalo con datos propios siguiendo `.env.example`.

### Opción B — Desde GitHub (cuando los cambios ya estén subidos)

```bash
git clone https://github.com/samueldelaguila/geoportal-usuarios-dashboard.git
cd geoportal-usuarios-dashboard
git pull origin main
```

Luego restaura `.env.local` localmente (fuera del repo) según `.env.example`.

### Git en la otra máquina (y en esta)
- En **esta máquina** `git` no está en PATH (`'git' no se reconoce...`), aunque `.git\config` ya tiene `origin`. En la otra máquina instala **Git for Windows** y comprueba `git --version`; si sigue sin reconocerse, agrega `C:\Program Files\Git\bin` al PATH o invoca `"C:\Program Files\Git\bin\git.exe"`.
- Configura identidad y autenticación (HTTPS con PAT o SSH). **No guardes tokens dentro de la carpeta del proyecto.**

---

## 4) Levantar el proyecto en local

**Requisitos:** Node.js o Python 3, navegador (Chrome/Edge), internet (tiles Esri + Supabase).

En la raíz del proyecto (`GEOPORTALv2`), abre una terminal:

```powershell
# PowerShell en esta máquina (npx.ps1 está bloqueado por política de scripts):
& "C:\Program Files\nodejs\npx.cmd" --yes serve . -l 3100

# CMD u otra máquina sin bloqueo:
npx serve . -l 3100

# Alternativa con Python:
python -m http.server 3100
```

Abrir:
- Dashboard: `http://localhost:3100/web/`
- Visor: `http://localhost:3100/geoportal.html`

> No abras los HTML con doble clic: pueden fallar rutas/CORS.

---

## 5) Verificación rápida (checklist funcional)

**Dashboard (`/web/`)**
- [ ] Carga sin errores de consola; resumen ~8,586 registros.
- [ ] Filtros de servicio, estado, distrito y búsqueda actualizan mapa y tabla.
- [ ] Distritos sin nulos/`SIN DISTRITO`; columna **Tipo de conexión** presente.

**Visor (`/geoportal.html`)**
- [ ] Estado: `Capas cargadas: cnx_ap (8586) | cnx_alc (5496)`.
- [ ] Lurín y VMT muestran conexiones proyectadas y rehabilitadas (no zonas vacías).
- [ ] Clic en una conexión muestra **Estado** y **Ejecutado**.
- [ ] Activar **Habilitaciones (Visados)** → `habilitaciones (92)`.
- [ ] Clic en un visado abre popup con **Avance de ejecución** y **todos los lotes `Mz/Lt`** (ej. visado 8: 21 lotes, 13 ejecutados = 61.9 %, 8 pendientes); filtros *Todos / Ejecutados / Pendientes* funcionan.
- [ ] Sin errores de consola ni avisos de RPC.

---

## 6) Cómo seguir dándome instrucciones de mejora

Flujo de trabajo acordado:

1. **Tú das el requerimiento** en lenguaje natural. Si es posible, indica visado/distrito/campo o una captura de lo que ves.
2. **Yo ajusto en local** (`web/index.html`, `geoportal.html`, SQL) y **recargo el visor/dashboard** para validarlo contigo en el navegador antes de tocar GitHub.
3. **Si el cambio toca datos/PostGIS**, te digo la SQL exacta y:
   - la aplico yo si me autorizas (usando las credenciales locales de `.env.local`, sin imprimirlas), **o**
   - la ejecutas tú en el SQL Editor de Supabase y me confirmas para validar.
4. **Solo cuando tú lo pidas**, revisamos `git status --short` y `git diff`, agrupamos commits por tema y hacemos `git push origin main`.

**Pendientes / mejoras conocidas para elegir:**
- Paginación real en la tabla (hoy muestra 500 de 8,586).
- Exportar CSV/Excel del resultado filtrado.
- Contadores por distrito / estado / tipo de conexión según filtro.
- Rendimiento y legibilidad en "Ambos + Todos" (clustering o límite por vista).
- Decidir si el `%` de avance de habilitaciones usa `tot_lt` del visado o los lotes con registro en AP/ALC.
- Unificar dashboard + visor en una sola interfaz (opcional).
- Revisar leyenda/estilos y textos con codificación dañada en `DOCUMENTACION.md`.

**Prompt para pegar al retomar en la otra máquina:**

> "Lee `GUIA_CONTINUIDAD_OTRA_MAQUINA.md`, `README.md` y `DOCUMENTACION.md`. Levanta el proyecto en local (`http://localhost:3100/web/` y `http://localhost:3100/geoportal.html`), valida dashboard y visor conmigo y sigue dándome instrucciones de mejora. **No subas nada a GitHub ni leas/imprimas secretos de `.env.local` hasta que yo lo confirme**; antes de commit/push revisamos `git status --short` y `git diff`."

---

## 7) Checklist antes de commit / push a GitHub

- [ ] `.env.local` NO aparece en `git status --short` ni en `git diff`.
- [ ] Sin secretos en HTML/JS/MD/SQL (`SUPABASE_SECRET_KEY`, `PGPASSWORD`, tokens). La publishable key en el frontend es pública y aceptable.
- [ ] Sin shapefiles, QGZ, `capas/`, `respaldos/`, lock ni temporales en `git status`.
- [ ] Dashboard y visor validados en local, sin errores de consola.
- [ ] RPCs aplicados en Supabase: `geoportal_layer`, `geoportal_usuarios`, `geoportal_usuarios_resumen`, `geoportal_habilitaciones_resumen`, `geoportal_habilitaciones_lotes`.
- [ ] `git diff --stat` revisado; commits agrupados por tema.
- [ ] `git push origin main` **solo tras confirmación explícita del usuario**.

```powershell
git status --short
git diff --stat
git add <archivos>
git commit -m "Descripcion del cambio"
git push origin main
```

---

## 8) Si algo falla

| Síntoma | Causa / solución |
|---|---|
| `'git' no se reconoce` | Instalar Git for Windows o usar `"C:\Program Files\Git\bin\git.exe"` |
| `npx.ps1 no se puede cargar` | Usar `& "C:\Program Files\nodejs\npx.cmd" --yes serve . -l 3100` |
| 404 `PGRST202` en `geoportal_habilitaciones_resumen` / `_lotes` | Falta aplicar `db/migrations/002_habilitaciones_avance.sql` y `003_habilitaciones_lotes.sql` en Supabase |
| Aviso "Avance no disponible" / "No se pudo cargar el detalle de lotes" | Misma causa: RPCs 002/003 no aplicadas; recargar la página tras aplicarlas |
| Zonas del mapa sin geometría | Revisar filtro `ap_1` / `alc_12` en `geoportal_rpc.sql` (debe incluir `%REHAB%` y `%PROYECT%`) |
| Mapa en blanco / sin tiles | Internet o CDN/tiles de Esri bloqueados; revisar consola y pestaña Red |
| Error CORS al abrir HTML | Abrir vía servidor local, no con doble clic |
