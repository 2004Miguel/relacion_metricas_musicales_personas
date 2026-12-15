library(here)
library(readxl)
library(writexl)
library(dplyr)
library(stringr)
library(cld2)

ruta <- here("datos", "canciones_final.xlsx")
if (!file.exists(ruta)) {
  stop("Falta el dataset consolidado: ", ruta, call. = FALSE)
}

df_resultado <- read_excel(ruta) |>
  mutate(
    titulo_limpio = str_remove(titulo, "\\s*[\\(\\-].*") |> str_squish(),
    idioma = detect_language(titulo_limpio),
    es_ingles = if_else(idioma == "en", "Sí", "No", missing = "No")
  ) |>
  select(-titulo_limpio)

write_xlsx(df_resultado, path = ruta)
message("Idioma añadido al dataset local: ", ruta)
