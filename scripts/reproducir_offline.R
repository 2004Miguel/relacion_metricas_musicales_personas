root <- here::here()
setwd(root)

paquetes <- c(
  "here", "readxl", "writexl", "jsonlite", "dplyr", "purrr",
  "stringr", "tidyverse", "lubridate", "cld2"
)
faltantes <- paquetes[
  !vapply(paquetes, requireNamespace, logical(1), quietly = TRUE)
]
if (length(faltantes) > 0) {
  stop(
    "Instala previamente estos paquetes de R para ejecutar el flujo offline: ",
    paste(faltantes, collapse = ", "),
    call. = FALSE
  )
}

pasos <- c(
  "scripts/canciones_playlist.R",
  "scripts/canciones_manuales.R",
  "scripts/01_socio_limpieza.R",
  "scripts/metricas_canciones.R",
  "scripts/union_metricas_canciones.R",
  "scripts/deezer_metricas.R",
  "scripts/musicbrain_metricas.R",
  "scripts/prueba.R"
)

for (paso in pasos) {
  message("\n==> ", paso)
  sys.source(file.path(root, paso), envir = .GlobalEnv)
}

message("\nReproducción offline completada.")
