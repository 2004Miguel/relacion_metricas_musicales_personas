library(tidyverse)

raw <- readxl::read_excel(
  here::here("datos", "respuestas_encuestas_musical2.xlsx"),
  sheet = "Respuestas de formulario 1"
)

# Nos quedamos con las 18 primeras columnas (las socioeconómicas)
d <- raw |>
  select(1:18) |>
  set_names(c("marca", "consentimiento", "edad", "sexo", "estrato", "zona",
              "municipio", "nivel_educativo", "nivel_educativo_padres",
              "ocupacion", "ingreso_smmlv", "unal", "dias_actividad_fisica",
              "horas_estudio_trabajo_sem", "horas_musica_dia", "nivel_ingles",
              "cuenta_spotify", "enlace_lista"))

# Revisión (solo mirar, no cambia nada)
nrow(d)
d |> filter(as.numeric(edad) < 18) |> select(marca, edad)
d |> select(consentimiento, sexo, estrato, zona, nivel_educativo,
            nivel_educativo_padres, ocupacion, ingreso_smmlv, unal,
            horas_musica_dia, nivel_ingles, cuenta_spotify) |>
  map(\(x) sort(unique(x)))
d |> count(marca) |> filter(n > 1)

# ---- 2) Códigos y tipos correctos ----
d <- d |> mutate(codigo = sprintf("G01-P%02d", row_number()))  # las filas ya vienen en orden de llegada

niv <- c("Primaria", "Secundaria", "Técnico/Tecnólogo", "Pregrado", "Posgrado")

socio <- d |>
   mutate(across(where(is.character), \(x) na_if(str_squish(str_replace_all(x, "[–—]", "-")), "Prefiero no responder"))) |>
  mutate(
    edad = as.numeric(edad),
    sexo = factor(sexo),
    estrato = factor(estrato, levels = 1:6, ordered = TRUE),
    zona = factor(zona),
    nivel_educativo = factor(nivel_educativo, levels = niv, ordered = TRUE),
    nivel_educativo_padres = factor(nivel_educativo_padres, levels = niv, ordered = TRUE),
    ocupacion = factor(ocupacion),
    ingreso_smmlv = factor(ingreso_smmlv, ordered = TRUE,
                           levels = c("Menos de 1", "1-2", "2-4", "4-6", "Más de 6")),
    unal = factor(unal),
    dias_actividad_fisica = as.numeric(dias_actividad_fisica),
    horas_estudio_trabajo_sem = as.numeric(horas_estudio_trabajo_sem),
    horas_musica_dia = factor(horas_musica_dia, ordered = TRUE,
                              levels = c("Menos de 1", "1-3", "Más de 3")),
    nivel_ingles = factor(nivel_ingles, ordered = TRUE,
                          levels = c("Básico", "Intermedio", "Avanzado")),
    cuenta_spotify = factor(cuenta_spotify),
    menor18 = edad < 18
  ) |>
  select(codigo, edad, sexo, estrato, zona, municipio, nivel_educativo,
         nivel_educativo_padres, ocupacion, ingreso_smmlv, unal,
         dias_actividad_fisica, horas_estudio_trabajo_sem, horas_musica_dia,
         nivel_ingles, cuenta_spotify, menor18)

write_csv(socio, "datos/socio.csv")

# Bitácora (se genera sola; no abrir este CSV en Excel/ONLYOFFICE)
bit <- d |>
  mutate(
    edad_n = as.numeric(edad),
    id_lista = str_extract(enlace_lista, "playlist/[A-Za-z0-9]+"),
    repetida = !is.na(id_lista) & (duplicated(id_lista) | duplicated(id_lista, fromLast = TRUE)),
    marca = format(lubridate::dmy_hms(marca), "%Y-%m-%d %H:%M:%S"),
    via_lista = if_else(is.na(enlace_lista), "declarada", "spotify"),
    encuestador = "",
    pregunta_inicial = "",
    decision_limpieza = str_c(
      if_else(edad_n < 18, "menor de 18, marcado, decisión pendiente del grupo; ", ""),
      if_else(edad_n < 10, "edad no plausible, posible error de digitación; ", ""),
      if_else(repetida, "enlace repetido (mismo ID), posible lista generada; ", "")
    ) |> str_remove("; $")
  ) |>
  select(codigo, marca, encuestador, via_lista, pregunta_inicial, decision_limpieza)

write_csv(bit, "datos/bitacora.csv")

# ---- 3) Chequeos ----
cat("Faltantes por columna:\n"); print(colSums(is.na(socio)))
cat("UNAL:\n"); print(count(socio, unal))
cat("Menores de 18:\n"); print(socio |> filter(menor18) |> select(codigo, edad))
print(socio |> select(codigo, edad, unal), n = Inf)

# ---- 4) Descriptiva univariada ----
cats <- c(socio |> select(where(is.factor)) |> names(), "municipio")

tablas <- map(cats, \(v) socio |> count(.data[[v]]) |> mutate(prop = round(n / sum(n), 3)))
names(tablas) <- cats
tablas

walk(cats, \(v) {
  p <- ggplot(socio, aes(.data[[v]])) + geom_bar() +
    labs(title = v, x = NULL, y = "n") + theme_minimal() +
    theme(axis.text.x = element_text(angle = 30, hjust = 1))
  ggsave(sprintf("docs/figuras/bar_%s.png", v), p, width = 6, height = 4)
})

resumen <- socio |>
  select(edad, horas_estudio_trabajo_sem, dias_actividad_fisica) |>
  pivot_longer(everything(), names_to = "variable") |>
  group_by(variable) |>
  summarise(media = mean(value, na.rm = TRUE), mediana = median(value, na.rm = TRUE),
            sd = sd(value, na.rm = TRUE),
            q1 = quantile(value, .25, na.rm = TRUE), q3 = quantile(value, .75, na.rm = TRUE))
resumen
write_csv(resumen, "docs/resumen_numericas.csv")