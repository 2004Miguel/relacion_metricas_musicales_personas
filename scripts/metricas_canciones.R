library(here)
library(readxl)
library(writexl)
library(jsonlite)
library(dplyr)
library(purrr)
library(stringr)

# --- 1. CONFIGURACIÓN DE RUTAS CON HERE ---
ruta_excel_entrada <- here("datos", "canciones_encuestados_spotify_completo2.xlsx")          # Ajusta al nombre de tu archivo
ruta_excel_salida  <- here("datos", "metricas_reccobeats.xlsx")
dir_raw            <- here("datos", "raw", "reccobeats")

dir.create(dir_raw, recursive = TRUE, showWarnings = FALSE)
dir.create(dirname(ruta_excel_salida), recursive = TRUE, showWarnings = FALSE)

# --- 2. LECTURA Y LIMPIEZA DE IDs Y NOMBRES DE ARCHIVO ---
limpiar_nombre_archivo <- function(texto) {
  texto |>
    as.character() |>
    str_replace_all('[\\\\/:*?"<>|]', "_") |> # Reemplaza caracteres inválidos en Windows/Linux
    str_squish() |>                           # Elimina espacios múltiples o en los extremos
    str_remove("\\.+$") |>                    # Elimina puntos al final (problemáticos en Windows)
    str_sub(1, 100)                           # Limita longitud para evitar errores de ruta larga
}

canciones <- read_excel(ruta_excel_entrada) |>
  mutate(
    id_spotify = str_trim(as.character(id_spotify)),
    id_spotify = str_remove(id_spotify, "^https://open\\.spotify\\.com/track/"),
    id_spotify = str_remove(id_spotify, "\\?.*$")
  ) |>
  filter(!is.na(id_spotify), id_spotify != "") |>
  distinct(id_spotify, .keep_all = TRUE) |>
  mutate(
    nombre_base = limpiar_nombre_archivo(titulo),
    # Si algún registro no tiene título, usa su id_spotify como respaldo
    nombre_base = if_else(is.na(nombre_base) | nombre_base == "", id_spotify, nombre_base),
    # Evita sobrescribir si hay dos canciones distintas con el mismo título (ej. "Intro", "Intro_1")
    nombre_archivo = make.unique(nombre_base, sep = "_")
  )

# --- 3. LECTURA DE CACHÉ LOCAL ---
consultar_reccobeats <- function(track_id, nombre_archivo) {
  archivo_json <- file.path(dir_raw, paste0(nombre_archivo, ".json"))

  if (!file.exists(archivo_json)) {
    archivo_legado <- here("datos", "raw", paste0(nombre_archivo, ".json"))
    if (file.exists(archivo_legado)) {
      return(archivo_legado)
    }

    stop("No existe la caché ReccoBeats para la canción ", track_id,
         ": ", archivo_json, call. = FALSE)
  }

  return(archivo_json)
}

message("Leyendo caché local de ReccoBeats para ", nrow(canciones), " canciones...")
archivos_json <- map2_chr(
  canciones$id_spotify,
  canciones$nombre_archivo,
  consultar_reccobeats,
  .progress = TRUE
)

# --- 4. PARSEO DE LOS JSON CRUDOS ---
metricas_objetivo <- c(
  "acousticness", "danceability", "energy", "instrumentalness",
  "liveness", "loudness", "speechiness", "tempo", "valence"
)

parsear_json_reccobeats <- function(ruta_json, id_consultado) {
  fila_vacia <- tibble(
    id_spotify = id_consultado,
    acousticness = NA_real_,
    danceability = NA_real_,
    energy = NA_real_,
    instrumentalness = NA_real_,
    liveness = NA_real_,
    loudness = NA_real_,
    speechiness = NA_real_,
    tempo = NA_real_,
    valence = NA_real_
  )

  datos <- tryCatch(
    fromJSON(ruta_json, simplifyVector = TRUE),
    error = function(e) NULL
  )

  if (is.null(datos)) return(fila_vacia)

  df <- if (!is.null(datos$content)) datos$content else datos
  if (!is.data.frame(df) || nrow(df) == 0) return(fila_vacia)

  if ("href" %in% names(df) && !all(is.na(df$href))) {
    df <- df |>
      mutate(id_spotify = str_remove(href, "^https://open\\.spotify\\.com/track/"))
  } else {
    df <- df |> mutate(id_spotify = id_consultado)
  }

  for (col in metricas_objetivo) {
    if (!col %in% names(df)) df[[col]] <- NA_real_
  }

  df |>
    slice(1) |>
    transmute(
      id_spotify = as.character(id_spotify),
      across(all_of(metricas_objetivo), as.numeric)
    )
}

resultado_metricas <- map2_dfr(
  archivos_json,
  canciones$id_spotify,
  parsear_json_reccobeats
)

# --- 5. EXPORTAR A EXCEL ---
write_xlsx(resultado_metricas, path = ruta_excel_salida)
message("Proceso finalizado. Archivo guardado en: ", ruta_excel_salida)