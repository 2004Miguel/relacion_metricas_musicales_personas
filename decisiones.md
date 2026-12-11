# Decisiones de limpieza (Persona 1)

## Tamaño de la muestra
- La hoja de respuestas tiene **31 filas**; la guía pide 30 personas distintas.
- No hay marcas temporales repetidas. La última respuesta (G03-P31, 09/12/2026 16:39, 59 años) llegó casi 3 horas después de la anterior.
- Decisión: [completar con el grupo: se mantiene / se excluye G03-P31].

## Menores de 18 años
- Hay **8 respuestas** con edad menor de 18: G03-P01 (15), P08 (16), P09 (16), P14 (8), P20 (16), P23 (17), P29 (15), P30 (17). La guía mencionaba 2.
- Se marcan con `menor18 = TRUE` en `socio.csv`; no se borran.
- G03-P14 (8 años) parece un error de digitación. No se corrigió; se consulta con el grupo.
- Decisión sobre incluirlos y consentimiento de acudiente: [completar con el grupo y el profesor].

## Enlaces de Spotify sospechosos
- Seis enlaces corresponden a listas propias de Spotify (código `37i9dQZ`): G03-P10, P12, P20, P21, P27 y P30.
- G03-P20 y G03-P27 tienen exactamente la misma lista (mismo ID), por lo que probablemente no es una lista personal.
- Se mantienen en la base y quedan anotados en la bitácora.
- Decisión sobre incluirlos o no en el análisis musical: [completar con el grupo].
- Nueve personas no dieron enlace y declararon sus canciones: G03-P03, P04, P05, P14, P15, P16, P17, P25 y P31.
## Ingreso y nivel de inglés
- "Prefiero no responder" se codificó como NA.
- `ingreso_smmlv`: 5 NA (16 %). `nivel_ingles`: 4 NA (13 %). No se imputan; los análisis con estas variables usan casos completos.

## Otras decisiones
- Los rangos de ingreso y de horas de música usaban un guion largo (–) en la hoja; se unificó a guion corto (-) antes de convertir a factor.
- UNAL: 4 personas (máximo permitido: 10).
- El enlace de la lista pública no se incluye en `socio.csv` para proteger la identidad.
- Códigos anónimos G03-P01 a G03-P31, asignados según el orden de llegada de la hoja.