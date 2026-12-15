library(here)
library(readxl)

archivo <- here("datos", "canciones_encuestados_spotify_completo2.xlsx")
if (!file.exists(archivo)) {
  stop("Falta la instantánea local de canciones y sus IDs: ", archivo,
       call. = FALSE)
}

hojas <- excel_sheets(archivo)
if (!all(c("canciones", "auditoria") %in% hojas)) {
  stop("La instantánea completa debe contener las hojas canciones y auditoria.",
       call. = FALSE)
}

message("Instantánea local de canciones manuales disponible: ", archivo)
