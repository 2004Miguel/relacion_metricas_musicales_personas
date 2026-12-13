library(readxl)
library(dplyr)
library(stringr)
library(purrr)
library(tibble)
library(httr2)
library(writexl)

ruta <- here::here("datos", "canciones_encuestados_spotify_completo2.xlsx")
canciones <- read_excel(
  here::here("datos", "canciones_encuestados_spotify_completo2.xlsx")
)
canciones_por_persona <- canciones |>
  count(cod_persona, name = "cantidad_canciones", sort = TRUE)

print(canciones_por_persona, n = Inf)

# 2. Total de personas únicas con canciones registradas
n_distinct(canciones$cod_persona)


canciones <- read_excel(ruta, sheet = "canciones") |>
  mutate(posición = row_number(), .by = cod_persona)

auditoria <- read_excel(ruta, sheet = "auditoria")

write_xlsx(
  list(canciones = canciones, auditoria = auditoria),
  path = ruta
)

###########################3

library(here); library(readxl); library(dplyr)

cat("JSON en carpeta:", length(list.files(here("datos", "raw", "musicbrainz"), pattern = "\\.json$")), "\n")
read_excel(here("datos", "metricas_musicbrainz.xlsx")) |> filter(!is.na(mbid_cancion))

read_excel(here("datos", "metricas_musicbrainz.xlsx"))
