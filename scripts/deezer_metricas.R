library(here)
library(readxl)
library(writexl)
library(jsonlite)
library(dplyr)
library(purrr)
library(stringr)

# --- 1. CONFIGURACIÓN DE RUTAS CON HERE ---
ruta_excel_entrada <- here("datos", "canciones_con_metricas.xlsx")
ruta_excel_salida  <- here("datos", "metricas_deezer.xlsx")
dir_raw_deezer     <- here("datos", "raw", "deezer")

dir.create(dir_raw_deezer, recursive = TRUE, showWarnings = FALSE)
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
    id_spotify = str_trim(as.character(id_spotify)),
    titulo     = str_trim(as.character(titulo)),
    artista    = str_trim(as.character(artista)),
    # Toma el primer artista si hay colaboraciones separadas por coma para mejorar el match
    artista_principal = str_trim(str_split_i(artista, ",", 1))
  ) |>
  filter(!is.na(titulo), titulo != "") |>
  distinct(id_spotify, titulo, artista, .keep_all = TRUE) |>
  mutate(
    nombre_base = limpiar_nombre_archivo(titulo),
    nombre_base = if_else(is.na(nombre_base) | nombre_base == "", id_spotify, nombre_base),
    nombre_archivo = make.unique(nombre_base, sep = "_")
  )

# --- 3. LECTURA DE CACHÉ LOCAL ---
leer_cache_deezer <- function(titulo, artista_principal, nombre_archivo) {
  archivo_json <- file.path(dir_raw_deezer, paste0(nombre_archivo, ".json"))

  if (!file.exists(archivo_json)) {
    stop("No existe la caché Deezer para '", titulo, "' (",
         artista_principal, "): ", archivo_json, call. = FALSE)
  }

  archivo_json
}

message("Leyendo caché local de Deezer para ", nrow(canciones), " canciones...")
archivos_json <- pmap_chr(
  list(canciones$titulo, canciones$artista_principal, canciones$nombre_archivo),
  leer_cache_deezer,
  .progress = TRUE
)

# --- 4. PARSEO DE LOS JSON CRUDOS ---
extraer_escalar <- function(lista, campo, tipo = "character") {
  val <- lista[[campo]]
  if (is.null(val) || length(val) == 0) {
    return(switch(tipo, "numeric" = NA_real_, "logical" = NA, NA_character_))
  }
  switch(
    tipo,
    "numeric" = as.numeric(val[[1]]),
    "logical" = as.logical(val[[1]]),
    as.character(val[[1]])
  )
}

parsear_json_deezer <- function(ruta_json, id_spotify_fila) {
  fila_vacia <- tibble(
    id_spotify          = id_spotify_fila,
    ranking_popularidad = NA_real_,
    bpm                 = NA_real_,
    duracion            = NA_real_,
    contenido_explicito = NA,
    fecha_lanzamiento   = NA_character_,
    isrc                = NA_character_
  )

  if (is.na(ruta_json) || !file.exists(ruta_json)) return(fila_vacia)

  datos <- tryCatch(
    fromJSON(ruta_json, simplifyVector = FALSE),
    error = function(e) NULL
  )

  # Si el JSON corresponde a una búsqueda sin resultados ('data' vacío) o a un error
  if (is.null(datos) || !is.null(datos$data) || !is.null(datos$error)) {
    return(fila_vacia)
  }

  tibble(
    id_spotify          = id_spotify_fila,
    ranking_popularidad = extraer_escalar(datos, "rank", "numeric"),
    bpm                 = extraer_escalar(datos, "bpm", "numeric"),
    duracion            = extraer_escalar(datos, "duration", "numeric"),
    contenido_explicito = extraer_escalar(datos, "explicit_lyrics", "logical"),
    fecha_lanzamiento   = extraer_escalar(datos, "release_date", "character"),
    isrc                = extraer_escalar(datos, "isrc", "character")
  )
}

resultado_deezer <- map2_dfr(
  archivos_json,
  canciones$id_spotify,
  parsear_json_deezer
)

# --- 5. EXPORTAR A EXCEL ---
write_xlsx(resultado_deezer, path = ruta_excel_salida)
message("Proceso finalizado. Archivo guardado en: ", ruta_excel_salida)

dataset_completo <- read_excel(here("datos", "canciones_con_metricas.xlsx")) |>
  left_join(
    resultado_deezer |> distinct(id_spotify, .keep_all = TRUE),
    by = "id_spotify",
    relationship = "many-to-one"
  )

write_xlsx(dataset_completo, here("datos", "canciones_completo.xlsx"))