# Tablas de niveles/generadores (preprocesador pt_app)

Archivo que la GUI pide como **tabla de niveles/generadores**. El pipeline lo
busca por defecto como `data/metadata/niveles_calaire.csv` (o se pasa con
`--levels`).

| Archivo | Ronda | Analitos |
|---|---|---|
| `plantilla_niveles_calaire.csv` | Plantilla general | co, so2, no, no2, nox, o3 |
| `niveles_ronda_1.csv` | R1 (abril 2026) | co, so2 |
| `niveles_ronda_2.csv` | R2 (2a O3, 2b NO, 2c NO2) | o3, no, no2 |
| `niveles_ronda_3.csv` | R3 (julio 2026) | o3, no, no2 |

## Columnas

- `pollutant`: analito en minusculas (`co`, `so2`, `no`, `no2`, `nox`, `o3`).
- `unit`: `µmol/mol` para CO, `nmol/mol` para el resto. Debe ser exactamente
  ese texto: el codigo identifica el nivel 0 comparando con `0-µmol/mol` y
  `0-nmol/mol`.
- `generator_col`: nombre **normalizado** de la columna del generador en el
  archivo crudo. El preprocesador renombra `CO_gen`/`co_gen` -> `co_gen_ppm`,
  `SO2_gen` -> `so2_gen_ppb`, `NO_gen` -> `no_gen_ppb`, `NO2_gen` -> `no2_gen_ppb`,
  `NOx_gen` -> `nox_gen_ppb`, `O3_gen` -> `o3_gen_ppb`.

Guardar en UTF-8. Un analito cuya columna de generador o de referencia no este
en el crudo se omite sin error.

## Para crear la tabla de una ronda nueva

1. Copiar `plantilla_niveles_calaire.csv`.
2. Dejar solo las filas de los analitos de la ronda.
3. Verificar que el crudo traiga `Date`, `Time` (columnas separadas),
   `<analito>_ref`, `<analito>_gen` y, si aplica, `<analito>_p1`.
