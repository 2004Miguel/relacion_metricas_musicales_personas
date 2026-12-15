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

<<<<<<< HEAD
## Cómo reproducir
Para construir el Excel de canciones, ejecutar los scripts en el orden descrito arriba, empezando por `scripts/canciones_playlist.R`; el archivo de entrada de la encuesta es `datos/respuestas_encuestas_musical2.xlsx`. La limpieza de datos socioeconómicos es un flujo separado y se realiza con `scripts/01_socio_limpieza.R`.

**Orden de ejecución**:

1. `scripts/07_personas.qmd`: tabla por persona (`datos/personas.csv`) y análisis de forma, variabilidad, origen de la lista y calidad de los datos (`docs/`). Tarda cerca de 2 minutos.
2. `scripts/10a_personas_provisional.qmd`: une el cuestionario con la tabla por persona (`datos/provisional/base_provisional.csv`).
3. `scripts/10_bivariado.qmd`: relaciones entre variables musicales y socioeconómicas.
4. `scripts/11_multivariado.qmd`: PCA y agrupamiento de personas.
5. `scripts/exportar_poster.ps1` (en PowerShell, desde la raíz: `powershell -ExecutionPolicy Bypass -File scripts/exportar_poster.ps1`): genera el póster de 90 x 120 cm en `scripts/poster_G01.pdf`.

=======
Se requiere R y los paquetes `here`, `readxl`, `writexl`, `jsonlite`, `dplyr`, `purrr`, `stringr`, `tidyverse`, `lubridate` y `cld2` instalados previamente. La ejecución no instala paquetes ni requiere conexión. El flujo de canciones comienza en las instantáneas Spotify versionadas: no reconstruye esas instantáneas desde Spotify.

Para generar la base por persona usada en los análisis, renderiza después `scripts/10a_personas_provisional.qmd`. Los documentos `scripts/10_bivariado.qmd`, `scripts/11_multivariado.qmd` y `scripts/12_poster.qmd` usan archivos y datos locales.

## Uso de herramientas IA 
Utilizamos inteligencia artificial como herramienta de apoyo para agilizar las tareas técnicas del trabajo y poder dedicar más tiempo a entender los datos y a interpretar los resultados. Claude nos ayudó a escribir y depurar los scripts en R (la tabla por persona, el análisis de los rasgos de audio, el ICC, la fiabilidad de Spearman-Brown, la comparación por origen y el control de calidad de los datos). También lo usamos para ejecutar el código sobre nuestros datos, generar las figuras del póster y redactar la justificación de las medidas y la interpretación de los resultados. Gemini lo usamos [como segunda herramienta para contrastar las respuestas, resolver dudas conceptuales de estadística y revisar la redacción], porque cada modelo puede cometer errores distintos y comparar sus respuestas nos permitió detectarlos. La IA nos sirvió para ahorrar tiempo en la programación, entender mejor las medidas estadísticas y encontrar problemas en los datos, como la lista duplicada de dos personas y los valores atípicos. Todo el código, las cifras y las interpretaciones fueron revisados por nosotros, y la responsabilidad del análisis y de las conclusiones es nuestra.

## Información sobre el entorno de desarrollo

La siguiente información describe el entorno de desarrollo y las versiones de los paquetes utilizados para reproducir los análisis. Se extrajo usando la función `sessionInfo()` de R. 

R version 4.5.2 (2025-10-31)
Platform: x86_64-pc-linux-gnu
Running under: Ubuntu 26.04.1 LTS

Matrix products: default
BLAS:   /usr/lib/x86_64-linux-gnu/openblas-pthread/libblas.so.3 
LAPACK: /usr/lib/x86_64-linux-gnu/openblas-pthread/libopenblasp-r0.3.32.so;  LAPACK version 3.12.0

locale:
 [1] LC_CTYPE=en_US.UTF-8       LC_NUMERIC=C               LC_TIME=en_US.UTF-8        LC_COLLATE=en_US.UTF-8    
 [5] LC_MONETARY=en_US.UTF-8    LC_MESSAGES=en_US.UTF-8    LC_PAPER=en_US.UTF-8       LC_NAME=C                 
 [9] LC_ADDRESS=C               LC_TELEPHONE=C             LC_MEASUREMENT=en_US.UTF-8 LC_IDENTIFICATION=C       

time zone: America/Bogota
tzcode source: system (glibc)

attached base packages:
[1] stats     graphics  grDevices utils     datasets  methods   base     

other attached packages:
 [1] cld2_1.2.6      jsonlite_2.0.0  writexl_2.0.1   readxl_1.6.0    here_1.0.2      lubridate_1.9.5 forcats_1.0.1  
 [8] stringr_1.6.0   dplyr_1.2.1     purrr_1.2.2     readr_2.2.0     tidyr_1.3.2     tibble_3.3.1    ggplot2_4.0.5  
[15] tidyverse_2.0.0

loaded via a namespace (and not attached):
 [1] utf8_1.2.6         generics_0.1.4     renv_1.3.1         lattice_0.22-9     stringi_1.8.7      hms_1.1.4         
 [7] magrittr_2.0.5     evaluate_1.0.5     grid_4.5.2         timechange_0.4.0   RColorBrewer_1.1-3 Matrix_1.7-4      
[13] cellranger_1.1.0   rprojroot_2.1.1    mgcv_1.9-4         scales_1.4.0       textshaping_1.0.5  cli_3.6.6         
[19] rlang_1.3.0        crayon_1.5.3       splines_4.5.2      bit64_4.8.2        withr_3.0.3        otel_0.2.0        
[25] tools_4.5.2        parallel_4.5.2     tzdb_0.5.0         vctrs_0.7.3        R6_2.6.1           lifecycle_1.0.5   
[31] bit_4.6.0          vroom_1.7.1        ragg_1.5.2         pkgconfig_2.0.3    pillar_1.11.1      gtable_0.3.6      
[37] Rcpp_1.1.1-1.1     glue_1.8.1         systemfonts_1.3.2  xfun_0.59          tidyselect_1.2.1   knitr_1.51        
[43] dichromat_2.0-0.1  farver_2.1.2       nlme_3.1-168       labeling_0.4.3     compiler_4.5.2     S7_0.2.2      
>>>>>>> c18467bded3e12cd7a4a13ee63a4b9700c62e5bf
