library(here)
library(readxl)
library(writexl)
library(httr2)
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

# --- 3. FUNCIONES DE CONSULTA CON CONTROL DE TASA ---
hacer_peticion_deezer <- function(url_base, query_params = list()) {
  req <- request(url_base) |>
    req_url_query(!!!query_params) |>
    # Máximo 5 peticiones/segundo (respeta el límite público de 50 req / 5 s)
    req_throttle(rate = 5 / 1) |>
    req_retry(
      max_tries = 4,
      is_transient = \(resp) resp_status(resp) %in% c(429, 500, 502, 503, 504)
    ) |>
    req_error(is_error = \(resp) FALSE)

  resp <- req_perform(req)
  resp_body_string(resp)
}

consultar_deezer <- function(titulo, artista_principal, nombre_archivo) {
  archivo_json <- file.path(dir_raw_deezer, paste0(nombre_archivo, ".json"))

  # Caché: si ya existe el JSON en datos/raw/deezer/, evita repetir la consulta
  if (file.exists(archivo_json)) {
    return(archivo_json)
  }

  # Paso 1A: Búsqueda estructurada por título y artista principal
  q_estricta <- sprintf('track:"%s" artist:"%s"', titulo, artista_principal)
  json_busqueda <- hacer_peticion_deezer(
    "https://api.deezer.com/search/track",
    list(q = q_estricta, limit = 1)
  )
  datos_busqueda <- tryCatch(fromJSON(json_busqueda, simplifyVector = TRUE), error = function(e) NULL)

  # Paso 1B: Si no hubo coincidencia exacta, intenta búsqueda general
  if (is.null(datos_busqueda$data) || length(datos_busqueda$data) == 0) {
    q_amplia <- paste(titulo, artista_principal)
    json_busqueda <- hacer_peticion_deezer(
      "https://api.deezer.com/search/track",
      list(q = q_amplia, limit = 1)
    )
    datos_busqueda <- tryCatch(fromJSON(json_busqueda, simplifyVector = TRUE), error = function(e) NULL)
  }

  # Si Deezer devuelve error de cuota (código 4 en el cuerpo JSON), no guardar caché errónea
  if (!is.null(datos_busqueda$error)) {
    warning("Error de API Deezer en '", titulo, "': ", datos_busqueda$error$message)
    Sys.sleep(5)
    return(NA_character_)
  }

  # Si no se encontró ninguna canción, guarda la respuesta vacía de búsqueda para registro
  if (is.null(datos_busqueda$data) || length(datos_busqueda$data) == 0) {
    writeLines(json_busqueda, con = archivo_json, useBytes = TRUE)
    return(archivo_json)
  }

  # Paso 2: Consultar el detalle completo del track (/track/{id}) para obtener BPM, ISRC y fecha
  deezer_id <- datos_busqueda$data$id[1]
  json_detalle <- hacer_peticion_deezer(paste0("https://api.deezer.com/track/", deezer_id))

  writeLines(json_detalle, con = archivo_json, useBytes = TRUE)
  return(archivo_json)
}

message("Consultando ", nrow(canciones), " canciones en Deezer...")
archivos_json <- pmap_chr(
  list(canciones$titulo, canciones$artista_principal, canciones$nombre_archivo),
  consultar_deezer,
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