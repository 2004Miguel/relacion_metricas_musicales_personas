library(here)
library(readxl)
library(writexl)
library(httr2)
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

# --- 3. CLIENTE HTTP Y CACHÉ EN MEMORIA PARA ARTISTAS ---
cache_artistas <- new.env(parent = emptyenv())

hacer_peticion_mb <- function(url_base, query_params = list()) {
  req <- request(url_base) |>
    req_url_query(!!!query_params, fmt = "json") |>
    req_user_agent("AnalisisMusicalR/1.0 (contacto@proyecto-musical.org)") |>
    # Límite estricto de MusicBrainz: máximo 1 petición por segundo
    req_throttle(rate = 1 / 1) |>
    req_retry(
      max_tries = 4,
      is_transient = \(resp) resp_status(resp) %in% c(429, 500, 502, 503, 504)
    ) |>
    req_error(is_error = \(resp) FALSE)

  resp <- req_perform(req)
  list(
    status = resp_status(resp),
    body   = resp_body_string(resp)
  )
}

obtener_detalle_artista_json <- function(artist_mbid) {
  if (is.na(artist_mbid) || artist_mbid == "") return("null")

  if (exists(artist_mbid, envir = cache_artistas, inherits = FALSE)) {
    return(get(artist_mbid, envir = cache_artistas, inherits = FALSE))
  }

  res <- hacer_peticion_mb(
    paste0("https://musicbrainz.org/ws/2/artist/", artist_mbid),
    list(inc = "tags+genres")
  )

  if (res$status == 200) {
    assign(artist_mbid, res$body, envir = cache_artistas)
    return(res$body)
  }

  "null"
}

seleccionar_mejor_recording <- function(lista_recordings) {
  if (is.null(lista_recordings) || length(lista_recordings) == 0) return(NULL)

  con_etiquetas <- keep(
    lista_recordings,
    \(r) length(r$genres) > 0 || length(r$tags) > 0
  )

  if (length(con_etiquetas) > 0) con_etiquetas[[1]] else lista_recordings[[1]]
}

# --- 4. CONSULTA A NIVEL DE CANCIÓN (ISRC -> TÍTULO Y ARTISTA) ---
consultar_cancion_mb <- function(titulo, artista_principal, isrc, nombre_archivo) {
  archivo_json <- file.path(dir_raw_mb, paste0(nombre_archivo, ".json"))

  # Caché en disco: omite la llamada si el archivo ya existe
  if (file.exists(archivo_json)) {
    return(archivo_json)
  }

  json_recording <- NULL
  recording_obj  <- NULL

  # Paso 1A: Búsqueda directa por ISRC
  if (!is.na(isrc) && isrc != "") {
    res_isrc <- hacer_peticion_mb(
      paste0("https://musicbrainz.org/ws/2/isrc/", isrc),
      list(inc = "artists+tags+genres")
    )

    if (res_isrc$status == 200) {
      datos_isrc <- tryCatch(fromJSON(res_isrc$body, simplifyVector = FALSE), error = function(e) NULL)
      if (!is.null(datos_isrc$recordings) && length(datos_isrc$recordings) > 0) {
        recording_obj  <- seleccionar_mejor_recording(datos_isrc$recordings)
        json_recording <- res_isrc$body
      }
    }
  }

  # Paso 1B: Respaldo por título y artista si el ISRC es NA o no está en MusicBrainz
  if (is.null(recording_obj) && !is.na(titulo) && titulo != "") {
    t_limpio <- str_replace_all(titulo, '"', "")
    a_limpio <- str_replace_all(coalesce(artista_principal, ""), '"', "")

    q_estricta <- if (a_limpio != "") {
      sprintf('recording:"%s" AND artist:"%s"', t_limpio, a_limpio)
    } else {
      sprintf('recording:"%s"', t_limpio)
    }

    res_busq <- hacer_peticion_mb(
      "https://musicbrainz.org/ws/2/recording",
      list(query = q_estricta, limit = 1)
    )
    datos_busq <- tryCatch(fromJSON(res_busq$body, simplifyVector = FALSE), error = function(e) NULL)

    if (is.null(datos_busq$recordings) || length(datos_busq$recordings) == 0) {
      res_busq <- hacer_peticion_mb(
        "https://musicbrainz.org/ws/2/recording",
        list(query = str_squish(paste(t_limpio, a_limpio)), limit = 1)
      )
      datos_busq <- tryCatch(fromJSON(res_busq$body, simplifyVector = FALSE), error = function(e) NULL)
    }

    if (!is.null(datos_busq$recordings) && length(datos_busq$recordings) > 0) {
      rec_mbid <- datos_busq$recordings[[1]]$id
      res_rec  <- hacer_peticion_mb(
        paste0("https://musicbrainz.org/ws/2/recording/", rec_mbid),
        list(inc = "artists+tags+genres")
      )

      if (res_rec$status == 200) {
        json_recording <- res_rec$body
        recording_obj  <- tryCatch(fromJSON(res_rec$body, simplifyVector = FALSE), error = function(e) NULL)
      }
    } else {
      json_recording <- res_busq$body
    }
  }

  if (is.null(json_recording)) json_recording <- "null"

  # Paso 2: Extraer MBID del artista principal para traer país y géneros de respaldo
  artist_mbid <- NA_character_
  if (!is.null(recording_obj) && length(recording_obj$`artist-credit`) > 0) {
    primer_credito <- recording_obj$`artist-credit`[[1]]
    if (!is.null(primer_credito$artist$id)) {
      artist_mbid <- as.character(primer_credito$artist$id)
    }
  }

  json_artist <- obtener_detalle_artista_json(artist_mbid)

  contenido_crudo <- sprintf('{"recording": %s, "artist": %s}', json_recording, json_artist)
  writeLines(contenido_crudo, con = archivo_json, useBytes = TRUE)

  return(archivo_json)
}

message("Consultando ", nrow(canciones), " canciones en MusicBrainz...")
archivos_json <- pmap_chr(
  list(
    canciones$titulo,
    canciones$artista_principal,
    canciones$isrc,
    canciones$nombre_archivo
  ),
  consultar_cancion_mb,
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