# Simula crudos minuto a minuto de estabilidad/homogeneidad con 1 h por nivel,
# reciclando los crudos de referencia de cada ronda.
#   - Date/Time: los primeros minutos del crudo de referencia, 7 dias antes
#     (AM/PM pasado a 24 h).
#   - Cada nivel dura LEVEL_MIN minutos, en el mismo orden de la ronda:
#       * los primeros STAB_MIN son los minutos reales de estabilizacion del
#         nivel en la ronda (transicion);
#       * el resto es remuestreo (con reemplazo) de los valores estables de
#         referencia de ese nivel.
#   - <analito>_gen: el valor del nivel.
# Genera ademas el diseno de estabilidad/homogeneidad: un bloque por nivel con
# los minutos estables (STAB_MIN + 1 a LEVEL_MIN).
# DATOS SIMULADOS PARA PRACTICA. No son evidencia de la ronda.
# Uso: Rscript session_outputs/adicionales/simular_crudos_estabilidad_homogeneidad.R
setwd("Z:/pt_app")
out_dir   <- "data_use_cases/data/raw"
tz        <- "America/Bogota"
LEVEL_MIN <- 60L   # duracion de cada nivel
STAB_MIN  <- 15L   # estabilizacion al inicio de cada nivel (fuera del bloque)
SKIP_POOL <- 30L   # minutos iniciales del nivel en la ronda que no entran al pool estable

# Una entrada por ronda; cada analito con su crudo de referencia. Los analitos
# de una ronda se simulan en paralelo (mismas horas), 1 h por nivel.
src <- list(
  ronda_1 = list(seed = 101, an = list(
    co  = list(f = "data_use_cases/data/raw/datos_ronda_1_r.csv",  sep = ";", v = c("co_ref",  "co_gen",  "µmol/mol", "co_calaire_ppm",  "CO_ref",  "CO_gen")),
    so2 = list(f = "data_use_cases/data/raw/datos_ronda_1_r.csv",  sep = ";", v = c("so2_ref", "so2_gen", "nmol/mol", "so2_calaire_ppb", "SO2_ref", "SO2_gen")))),
  ronda_2 = list(seed = 202, an = list(
    o3  = list(f = "data_use_cases/data/raw/datos_ronda_2a_r.csv", sep = ";", v = c("O3_ref",  "O3_gen",  "nmol/mol", "o3_calaire_ppb",  "O3_ref",  "O3_gen")),
    no  = list(f = "data_use_cases/data/raw/datos_ronda_2b_r.csv", sep = ";", v = c("NO_ref",  "NO_gen",  "nmol/mol", "no_calaire_ppb",  "NO_ref",  "NO_gen")),
    no2 = list(f = "data_use_cases/data/raw/datos_ronda_2c_r.csv", sep = ";", v = c("NO2_ref", "NO2_gen", "nmol/mol", "no2_calaire_ppb", "NO2_ref", "NO2_gen")))),
  ronda_3 = list(seed = 303, an = list(
    o3  = list(f = "Z:/calaire-ea/docs/data/R3_O3.csv",  sep = ",", v = c("o3_4UDY72",  "o3_gen",  "nmol/mol", "o3_calaire_ppb",  "O3_ref",  "O3_gen")),
    no  = list(f = "Z:/calaire-ea/docs/data/R3_NO.csv",  sep = ",", v = c("no_4UDY72",  "no_gen",  "nmol/mol", "no_calaire_ppb",  "NO_ref",  "NO_gen")),
    no2 = list(f = "Z:/calaire-ea/docs/data/R3_NO2.csv", sep = ",", v = c("no2_4UDY72", "no2_gen", "nmol/mol", "no2_calaire_ppb", "NO2_ref", "NO2_gen"))))
)

read_ref <- function(f, sep) {
  d <- read.table(f, sep = sep, header = TRUE, check.names = FALSE, stringsAsFactors = FALSE,
                  strip.white = TRUE, quote = "\"", comment.char = "")
  names(d) <- trimws(names(d))
  if (!"Date" %in% names(d)) {                       # R3: "date time" en una sola columna
    dt <- trimws(d[[1]]); d$Date <- sub(" .*", "", dt); d$Time <- sub("^[^ ]+ ", "", dt)
  }
  d[nzchar(trimws(d$Date)) & !is.na(d$Date), , drop = FALSE]
}

# Fecha texto 7 dias atras conservando su formato (m/d/yyyy o mm/dd/yy).
shift_date <- function(x) {
  x <- trimws(x)
  long <- grepl("/[0-9]{4}$", x)
  d <- as.Date(x, format = ifelse(long, "%m/%d/%Y", "%m/%d/%y")) - 7
  ifelse(long, sprintf("%d/%d/%s", as.integer(format(d, "%m")), as.integer(format(d, "%d")), format(d, "%Y")),
         format(d, "%m/%d/%y"))
}
# Hora AM/PM -> 24 h (el preprocesador no la interpreta en locale es).
to24 <- function(t) {
  t <- trimws(t); ampm <- grepl("[AP]M$", t, ignore.case = TRUE)
  if (!any(ampm)) return(t)
  h <- as.integer(sub(":.*", "", t[ampm])); m <- sub("^[0-9]+:([0-9]{2}).*", "\\1", t[ampm])
  pm <- grepl("PM$", t[ampm], ignore.case = TRUE)
  h <- ifelse(pm & h < 12, h + 12, ifelse(!pm & h == 12, 0, h))
  t[ampm] <- sprintf("%02d:%s", h, m); t
}
to_ts <- function(date_txt, time_txt) {
  dd <- trimws(date_txt)
  dd <- as.Date(dd, format = ifelse(grepl("/[0-9]{4}$", dd), "%m/%d/%Y", "%m/%d/%y"))
  as.POSIXct(paste(dd, time_txt), format = "%Y-%m-%d %H:%M", tz = tz)
}

resumen <- list()
for (rn in names(src)) {
  S <- src[[rn]]; set.seed(S$seed)
  refs <- lapply(S$an, function(A) read_ref(A$f, A$sep))
  d <- refs[[1]]   # el primer analito da la fecha/hora de inicio

  # Niveles de cada analito, en el orden de la ronda
  lev <- lapply(names(S$an), function(nm) {
    a <- S$an[[nm]]$v; dd <- refs[[nm]]
    x <- suppressWarnings(as.numeric(dd[[a[1]]])); g <- suppressWarnings(as.numeric(dd[[a[2]]]))
    key <- ifelse(is.na(g), "NA", format(g)); r <- rle(key)
    ends <- cumsum(r$lengths); starts <- ends - r$lengths + 1
    out <- list()
    for (k in seq_along(r$values)) {
      if (r$values[k] == "NA") next
      idx  <- starts[k]:ends[k]
      keep <- if (length(idx) > SKIP_POOL + 30) idx[-seq_len(SKIP_POOL)] else idx[-seq_len(min(STAB_MIN, length(idx) - 10))]
      pool <- x[keep]; pool <- pool[!is.na(pool)]
      if (length(pool) > 10) { md <- median(pool); s_r <- max(mad(pool), 1e-3); pool <- pool[abs(pool - md) <= 4 * s_r] }
      trans <- x[idx[seq_len(min(STAB_MIN, length(idx)))]]
      out[[length(out) + 1]] <- list(level = as.numeric(r$values[k]), pool = pool, trans = trans)
    }
    out
  })
  names(lev) <- names(S$an)
  n_lev <- max(sapply(lev, length))
  N <- n_lev * LEVEL_MIN
  if (N > nrow(d)) stop(rn, ": el crudo de referencia tiene menos de ", N, " minutos")

  # Inicio: primer minuto del crudo de referencia, 7 dias antes; luego minutos seguidos.
  d0   <- shift_date(d$Date[1]); t0 <- to24(d$Time[1])
  ts   <- to_ts(d0, t0) + 60 * (seq_len(N) - 1)
  long <- grepl("/[0-9]{4}$", trimws(d0))
  date_txt <- if (long) sprintf("%d/%d/%s", as.integer(format(ts, "%m")), as.integer(format(ts, "%d")), format(ts, "%Y")) else format(ts, "%m/%d/%y")
  time_txt <- format(ts, "%H:%M")
  if (grepl("^[0-9]:", t0) || any(grepl("^[0-9]:", trimws(d$Time)))) time_txt <- sub("^0([0-9]:)", "\\1", time_txt)
  out <- data.frame(Date = date_txt, Time = time_txt, stringsAsFactors = FALSE)
  design <- list()
  for (p in names(S$an)) {
    a <- S$an[[p]]$v; refv <- rep(NA_real_, N); genv <- rep(NA_real_, N)
    for (b in seq_along(lev[[p]])) {
      L <- lev[[p]][[b]]
      i <- ((b - 1) * LEVEL_MIN + 1):(b * LEVEL_MIN)
      n_tr <- length(L$trans)
      refv[i[seq_len(n_tr)]] <- L$trans
      refv[i[(n_tr + 1):LEVEL_MIN]] <- round(sample(L$pool, LEVEL_MIN - n_tr, replace = TRUE), 3)
      genv[i] <- L$level
      blk <- i[(STAB_MIN + 1):LEVEL_MIN]
      lab <- paste0(L$level, "-", a[3])
      design[[length(design) + 1]] <- data.frame(
        source = "estabilidad_homogeneidad", pollutant = p, instrument = paste0(p, "_ref"), level = lab,
        replicate = 1L, sample_id = NA, study_type = "stability_homogeneity",
        start_timestamp = format(ts[min(blk)], "%Y-%m-%d %H:%M"), end_timestamp = format(ts[max(blk)], "%Y-%m-%d %H:%M"),
        source_column = a[4], unit = a[3], notes = paste0("simulado_1h_", p, "_", L$level), stringsAsFactors = FALSE)
      resumen[[length(resumen) + 1]] <- data.frame(archivo = rn, pollutant = p, level = lab,
        minutos_bloque = length(blk), media_ref = round(mean(L$pool), 3), sd_ref = round(sd(L$pool), 3),
        media_sim = round(mean(refv[blk]), 3), sd_sim = round(sd(refv[blk]), 3))
    }
    out[[a[5]]] <- refv; out[[a[6]]] <- genv
  }
  design <- do.call(rbind, design)
  design <- design[order(design$start_timestamp, design$pollutant), ]; design$sample_id <- seq_len(nrow(design))
  write.table(out, file.path(out_dir, paste0("datos_estabilidad_homogeneidad_", rn, ".csv")),
              sep = ";", row.names = FALSE, quote = FALSE, na = "", fileEncoding = "UTF-8")
  write.csv(design, file.path(out_dir, paste0("diseno_estabilidad_homogeneidad_", rn, ".csv")),
            row.names = FALSE, fileEncoding = "UTF-8")
  cat(rn, ":", N, "filas |", nrow(design), "bloques |", out$Date[1], out$Time[1], "->", out$Date[N], out$Time[N], "\n")
}
write.csv(do.call(rbind, resumen), file.path(out_dir, "resumen_simulacion_estabilidad_homogeneidad.csv"), row.names = FALSE)
