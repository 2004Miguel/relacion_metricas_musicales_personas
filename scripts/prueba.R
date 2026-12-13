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

# Instalar el paquete (solo la primera vez)
install.packages("cld2")

# Cargar el paquete
library(cld2)
# install.packages(c("dplyr", "stringr", "cld2"))

library(dplyr)
library(stringr)
library(cld2)
library(readxl)
library(here)

df_canciones <- read_excel(here("datos", "canciones_final.xlsx"))

# Suponiendo que tu dataset se llama df_canciones y tiene la columna 'titulo'
df_resultado <- df_canciones |>
  mutate(
    # 1. Limpiar etiquetas como "(Remastered)", "(feat. ...)" o "- Radio Edit"
    #    para que no confundan al detector
    titulo_limpio = str_remove(titulo, "\\s*[\\(\\-].*") |> str_squish(),
    
    # 2. Detectar el código ISO del idioma ("en", "es", "fr", etc.)
    idioma = detect_language(titulo_limpio),
    
    # 3. Crear la columna indicadora (TRUE si es inglés, FALSE si no o si es NA)
    es_ingles = if_else(idioma == "en", "Sí", "No", missing = "No")
  ) |>
  select(-titulo_limpio) # Eliminar la columna auxiliar si no la necesitas

print(df_resultado)
write_xlsx(df_resultado, path = here("datos", "canciones_final.xlsx"))

