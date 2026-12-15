# Relación entre métricas musicales y características socioeconómicas

Trabajo exploratorio del Grupo 01. Se buscan patrones e hipótesis; no se prueba causalidad.

## Estructura
- `data/raw/`: respuestas originales (no se suben, contienen enlaces personales)
- `data/clean/socio.csv`: base socioeconómica limpia
- `scripts/01_socio_limpieza.R`: limpieza y descriptiva
- `bitacora/bitacora.csv`: registro del reclutamiento
- `docs/`: figuras, resumen numérico y sección "Muestra y sesgos"
- `decisiones.md`: decisiones de limpieza

## Construcción de `datos/canciones_final.xlsx`

El archivo reúne las canciones asociadas a cada persona encuestada y enriquece cada registro con métricas y metadatos obtenidos de servicios musicales. La columna `cod_persona` conserva la relación con la persona y `id_spotify` sirve como clave para cruzar la canción con los datos externos. El proceso está implementado en varios scripts de R y se ejecuta en este orden:

1. **Obtener canciones de playlists — `scripts/canciones_playlist.R`.** Lee de la hoja `Respuestas de formulario 1` el código de cada persona y el enlace a su playlist. Extrae el identificador de la playlist y consulta la API de Spotify con autorización OAuth. Si la playlist es accesible, recoge sus canciones (hasta las 50 agregadas más recientemente), sus títulos, artistas e IDs de Spotify. También genera una hoja de auditoría con el resultado de cada consulta, incluidos los enlaces ausentes o inválidos y los errores de acceso. Guarda las canciones y la auditoría en `datos/canciones_encuestados_spotify2.xlsx`.

2. **Añadir canciones declaradas en la encuesta — `scripts/canciones_manuales.R`.** Lee las respuestas de las columnas «Canción 1» a «Canción 30», las pasa a formato de una canción por fila y conserva el código de persona. Separa título y artista cuando están escritos con guion o punto y coma, y busca cada canción en la API de búsqueda de Spotify para obtener su `id_spotify`. Después une estas declaraciones con las canciones de playlists y actualiza la auditoría. El resultado es `datos/canciones_encuestados_spotify_completo2.xlsx`; las canciones que no se logran identificar pueden quedar sin ID.

3. **Extraer rasgos de audio — `scripts/metricas_canciones.R`.** Consulta ReccoBeats por ID de Spotify y guarda las respuestas JSON en `datos/raw/`. De cada respuesta extrae *acousticness*, *danceability*, *energy*, *instrumentalness*, *liveness*, *loudness*, *speechiness*, *tempo* y *valence*. Las métricas se guardan en `datos/metricas_reccobeats.xlsx`. `scripts/union_metricas_canciones.R` normaliza los IDs y une esas métricas a la base de canciones mediante un cruce izquierdo, manteniendo las canciones aunque no tengan métricas; produce `datos/canciones_con_metricas.xlsx`.

4. **Añadir datos de Deezer — `scripts/deezer_metricas.R`.** Busca cada canción por título y artista principal: primero intenta una búsqueda estructurada y, si no encuentra resultados, una búsqueda más amplia. Para las coincidencias consulta el detalle de la canción y extrae popularidad, BPM, duración, si tiene letras explícitas, fecha de lanzamiento e ISRC. Guarda las respuestas en `datos/raw/deezer/` y las métricas en `datos/metricas_deezer.xlsx`; además las incorpora a `datos/canciones_con_metricas.xlsx` para producir `datos/canciones_completo.xlsx`.

5. **Añadir metadatos de MusicBrainz y crear el archivo consolidado — `scripts/musicbrain_metricas.R`.** Usa el ISRC cuando está disponible para buscar la grabación; si no obtiene resultados, intenta buscar por título y artista. Recupera identificadores de MusicBrainz, país y área del artista, y géneros y etiquetas de la grabación (con los del artista como respaldo cuando faltan). Guarda las respuestas en `datos/raw/musicbrainz/` y los datos extraídos en `datos/metricas_musicbrainz.xlsx`. Finalmente une estos datos con `datos/canciones_completo.xlsx` por `id_spotify` mediante un cruce izquierdo y escribe `datos/canciones_final.xlsx`.

6. **Clasificar el idioma del título — `scripts/prueba.R`.** Como paso final, lee `canciones_final.xlsx`, quita del título el texto que empieza con paréntesis o guion (por ejemplo, algunas etiquetas de edición o colaboraciones) y usa el paquete `cld2` para detectar el idioma de ese texto. Añade `idioma` con el código detectado y `es_ingles`, que vale «Sí» cuando el detector devuelve `en` y «No» en los demás casos, incluso cuando no se detecta un idioma. El script vuelve a guardar el archivo con estas columnas. Es una clasificación rápida basada únicamente en el título, no en la letra; por tanto, no confirma el idioma real de la canción.

Las respuestas de las API se almacenan como JSON y los scripts omiten consultas cuando ya existe el archivo en la caché correspondiente. Las APIs también se consultan con pausas y reintentos para manejar límites de uso y fallos temporales. Si falta una coincidencia o una métrica, el cruce conserva la canción y deja los datos no disponibles como valores ausentes.

## Cómo reproducir
Para construir el Excel de canciones, ejecutar los scripts en el orden descrito arriba, empezando por `scripts/canciones_playlist.R`; el archivo de entrada de la encuesta es `datos/respuestas_encuestas_musical2.xlsx`. La limpieza de datos socioeconómicos es un flujo separado y se realiza con `scripts/01_socio_limpieza.R`.

**Orden de ejecución**:

1. `scripts/07_personas.qmd`: tabla por persona (`datos/personas.csv`) y análisis de forma, variabilidad, origen de la lista y calidad de los datos (`docs/`). Tarda cerca de 2 minutos.
2. `scripts/10a_personas_provisional.qmd`: une el cuestionario con la tabla por persona (`datos/provisional/base_provisional.csv`).
3. `scripts/10_bivariado.qmd`: relaciones entre variables musicales y socioeconómicas.
4. `scripts/11_multivariado.qmd`: PCA y agrupamiento de personas.
5. `scripts/exportar_poster.ps1` (en PowerShell, desde la raíz: `powershell -ExecutionPolicy Bypass -File scripts/exportar_poster.ps1`): genera el póster de 90 x 120 cm en `scripts/poster_G01.pdf`.

