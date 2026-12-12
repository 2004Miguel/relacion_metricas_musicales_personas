library(readxl)
library(dplyr)
library(tidyr)
library(stringr)
library(purrr)
library(tibble)
library(httr2)
library(writexl)

# 1. Credenciales de tu app en Spotify Developer Dashboard
CLIENT_ID     <- "e4ff19a13ed249e18e951b00d7b5ecb9"
CLIENT_SECRET <- "9db274e6bf3b4f7ab4e28a3ef30038f1"

# Rutas dentro de datos/
ruta_encuesta <- here::here("datos", "respuestas_encuestas_musical2.xlsx")
ruta_excel    <- here::here("datos", "canciones_encuestados_spotify2.xlsx")
ruta_salida   <- here::here("datos", "canciones_encuestados_spotify_completo2.xlsx")

# 2. Leer respuestas manuales (Canción 1 a Canción 30) y pasar a formato largo
manuales_raw <- read_excel(ruta_encuesta, sheet = "Respuestas de formulario 1") |>
  mutate(cod_persona = str_replace(codigo, "^G03", "G01")) |>
  select(cod_persona, starts_with("Canción ")) |>
  pivot_longer(
    cols      = starts_with("Canción "),
    names_to  = "col_cancion",
    values_to = "texto_raw"
  ) |>
  filter(!is.na(texto_raw), str_trim(texto_raw) != "") |>
  mutate(
    posición  = as.integer(str_extract(col_cancion, "\\d+")),
    texto_raw = str_squish(texto_raw)
  )

# Separar 'titulo' y 'artista' contemplando '-' y ';' (caso G01-P31)
partes <- str_match(manuales_raw$texto_raw, "^(.*)\\s*[-;]\\s*([^-;]+)$")

manuales_limpias <- manuales_raw |>
  mutate(
    titulo  = coalesce(str_trim(partes[, 2]), texto_raw),
    artista = str_trim(partes[, 3])
  ) |>
  select(cod_persona, posición, titulo, artista)

# 3. Token OAuth 2.0 Client Credentials (no abre navegador)
client <- oauth_client(
  id        = CLIENT_ID,
  secret    = CLIENT_SECRET,
  token_url = "https://accounts.spotify.com/api/token",
  name      = "spotify_search_r"
)

token <- oauth_flow_client_credentials(client)

# 4. Función para buscar el id_spotify de cada canción escrita
buscar_id_spotify <- function(titulo, artista, token) {
  query_txt <- if_else(!is.na(artista) & artista != "", paste(titulo, artista), titulo)

  Sys.sleep(0.15) # Pausa breve para respetar el límite de peticiones por segundo

  resp <- request("https://api.spotify.com/v1/search") |>
    req_url_query(
      q     = query_txt,
      type  = "track",
      limit = 1
    ) |>
    req_auth_bearer_token(token$access_token) |>
    req_retry(max_tries = 3) |>
    req_error(is_error = \(r) FALSE) |>
    req_perform()

  if (resp_status(resp) != 200) {
    return(NA_character_)
  }

  items <- resp_body_json(resp)[["tracks"]][["items"]]
  if (length(items) == 0) {
    return(NA_character_)
  }

  items[[1]][["id"]] %||% NA_character_
}

manuales_con_id <- manuales_limpias |>
  mutate(
    id_spotify = map2_chr(titulo, artista, \(t, a) buscar_id_spotify(t, a, token))
  )

# 5. Cargar el Excel previo y unir ambos conjuntos
canciones_previas <- read_excel(ruta_excel, sheet = "canciones") |>
  select(-canción)

auditoria_previa <- read_excel(ruta_excel, sheet = "auditoria")

resultado_completo <- bind_rows(canciones_previas, manuales_con_id) |>
  arrange(cod_persona) |>
  mutate(canción = row_number(), .before = cod_persona)

# 6. Actualizar la hoja 'auditoria' con el conteo de las canciones manuales
conteo_manuales <- manuales_con_id |>
  summarise(
    n_manuales  = n(),
    n_con_id    = sum(!is.na(id_spotify)),
    .by         = cod_persona
  )

auditoria_completa <- auditoria_previa |>
  left_join(conteo_manuales, by = "cod_persona") |>
  mutate(
    estado = if_else(
      !is.na(n_manuales),
      sprintf("Manual en encuesta (%d/%d con ID Spotify)", n_con_id, n_manuales),
      estado
    ),
    canciones_extraidas = coalesce(n_manuales, canciones_extraidas)
  ) |>
  select(-n_manuales, -n_con_id)

# 7. Exportar el archivo unificado
write_xlsx(
  list(
    canciones = resultado_completo,
    auditoria = auditoria_completa
  ),
  path = ruta_salida
)