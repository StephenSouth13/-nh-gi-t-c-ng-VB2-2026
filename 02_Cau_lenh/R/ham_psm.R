# =====================================================================================
# ham_psm.R - CÁC HÀM DÙNG CHUNG CHO CÂU 3 VÀ CÂU 4 (viết lại bằng R từ psmlib.py)
# Gồm: điểm xu hướng (logit), vùng hỗ trợ chung, so khớp láng giềng gần nhất có hoàn lại
# (caliper, sai số chuẩn Abadie-Imbens 2006), so khớp hạt nhân Epanechnikov / bán kính,
# IPW-ATT, bootstrap, chênh lệch chuẩn hóa (SMD), cận Rosenbaum (Wilcoxon signed-rank).
# Thuật toán giống hệt bản Python nên ước lượng điểm trùng khớp; riêng sai số chuẩn
# bootstrap khác nhẹ vì bộ sinh số ngẫu nhiên của R khác Python.
# =====================================================================================

# Mô hình logit cho điểm xu hướng; trả về mô hình, điểm xu hướng, pseudo R2 McFadden
logit_ps <- function(df, treat, covs) {
  f <- as.formula(paste(treat, "~", paste(covs, collapse = " + ")))
  m <- suppressWarnings(glm(f, data = df, family = binomial("logit"), control = glm.control(maxit = 200)))
  m0 <- suppressWarnings(glm(as.formula(paste(treat, "~ 1")), data = df, family = binomial("logit")))
  ll <- as.numeric(logLik(m)); ll0 <- as.numeric(logLik(m0))
  list(model = m, ps = as.numeric(fitted(m)), pR2 = 1 - ll / ll0, LR = 2 * (ll - ll0),
       LRp = pchisq(2 * (ll - ll0), df = length(covs), lower.tail = FALSE), ll = ll, N = nobs(m))
}

# Vùng hỗ trợ chung theo quy tắc min-max
common_support <- function(ps, d) {
  lo <- max(min(ps[d == 0]), min(ps[d == 1])); hi <- min(max(ps[d == 0]), max(ps[d == 1]))
  list(keep = ps >= lo & ps <= hi, lo = lo, hi = hi)
}

# Chỉ số M láng giềng gần nhất (trong nhóm đối chứng) cho từng đơn vị xử lý
nn_idx <- function(ps_t, ps_c, M) {
  ord <- order(ps_c); sc <- ps_c[ord]; n <- length(sc)
  idx <- matrix(0L, length(ps_t), M); dist <- matrix(0, length(ps_t), M)
  for (i in seq_along(ps_t)) {
    p <- ps_t[i]
    j <- findInterval(p, sc, left.open = TRUE)          # số đối chứng có ps < p (như searchsorted)
    lo <- max(0, j - M); hi <- min(n, j + M)
    cand <- (lo + 1):hi
    dd <- abs(sc[cand] - p)
    k <- order(dd)[1:M]
    idx[i, ] <- ord[cand[k]]; dist[i, ] <- dd[k]
  }
  list(idx = idx, dist = dist)
}

# ATT bằng so khớp M láng giềng gần nhất có hoàn lại, sai số chuẩn Abadie-Imbens (2006)
nn_match <- function(y, d, ps, M = 1, caliper = NULL, se = TRUE) {
  it <- which(d == 1); ic <- which(d == 0)
  r <- nn_idx(ps[it], ps[ic], M)
  keep <- if (is.null(caliper)) rep(TRUE, length(it)) else r$dist[, 1] <= caliper
  idx_k <- r$idx[keep, , drop = FALSE]; dist_k <- r$dist[keep, , drop = FALSE]
  valid <- if (is.null(caliper)) matrix(TRUE, nrow(idx_k), M) else dist_k <= caliper
  y0hat <- sapply(seq_len(nrow(idx_k)), function(i) mean(y[ic[idx_k[i, valid[i, ]]]]))
  tau <- y[it[keep]] - y0hat; att <- mean(tau); N1 <- length(tau)
  K <- numeric(length(ic)); Kp <- numeric(length(ic))
  for (i in seq_len(nrow(idx_k))) {
    v <- idx_k[i, valid[i, ]]; m <- length(v)
    K[v] <- K[v] + 1 / m; Kp[v] <- Kp[v] + 1 / m^2
  }
  out <- list(att = att, n_treated = N1, n_treated_off = sum(!keep), n_controls_used = sum(K > 0),
              weights_c = K, idx_t = it[keep])
  if (se) {
    psc <- ps[ic]; ord <- order(psc); sc <- psc[ord]; yc <- y[ic][ord]; n <- length(sc)
    sig2 <- numeric(n)
    for (pos in 1:n) {
      cands <- c(pos - 1, pos + 1); cands <- cands[cands >= 1 & cands <= n]
      q <- cands[which.min(abs(sc[cands] - sc[pos]))]
      sig2[ord[pos]] <- 0.5 * (yc[pos] - yc[q])^2
    }
    out$se <- sqrt((sum((tau - att)^2) + sum((K^2 - Kp) * sig2)) / N1^2)
  }
  out
}

# Trọng số đối chứng: hạt nhân Epanechnikov (băng thông bw) hoặc bán kính (radius)
kernel_weights <- function(d, ps, bw = 0.06, radius = NULL) {
  it <- which(d == 1); ic <- which(d == 0)
  U <- outer(ps[it], ps[ic], function(a, b) b - a)
  if (!is.null(radius)) Wm <- (abs(U) <= radius) * 1 else { Z <- U / bw; Wm <- pmax(0.75 * (1 - Z^2), 0) }
  s <- rowSums(Wm); used <- s > 0
  W <- colSums(Wm[used, , drop = FALSE] / s[used])
  list(it = it[used], ic = ic, W = W)
}
kernel_att <- function(y, d, ps, bw = 0.06, radius = NULL) {
  k <- kernel_weights(d, ps, bw, radius)
  list(att = mean(y[k$it]) - sum(k$W * y[k$ic]) / length(k$it), n_treated = length(k$it),
       n_controls_used = sum(k$W > 0), weights_c = k$W, idx_t = k$it)
}

# IPW cho ATT: đối chứng có trọng số ps/(1-ps)
ipw_att <- function(y, d, ps) {
  w <- ps / (1 - ps)
  mean(y[d == 1]) - sum(w[d == 0] * y[d == 0]) / sum(w[d == 0])
}

# Bootstrap: lấy mẫu lại có hoàn lại B lần, trả về độ lệch chuẩn của ước lượng
bootstrap_se <- function(fun, n, B = 500, seed = 12345) {
  set.seed(seed)
  v <- sapply(1:B, function(b) tryCatch(fun(sample.int(n, n, replace = TRUE)), error = function(e) NA))
  sd(v, na.rm = TRUE)
}
# Bootstrap cho nhiều biến kết quả cùng lúc: fun(idx) trả về một vectơ (mỗi phần tử một biến kết quả).
# Cùng một mẫu lặp được dùng cho mọi biến kết quả (giống bản Python, vốn dùng cùng hạt giống cho từng biến).
bootstrap_se_nhieu <- function(fun, n, B = 500, seed = 12345) {
  set.seed(seed)
  v <- t(sapply(1:B, function(b) tryCatch(fun(sample.int(n, n, replace = TRUE)), error = function(e) NA)))
  apply(v, 2, sd, na.rm = TRUE)
}

# Hiệu ứng biên trung bình của logit (như statsmodels get_margeff(at = "overall")), sai số chuẩn theo phương pháp delta
mfx_logit <- function(m) {
  X <- model.matrix(m); b <- coef(m); p <- as.numeric(plogis(X %*% b)); g <- p * (1 - p)
  me <- mean(g) * b
  J <- mean(g) * diag(length(b)) + outer(b, colMeans(g * (1 - 2 * p) * X))
  se <- sqrt(diag(J %*% vcov(m) %*% t(J)))
  data.frame(mfx = me[-1], mfx_se = se[-1], row.names = names(b)[-1])
}

# Ghi CSV mã hóa UTF-8 (đọc được trên Windows lẫn Linux)
ghi <- function(x, f, ...) write.csv(x, f, fileEncoding = "UTF-8", ...)

# Chênh lệch trung bình chuẩn hóa (%) - mẫu số dùng phương sai hai nhóm trước so khớp
smd <- function(x, d, w = NULL) {
  s <- sqrt((var(x[d == 1]) + var(x[d == 0])) / 2)
  if (is.null(w)) { m1 <- mean(x[d == 1]); m0 <- mean(x[d == 0]) } else {
    m1 <- weighted.mean(x[d == 1], w[d == 1]); m0 <- weighted.mean(x[d == 0], w[d == 0]) }
  c(smd = 100 * (m1 - m0) / s, m1 = m1, m0 = m0)
}
wvar <- function(x, w) { m <- weighted.mean(x, w); weighted.mean((x - m)^2, w) }

# Log-likelihood logit có trọng số tần suất (để tính pseudo R2 sau so khớp)
wlogit_ll <- function(df, treat, covs, w) {
  f <- as.formula(paste(treat, "~", paste(covs, collapse = " + ")))
  m <- suppressWarnings(glm(f, data = df, family = quasibinomial("logit"), weights = w))
  p <- fitted(m); y <- df[[treat]]
  ll <- sum(w * (y * log(p) + (1 - y) * log(1 - p)))
  p0 <- sum(w * y) / sum(w); ll0 <- sum(w * (y * log(p0) + (1 - y) * log(1 - p0)))
  c(pR2 = 1 - ll / ll0, LRp = pchisq(2 * (ll - ll0), length(covs), lower.tail = FALSE))
}

# Cận trên p-value Rosenbaum (một phía) cho kiểm định Wilcoxon signed-rank
rosenbaum_bounds <- function(diff, gammas) {
  dd <- diff[diff != 0]; n <- length(dd); r <- rank(abs(dd)); T <- sum(r[dd > 0])
  sapply(gammas, function(g) { p <- g / (1 + g)
    E <- p * n * (n + 1) / 2; V <- p * (1 - p) * n * (n + 1) * (2 * n + 1) / 6
    1 - pnorm((T - E) / sqrt(V)) })
}

p_norm <- function(b, se) 2 * (1 - pnorm(abs(b / se)))   # p-value hai phía theo phân phối chuẩn
sao <- function(p) ifelse(p < 0.01, "***", ifelse(p < 0.05, "**", ifelse(p < 0.1, "*", "")))

# Thư mục gốc dự án: chạy từ thư mục gốc, từ 02_Cau_lenh/R, hoặc qua Rscript
tim_goc <- function() {
  args <- commandArgs(trailingOnly = FALSE); f <- sub("^--file=", "", args[grep("^--file=", args)])
  ung_vien <- c(if (length(f)) dirname(dirname(dirname(normalizePath(f)))), getwd(), dirname(getwd()), dirname(dirname(getwd())))
  for (g in ung_vien) if (dir.exists(file.path(g, "01_So_lieu"))) return(normalizePath(g))
  stop("Không tìm thấy thư mục 01_So_lieu. Hãy mở thư mục gốc dự án trong VS Code rồi chạy lại.")
}
