library(readxl)
library(dplyr)
library(stringr)
library(purrr)
library(tibble)
library(httr2)
library(writexl)

canciones <- read_excel(
  here::here("datos", "canciones_encuestados_spotify.xlsx")
)|>
  mutate(cod_persona = str_replace(cod_persona, "^G03", "G01"))

canciones_por_persona <- canciones |>
  count(cod_persona, name = "cantidad_canciones", sort = TRUE)

print(canciones_por_persona, n = Inf)

# 2. Total de personas únicas con canciones registradas
n_distinct(canciones$cod_persona)