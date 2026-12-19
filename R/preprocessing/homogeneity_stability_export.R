# Archivos de homogeneidad y estabilidad para el modulo de analisis.
#
# A partir del crudo minuto a minuto de estabilidad/homogeneidad y de su
# diseno, arma por analito/nivel los conjuntos que carga el analisis
# ("1. Datos de Homogeneidad" y "2. Datos de Estabilidad"):
#   pollutant, run, level, replicate, sample_id, value
#
# Metodo determinista (sin remuestreo ni simulacion): paquetes de promedios
# minutales consecutivos.
#   1. Se toman, en orden de tiempo, los minutos validos de los bloques del
#      diseno del analito/nivel (el diseno ya excluye la estabilizacion).
#   2. Se cortan 20 paquetes consecutivos de L = floor(n / 20) minutos
#      (los minutos sobrantes al final no se usan).
#   3. Valor de cada paquete = media de sus L minutos.
#   4. Homogeneidad: muestra i = paquetes 2i-1 (replica 1) y 2i (replica 2),
#      i = 1..10. Las dos replicas de una muestra son contiguas en el tiempo:
#      la diferencia entre replicas es ruido de corto plazo y la diferencia
#      entre muestras recoge la deriva a lo largo del nivel.
#   5. Estabilidad: el final del nivel, paquetes 17-20 (muestras 9 y 10 de
#      homogeneidad). El analisis compara su media con la media de
#      homogeneidad: si hay deriva, el final se separa de la media general.
#   run = corrida_k, segun el orden de aparicion del nivel en el diseno.

build_homogeneity_stability <- function(clean_data, design, tz = "America/Bogota",
                                         n_samples = 10L, n_replicates = 2L,
                                         n_stab_samples = 2L) {
  design <- design[order(design$start_timestamp), , drop = FALSE]
  keys <- unique(design[, c("pollutant", "level")])
  n_packets <- n_samples * n_replicates

  hom <- list(); stab <- list(); reg <- list()
  for (p in unique(keys$pollutant)) {
    lv_p <- keys$level[keys$pollutant == p]
    for (k in seq_along(lv_p)) {
      lv   <- lv_p[k]
      rows <- design[design$pollutant == p & design$level == lv, , drop = FALSE]
      mins <- do.call(rbind, lapply(seq_len(nrow(rows)), function(i) {
        r   <- rows[i, ]
        col <- r$source_column
        if (!col %in% names(clean_data)) return(NULL)
        s <- as.POSIXct(r$start_timestamp, format = "%Y-%m-%d %H:%M", tz = tz)
        e <- as.POSIXct(r$end_timestamp,   format = "%Y-%m-%d %H:%M", tz = tz)
        sel <- !is.na(clean_data$timestamp) & clean_data$timestamp >= s & clean_data$timestamp <= e
        data.frame(timestamp = clean_data$timestamp[sel], value = as.numeric(clean_data[[col]][sel]))
      }))
      if (is.null(mins)) mins <- data.frame(timestamp = as.POSIXct(character(0)), value = numeric(0))
      mins <- mins[!is.na(mins$value), , drop = FALSE]
      mins <- mins[order(mins$timestamp), , drop = FALSE]
      n <- nrow(mins)
      L <- n %/% n_packets
      if (L < 1) {
        warning("Homogeneidad/estabilidad: ", p, " ", lv, " tiene ", n,
                " minutos validos (< ", n_packets, "); se omite")
        next
      }
      idx <- split(seq_len(L * n_packets), rep(seq_len(n_packets), each = L))
      pk_mean  <- vapply(idx, function(i) round(mean(mins$value[i]), 3), numeric(1))
      pk_start <- vapply(idx, function(i) format(mins$timestamp[min(i)], "%Y-%m-%d %H:%M"), character(1))
      pk_end   <- vapply(idx, function(i) format(mins$timestamp[max(i)], "%Y-%m-%d %H:%M"), character(1))

      run <- paste0("corrida_", k)
      sample_id <- rep(seq_len(n_samples), each = n_replicates)
      replicate <- rep(seq_len(n_replicates), times = n_samples)
      h <- data.frame(pollutant = p, run = run, level = lv, replicate = replicate,
                      sample_id = sample_id, value = unname(pk_mean), stringsAsFactors = FALSE)
      hom[[length(hom) + 1]] <- h[order(h$replicate, h$sample_id), ]

      st_pk <- (n_packets - n_stab_samples * n_replicates + 1):n_packets
      s <- data.frame(pollutant = p, run = run, level = lv,
                      replicate = rep(seq_len(n_replicates), times = n_stab_samples),
                      sample_id = rep(seq_len(n_stab_samples), each = n_replicates),
                      value = unname(pk_mean[st_pk]), stringsAsFactors = FALSE)
      stab[[length(stab) + 1]] <- s[order(s$replicate, s$sample_id), ]

      reg[[length(reg) + 1]] <- data.frame(
        pollutant = p, run = run, level = lv, packet = seq_len(n_packets),
        uso = ifelse(seq_len(n_packets) %in% st_pk, "homogeneidad+estabilidad", "homogeneidad"),
        hom_sample_id = sample_id, hom_replicate = replicate,
        start = unname(pk_start), end = unname(pk_end), minutes = L, value = unname(pk_mean),
        minutos_validos_nivel = n, minutos_sin_usar = n - L * n_packets,
        stringsAsFactors = FALSE)
    }
  }
  list(homogeneity = do.call(rbind, hom), stability = do.call(rbind, stab),
       register = do.call(rbind, reg))
}

write_homogeneity_stability <- function(clean_data, design, output_dir,
                                         round_id = NULL, tz = "America/Bogota") {
  he <- build_homogeneity_stability(clean_data, design, tz = tz)
  prefix <- if (is.null(round_id) || !nzchar(round_id)) "ronda" else paste0("ronda_", round_id)
  paths <- c(
    homogeneity = file.path(output_dir, paste0(prefix, "_homogeneidad.csv")),
    stability   = file.path(output_dir, paste0(prefix, "_estabilidad.csv")),
    register    = file.path(output_dir, paste0(prefix, "_homogeneidad_estabilidad_registro.csv"))
  )
  write.csv(he$homogeneity, paths[["homogeneity"]], row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(he$stability,   paths[["stability"]],   row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(he$register,    paths[["register"]],    row.names = FALSE, fileEncoding = "UTF-8")
  invisible(c(he, list(paths = paths)))
}
