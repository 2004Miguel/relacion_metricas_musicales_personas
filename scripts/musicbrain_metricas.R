library(here)
library(readxl)
library(writexl)
library(jsonlite)
library(dplyr)
library(purrr)
library(stringr)

# --- 1. CONFIGURACIÓN DE RUTAS CON HERE ---
ruta_excel_entrada <- here("datos", "canciones_completo.xlsx")
ruta_excel_salida  <- here("datos", "metricas_musicbrainz.xlsx")
dir_raw_mb         <- here("datos", "raw", "musicbrainz")

dir.create(dir_raw_mb, recursive = TRUE, showWarnings = FALSE)
dir.create(dirname(ruta_excel_salida), recursive = TRUE, showWarnings = FALSE)

# --- 2. PREPARACIÓN DE CANCIONES Y NOMBRES DE ARCHIVO ---
limpiar_nombre_archivo <- function(texto) {
  texto |>
    as.character() |>
    str_replace_all('[\\\\/:*?"<>|]', "_") |>
    str_squish() |>
    str_remove("\\.+$") |>
    str_sub(1, 100)
}

canciones <- read_excel(ruta_excel_entrada) |>
  mutate(
    id_spotify        = str_trim(as.character(id_spotify)),
    titulo            = str_trim(as.character(titulo)),
    artista           = str_trim(as.character(artista)),
    artista_principal = str_trim(str_split_i(artista, ",", 1)),
    isrc              = str_to_upper(str_trim(as.character(isrc)))
  ) |>
  filter(!is.na(id_spotify), id_spotify != "") |>
  distinct(id_spotify, .keep_all = TRUE) |>
  mutate(
    nombre_base = limpiar_nombre_archivo(titulo),
    nombre_base = if_else(is.na(nombre_base) | nombre_base == "", id_spotify, nombre_base),
    nombre_archivo = make.unique(nombre_base, sep = "_")
  )

seleccionar_mejor_recording <- function(lista_recordings) {
  if (is.null(lista_recordings) || length(lista_recordings) == 0) return(NULL)

  con_etiquetas <- keep(
    lista_recordings,
    \(r) length(r$genres) > 0 || length(r$tags) > 0
  )

  if (length(con_etiquetas) > 0) con_etiquetas[[1]] else lista_recordings[[1]]
}

# --- 4. LECTURA DE CACHÉ LOCAL ---
leer_cache_mb <- function(titulo, artista_principal, isrc, nombre_archivo) {
  archivo_json <- file.path(dir_raw_mb, paste0(nombre_archivo, ".json"))

  if (!file.exists(archivo_json)) {
    stop("No existe la caché MusicBrainz para '", titulo, "' (",
         artista_principal, ", ISRC ", isrc, "): ", archivo_json,
         call. = FALSE)
  }

  archivo_json
}

message("Leyendo caché local de MusicBrainz para ", nrow(canciones), " canciones...")
archivos_json <- pmap_chr(
  list(
    canciones$titulo,
    canciones$artista_principal,
    canciones$isrc,
    canciones$nombre_archivo
  ),
  leer_cache_mb,
  .progress = TRUE
)

# --- 5. PARSEO Y RESPALDO DE GÉNEROS (CANCIÓN -> ARTISTA) ---
concatenar_taxonomia <- function(lista_items, max_items = 10) {
  if (is.null(lista_items) || length(lista_items) == 0) {
    return(NA_character_)
  }

  conteos <- vapply(
    lista_items,
    \(x) if (is.null(x$count)) 0 else as.numeric(x$count),
    numeric(1)
  )
  nombres <- vapply(
    lista_items,
    \(x) if (is.null(x$name)) NA_character_ else str_to_lower(str_trim(as.character(x$name))),
    character(1)
  )

  validos <- !is.na(nombres) & nombres != ""
  if (!any(validos)) return(NA_character_)

  orden <- order(conteos[validos], decreasing = TRUE)
  seleccion <- head(unique(nombres[validos][orden]), max_items)

  paste(seleccion, collapse = ", ")
}

parsear_json_cancion_mb <- function(ruta_json, id_spotify_fila) {
  fila_vacia <- tibble(
    id_spotify    = id_spotify_fila,
    mbid_cancion  = NA_character_,
    mbid_artista  = NA_character_,
    pais_artista  = NA_character_,
    area_artista  = NA_character_,
    generos       = NA_character_,
    etiquetas     = NA_character_,
    origen_genero = NA_character_
  )

  if (is.na(ruta_json) || !file.exists(ruta_json)) return(fila_vacia)

  datos <- tryCatch(fromJSON(ruta_json, simplifyVector = FALSE), error = function(e) NULL)
  if (is.null(datos) || is.null(datos$recording)) return(fila_vacia)

  rec <- if (!is.null(datos$recording$recordings)) {
    seleccionar_mejor_recording(datos$recording$recordings)
  } else {
    datos$recording
  }

  if (is.null(rec) || is.null(rec$id)) return(fila_vacia)

  art <- datos$artist

  generos_cancion   <- concatenar_taxonomia(rec$genres)
  etiquetas_cancion <- concatenar_taxonomia(rec$tags)

  generos_artista   <- if (!is.null(art)) concatenar_taxonomia(art$genres) else NA_character_
  etiquetas_artista <- if (!is.null(art)) concatenar_taxonomia(art$tags) else NA_character_

  generos_final   <- coalesce(generos_cancion, generos_artista)
  etiquetas_final <- coalesce(etiquetas_cancion, etiquetas_artista)

  origen <- case_when(
    !is.na(generos_cancion) | !is.na(etiquetas_cancion) ~ "cancion",
    !is.na(generos_artista) | !is.na(etiquetas_artista) ~ "artista",
    TRUE ~ NA_character_
  )

  pais <- if (!is.null(art) && !is.null(art$country)) as.character(art$country) else NA_character_
  area <- if (!is.null(art) && !is.null(art$area) && !is.null(art$area$name)) {
    as.character(art$area$name)
  } else {
    NA_character_
  }

  tibble(
    id_spotify    = id_spotify_fila,
    mbid_cancion  = as.character(rec$id),
    mbid_artista  = if (!is.null(art) && !is.null(art$id)) as.character(art$id) else NA_character_,
    pais_artista  = pais,
    area_artista  = area,
    generos       = generos_final,
    etiquetas     = etiquetas_final,
    origen_genero = origen
  )
}

resultado_mb <- map2_dfr(
  archivos_json,
  canciones$id_spotify,
  parsear_json_cancion_mb
)

# --- 6. EXPORTAR Y CRUZAR POR id_spotify ---
write_xlsx(resultado_mb, path = ruta_excel_salida)

dataset_final <- read_excel(ruta_excel_entrada) |>
  mutate(id_spotify = str_trim(as.character(id_spotify))) |>
  left_join(
    resultado_mb |> distinct(id_spotify, .keep_all = TRUE),
    by = "id_spotify",
    relationship = "many-to-one"
  )

write_xlsx(dataset_final, path = here("datos", "canciones_final.xlsx"))
message("Proceso finalizado. Dataset consolidado en: ", here("datos", "canciones_final.xlsx"))