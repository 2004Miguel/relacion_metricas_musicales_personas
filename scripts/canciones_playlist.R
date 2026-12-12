# Ejecutar una sola vez en consola si falta algún paquete:
# install.packages(c("readxl", "dplyr", "stringr", "purrr", "tibble", "httr2", "httpuv", "writexl", "here"))

library(readxl)
library(dplyr)
library(stringr)
library(purrr)
library(tibble)
library(httr2)
library(writexl)

# 1. Credenciales de tu app en Spotify Developer Dashboard
# Registra esta URI exacta en "Redirect URIs" dentro de tu app:
# http://127.0.0.1:1410/callback
CLIENT_ID     <- "e4ff19a13ed249e18e951b00d7b5ecb9"
CLIENT_SECRET <- "9db274e6bf3b4f7ab4e28a3ef30038f1"
REDIRECT_URI  <- "http://127.0.0.1:1410/callback"

# 2. Leer todos los encuestados y extraer el playlist_id cuando exista enlace
ruta_excel <- here::here("datos", "respuestas_encuestas_musical2.xlsx")

encuesta <- read_excel(
  ruta_excel,
  sheet = "Respuestas de formulario 1"
) |>
  select(
    cod_persona = codigo,
    enlace      = `Enlace de la lista pública`
  ) |>
  mutate(
    enlace      = str_trim(enlace),
    playlist_id = if_else(
      !is.na(enlace) & enlace != "",
      str_extract(enlace, "(?<=playlist/)[A-Za-z0-9]+"),
      NA_character_
    )
  )

# 3. Autenticación OAuth 2.0 con PKCE (se abre el navegador una vez)
client <- oauth_client(
  id        = CLIENT_ID,
  secret    = CLIENT_SECRET,
  token_url = "https://accounts.spotify.com/api/token",
  name      = "spotify_encuesta_r"
)

token <- oauth_flow_auth_code(
  client       = client,
  auth_url     = "https://accounts.spotify.com/authorize",
  scope        = "playlist-read-private playlist-read-collaborative",
  pkce         = TRUE,
  redirect_uri = REDIRECT_URI
)

# 4. Función que extrae las últimas 50 canciones agregadas y la auditoría
consultar_playlist <- function(cod_persona, enlace, playlist_id, token) {
  if (is.na(enlace) || enlace == "") {
    return(list(
      datos = tibble(),
      auditoria = tibble(
        cod_persona         = cod_persona,
        playlist_id         = NA_character_,
        http_status         = NA_integer_,
        estado              = "Sin enlace de playlist",
        canciones_extraidas = 0L
      )
    ))
  }

  if (is.na(playlist_id)) {
    return(list(
      datos = tibble(),
      auditoria = tibble(
        cod_persona         = cod_persona,
        playlist_id         = NA_character_,
        http_status         = NA_integer_,
        estado              = "Enlace inválido (sin playlist_id)",
        canciones_extraidas = 0L
      )
    ))
  }

  offset  <- 0
  limit   <- 50
  paginas <- list()

  repeat {
    resp <- request(
      paste0("https://api.spotify.com/v1/playlists/", playlist_id, "/items")
    ) |>
      req_url_query(
        limit            = limit,
        offset           = offset,
        additional_types = "track"
      ) |>
      req_auth_bearer_token(token$access_token) |>
      req_retry(max_tries = 3) |>
      req_error(is_error = \(r) FALSE) |>
      req_perform()

    status <- resp_status(resp)

    if (status != 200) {
      estado_txt <- case_when(
        status == 403 ~ "403 Prohibida (playlist de tercero sin permiso)",
        status == 404 ~ "404 No encontrada / algorítmica",
        status == 401 ~ "401 Token expirado o no autorizado",
        status == 429 ~ "429 Límite de peticiones (Rate limit)",
        .default      = paste("Error HTTP", status)
      )

      return(list(
        datos = tibble(),
        auditoria = tibble(
          cod_persona         = cod_persona,
          playlist_id         = playlist_id,
          http_status         = as.integer(status),
          estado              = estado_txt,
          canciones_extraidas = 0L
        )
      ))
    }

    body    <- resp_body_json(resp)
    entries <- body[["items"]]

    if (length(entries) == 0) break

    df_pagina <- imap_dfr(entries, function(entry, idx) {
      track <- entry[["item"]] %||% entry[["track"]]

      if (is.null(track) || isTRUE(entry[["is_local"]]) || is.null(track[["id"]])) {
        return(tibble())
      }

      artistas <- map_chr(track[["artists"]], \(a) a[["name"]] %||% NA_character_) |>
        na.omit() |>
        paste(collapse = ", ")

      tibble(
        cod_persona = cod_persona,
        posición    = offset + idx,
        titulo      = track[["name"]] %||% NA_character_,
        artista     = artistas,
        id_spotify  = track[["id"]],
        added_at    = entry[["added_at"]] %||% NA_character_
      )
    })

    paginas <- append(paginas, list(df_pagina))

    if (is.null(body[["next"]])) break
    offset <- offset + limit
  }

  df_playlist <- bind_rows(paginas)

  if (nrow(df_playlist) > 0) {
    df_playlist <- df_playlist |>
      arrange(desc(added_at), desc(posición)) |>
      slice_head(n = 50) |>
      select(-added_at)
  }

  list(
    datos = df_playlist,
    auditoria = tibble(
      cod_persona         = cod_persona,
      playlist_id         = playlist_id,
      http_status         = 200L,
      estado              = "Exitosa",
      canciones_extraidas = nrow(df_playlist)
    )
  )
}

# 5. Consultar todas las playlists y construir ambas tablas
resultados <- pmap(
  list(encuesta$cod_persona, encuesta$enlace, encuesta$playlist_id),
  \(cod, url, pid) consultar_playlist(cod, url, pid, token)
)

resultado_final <- map_dfr(resultados, "datos") |>
  mutate(canción = row_number(), .before = cod_persona)

tabla_auditoria <- map_dfr(resultados, "auditoria")

print(count(tabla_auditoria, http_status, estado))

# 6. Exportar ambas hojas al archivo Excel dentro de datos/
write_xlsx(
  list(
    canciones = resultado_final,
    auditoria = tabla_auditoria
  ),
  path = here::here("datos", "canciones_encuestados_spotify2.xlsx")
)