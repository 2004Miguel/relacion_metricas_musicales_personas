library(here)
library(readxl)
library(writexl)
library(dplyr)
library(stringr)

# --- 1. CARGAR AMBOS DATASETS ---
canciones <- read_excel(here("datos", "canciones_encuestados_spotify_completo2.xlsx"))          # Ajusta al nombre real
metricas  <- read_excel(here("datos", "metricas_reccobeats.xlsx"))

# --- 2. NORMALIZAR LA CLAVE DE CRUCE (id_spotify) ---
# Garantiza que el formato coincida con el usado al descargar las métricas
canciones_prep <- canciones |>
  mutate(
    id_cruce = str_trim(as.character(id_spotify)),
    id_cruce = str_remove(id_cruce, "^https://open\\.spotify\\.com/track/"),
    id_cruce = str_remove(id_cruce, "\\?.*$")
  )

metricas_unicas <- metricas |>
  mutate(id_spotify = str_trim(as.character(id_spotify))) |>
  filter(!is.na(id_spotify), id_spotify != "") |>
  distinct(id_spotify, .keep_all = TRUE)

# --- 3. UNIÓN CON LEFT JOIN ---
dataset_final <- canciones_prep |>
  left_join(
    metricas_unicas,
    by = c("id_cruce" = "id_spotify"),
    relationship = "many-to-one"
  ) |>
  select(-id_cruce)

# --- 4. VERIFICACIÓN DEL CRUCE ---
cat("Filas en el dataset original:    ", nrow(canciones), "\n")
cat("Filas después del cruce:         ", nrow(dataset_final), "\n")
cat("Registros con métricas válidas:  ", sum(!is.na(dataset_final$danceability)), "\n")
cat("Registros sin métricas (NA):     ", sum(is.na(dataset_final$danceability)), "\n")

# --- 5. EXPORTAR DATASET CONSOLIDADO ---
write_xlsx(dataset_final, here("datos", "canciones_con_metricas.xlsx"))