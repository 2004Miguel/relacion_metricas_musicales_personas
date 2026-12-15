# Relación entre métricas musicales y características socioeconómicas

Trabajo exploratorio del Grupo 01. Se buscan patrones e hipótesis; no se prueba causalidad.

## Datos y estructura
- `datos/respuestas_encuestas_musical2.xlsx`: respuestas locales de la encuesta.
- `datos/canciones_encuestados_spotify2.xlsx` y `datos/canciones_encuestados_spotify_completo2.xlsx`: instantáneas de canciones y auditoría, incluidos los IDs resueltos previamente.
- `datos/raw/{reccobeats,deezer,musicbrainz}/`: respuestas JSON locales utilizadas para calcular las métricas y metadatos.
- `datos/*.xlsx`, `datos/socio.csv`, `datos/bitacora.csv` y `docs/`: resultados generados o material del análisis.

## Flujo original de consulta y preparación de datos

Para obtener por primera vez los datos externos fue necesario conectarse a las APIs de Spotify, ReccoBeats, Deezer y MusicBrainz. Esa consulta inicial se hizo para guardar localmente las respuestas y los resultados intermedios; las ejecuciones posteriores pueden reproducir el procesamiento sin internet a partir de esos archivos.

El flujo de obtención original fue:

1. **Spotify — canciones e identificadores.** Se leyeron los enlaces de playlists de la encuesta y se consultaron sus canciones con autorización OAuth. Las canciones escritas manualmente se buscaron por título y artista para obtener sus IDs de Spotify. Los resultados se guardaron en `datos/canciones_encuestados_spotify2.xlsx` y `datos/canciones_encuestados_spotify_completo2.xlsx`, con hojas de auditoría.
2. **ReccoBeats — rasgos de audio.** Se consultaron las canciones identificadas por Spotify ID para obtener *acousticness*, *danceability*, *energy*, *instrumentalness*, *liveness*, *loudness*, *speechiness*, *tempo* y *valence*. Las respuestas crudas se conservaron como JSON en `datos/raw/reccobeats/` (hay además un JSON legado en `datos/raw/`). El procesamiento local las transforma en `datos/metricas_reccobeats.xlsx` y las une con las canciones en `datos/canciones_con_metricas.xlsx`.
3. **Deezer — popularidad y metadatos.** Se buscaron canciones por título y artista principal y se consultó el detalle de cada coincidencia para recuperar popularidad, BPM, duración, contenido explícito, fecha de lanzamiento e ISRC. Las respuestas JSON se guardaron en `datos/raw/deezer/`; de ellas se derivan `datos/metricas_deezer.xlsx` y `datos/canciones_completo.xlsx`.
4. **MusicBrainz — identificadores, procedencia y taxonomía.** Se buscó primero por ISRC y, cuando no había coincidencia, por título y artista. Se guardaron respuestas de grabaciones y artistas en `datos/raw/musicbrainz/`; el procesamiento produce `datos/metricas_musicbrainz.xlsx` y `datos/canciones_final.xlsx`.
5. **Procesamiento local.** Las uniones se realizan mediante `id_spotify`, preservando las canciones aunque falten métricas. La clasificación de idioma se calcula localmente a partir del título con `cld2`.

Por tanto, el proyecto no afirma que la primera adquisición de los datos fuera offline: las llamadas a las APIs fueron el paso de recolección inicial que permitió construir y conservar la versión reproducible local. Las instantáneas de Spotify y los JSON son los insumos de esa versión; el flujo offline no vuelve a consultar servicios externos.

## Reproducir sin internet

El flujo de reproducción no consulta Spotify, ReccoBeats, Deezer ni MusicBrainz. Ejecuta desde la raíz del repositorio:

```sh
Rscript scripts/reproducir_offline.R
```

El script valida las instantáneas locales y luego reconstruye la limpieza socioeconómica, las métricas musicales, las uniones y la clasificación de idioma. Las respuestas externas necesarias ya están guardadas en `datos/raw/`; si falta una, el proceso se detiene indicando el archivo faltante en vez de intentar conectarse. `scripts/canciones_playlist.R` y `scripts/canciones_manuales.R` validan las instantáneas existentes; no vuelven a obtener canciones ni IDs.

Se requiere R y los paquetes `here`, `readxl`, `writexl`, `jsonlite`, `dplyr`, `purrr`, `stringr`, `tidyverse`, `lubridate` y `cld2` instalados previamente. La ejecución no instala paquetes ni requiere conexión. El flujo de canciones comienza en las instantáneas Spotify versionadas: no reconstruye esas instantáneas desde Spotify.

Para generar la base por persona usada en los análisis, renderiza después `scripts/10a_personas_provisional.qmd`. Los documentos `scripts/10_bivariado.qmd`, `scripts/11_multivariado.qmd` y `scripts/12_poster.qmd` usan archivos y datos locales.
