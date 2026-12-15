library(here)
library(readxl)

archivo <- here("datos", "canciones_encuestados_spotify2.xlsx")
if (!file.exists(archivo)) {
  stop("Falta la instantánea local de playlists: ", archivo, call. = FALSE)
}

hojas <- excel_sheets(archivo)
if (!all(c("canciones", "auditoria") %in% hojas)) {
  stop("La instantánea de playlists debe contener las hojas canciones y auditoria.",
       call. = FALSE)
}

message("Instantánea local de playlists disponible: ", archivo)
