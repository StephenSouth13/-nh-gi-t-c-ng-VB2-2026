# =====================================================================================
# CÂU 3 - ĐÁNH GIÁ TÁC ĐỘNG DỰ ÁN BẢO HIỂM Y TẾ (BHYT) BẰNG SO KHỚP ĐIỂM XU HƯỚNG (PSM)
# Dữ liệu: 01_So_lieu/Cau_3/data_3_11.xls (sheet Q3), 6.390 hộ, khảo sát quý 4/2019.
# Chạy từ thư mục gốc dự án:  Rscript 02_Cau_lenh/R/cau3.R
# Kết quả ghi vào: 03_Ket_qua/Cau_3/R/
# Bản R này lặp lại đúng các bước của 02_Cau_lenh/Python/cau3.py (bản tạo số liệu trong bài).
# Ước lượng điểm trùng khớp với Python; sai số chuẩn bootstrap chênh nhẹ vì bộ sinh số ngẫu nhiên khác.
# =====================================================================================
# Thêm thư viện riêng của dự án (nếu gói được cài vào 02_Cau_lenh/R/thu_vien)
local({ a <- commandArgs(trailingOnly = FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)])
  tv <- file.path(if (length(f)) dirname(normalizePath(f)) else file.path(getwd(), "02_Cau_lenh", "R"), "thu_vien")
  if (dir.exists(tv)) .libPaths(c(tv, .libPaths())) })
suppressMessages({library(readxl); library(sandwich); library(lmtest)})
tim_file_ham <- function() {
  a <- commandArgs(trailingOnly = FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)])
  if (length(f)) file.path(dirname(normalizePath(f)), "ham_psm.R") else "02_Cau_lenh/R/ham_psm.R"
}
source(tim_file_ham(), encoding = "UTF-8")
GOC <- tim_goc()
OUT <- file.path(GOC, "03_Ket_qua", "Cau_3", "R"); dir.create(OUT, recursive = TRUE, showWarnings = FALSE)
t0 <- Sys.time()

d <- as.data.frame(read_excel(file.path(GOC, "01_So_lieu", "Cau_3", "data_3_11.xls"), sheet = "Q3"))
stopifnot(nrow(d) == 6390, ncol(d) == 19, !anyNA(d))

# ---------- (3b-1) Tạo biến ----------
d$ln_exp   <- log1p(d$exptot_health)              # ln(1 + chi tiêu y tế)
d$ihs_exp  <- asinh(d$exptot_health)              # biến đổi sin hyperbolic ngược
p99 <- quantile(d$exptot_health, 0.99, type = 7)  # phân vị 99 (cùng cách nội suy với pandas)
d$exp_w99  <- pmin(d$exptot_health, p99)          # winsorize tại phân vị 99
d$agehead2 <- d$agehead^2 / 100
d$single <- as.integer(d$married == 2); d$mar_other <- as.integer(d$married == 3)
for (k in 1:4) d[[paste0("edu", k)]] <- as.integer(d$educhead == k)
d$job1 <- as.integer(d$job == 1); d$job2p <- as.integer(d$job >= 2)
d$ln_income <- log1p(d$income); d$inc0 <- as.integer(d$income == 0)
d$ln_house <- log(d$house_size)

COV_MAIN <- c("agehead", "agehead2", "genderhead", "single", "mar_other", "edu1", "edu2", "edu3", "edu4",
              "famsize", "urban", "job1", "job2p", "ln_income", "inc0", "ln_house", "water", "saving",
              "internet", "network", "distance", "free_day")
COV_NOINC <- setdiff(COV_MAIN, c("ln_income", "inc0", "saving"))
COV_SICK  <- c(COV_MAIN, "sickness")
KQ <- list()

# ---------- (3b-2) Thống kê mô tả theo nhóm, kiểm định t Welch ----------
desc_vars <- c("exptot_health", "ln_exp", "sickness", "income", "famsize", "genderhead", "agehead", "educhead",
               "urban", "job", "house_size", "water", "saving", "internet", "network", "distance", "free_day")
desc <- do.call(rbind, lapply(desc_vars, function(v) {
  a <- d[d$insurance == 1, v]; b <- d[d$insurance == 0, v]
  data.frame(var = v, mean_all = mean(d[[v]]), sd_all = sd(d[[v]]), mean_T = mean(a), mean_C = mean(b),
             diff = mean(a) - mean(b), p = t.test(a, b, var.equal = FALSE)$p.value)
}))
ghi(desc, file.path(OUT, "c3_desc.csv"), row.names = FALSE)
KQ$N <- nrow(d); KQ$N1 <- sum(d$insurance); KQ$N0 <- sum(1 - d$insurance)

# ---------- (3b-3) Mô hình logit điểm xu hướng ----------
mods <- list(main = logit_ps(d, "insurance", COV_MAIN), noinc = logit_ps(d, "insurance", COV_NOINC),
             sick = logit_ps(d, "insurance", COV_SICK))
lg <- mods$main; m <- lg$model
lt <- data.frame(coef = coef(m), se = sqrt(diag(vcov(m))), p = summary(m)$coefficients[, 4])
mf <- mfx_logit(m); lt$mfx <- mf[rownames(lt), "mfx"]; lt$mfx_se <- mf[rownames(lt), "mfx_se"]
ghi(lt, file.path(OUT, "c3_logit.csv"))
KQ$pseudoR2 <- lg$pR2; KQ$LR <- lg$LR

# ---------- (3b-4) Vùng hỗ trợ chung (min-max) ----------
ps <- lg$ps; dd <- d$insurance
cs <- common_support(ps, dd)
KQ$cs_lo <- cs$lo; KQ$cs_hi <- cs$hi; KQ$off_T <- sum(!cs$keep & dd == 1); KQ$off_C <- sum(!cs$keep & dd == 0)

# ---------- (3b-5) Ước lượng ATT: NN1, NN5 (caliper 0,2 SD logit), bán kính 0,01, hạt nhân 0,06, IPW ----------
dcs <- d[cs$keep, ]; pcs <- ps[cs$keep]; D <- dcs$insurance
lps <- log(pcs / (1 - pcs)); cal <- 0.2 * sd(lps); KQ$caliper_logit <- cal
YV <- c("ln_exp", "ihs_exp", "exptot_health", "exp_w99", "sickness")
Ymat <- as.matrix(dcs[, YV]); n <- nrow(dcs); B <- 300
cat("Bootstrap hạt nhân và bán kính (B = 300)...\n")
att_ker_vec <- function(idx, radius = NULL) {
  k <- kernel_weights(D[idx], pcs[idx], 0.06, radius); Y <- Ymat[idx, , drop = FALSE]
  colMeans(Y[k$it, , drop = FALSE]) - colSums(k$W * Y[k$ic, , drop = FALSE]) / length(k$it)
}
se_ker <- bootstrap_se_nhieu(function(i) att_ker_vec(i), n, B)
se_rad <- bootstrap_se_nhieu(function(i) att_ker_vec(i, 0.01), n, B)
cat("Bootstrap IPW có ước lượng lại điểm xu hướng (B = 150)...\n")
se_ipw <- bootstrap_se_nhieu(function(i) {
  s <- dcs[i, ]; p_ <- logit_ps(s, "insurance", COV_MAIN)$ps
  sapply(YV, function(v) ipw_att(s[[v]], s$insurance, p_))
}, n, 150)
att <- do.call(rbind, lapply(seq_along(YV), function(j) {
  y <- Ymat[, j]; raw <- mean(y[D == 1]) - mean(y[D == 0]); tt <- t.test(y[D == 1], y[D == 0])
  r1 <- nn_match(y, D, lps, 1, cal); r5 <- nn_match(y, D, lps, 5, cal)
  rk <- kernel_att(y, D, pcs, 0.06); rr <- kernel_att(y, D, pcs, radius = 0.01)
  data.frame(outcome = YV[j], raw = raw, raw_se = raw / tt$statistic,
             nn1 = r1$att, nn1_se = r1$se, nn1_n1 = r1$n_treated, nn1_off = r1$n_treated_off, nn1_nc = r1$n_controls_used,
             nn5 = r5$att, nn5_se = r5$se, nn5_n1 = r5$n_treated, nn5_nc = r5$n_controls_used,
             rad = rr$att, rad_se = se_rad[j], rad_n1 = rr$n_treated, rad_nc = rr$n_controls_used,
             ker = rk$att, ker_se = se_ker[j], ker_n1 = rk$n_treated, ker_nc = rk$n_controls_used,
             ipw = ipw_att(y, D, pcs), ipw_se = se_ipw[j], n1 = sum(D), n0 = sum(1 - D))
}))
for (c in c("raw", "nn1", "nn5", "rad", "ker", "ipw")) att[[paste0(c, "_p")]] <- p_norm(att[[c]], att[[paste0(c, "_se")]])
rownames(att) <- NULL
ghi(att, file.path(OUT, "c3_att.csv"), row.names = FALSE)

# ---------- (3b-6) Kiểm định cân bằng sau so khớp (NN1, NN5, hạt nhân) ----------
trong_so <- function(it, wc) { w <- numeric(n); w[it] <- 1; w[which(D == 0)] <- wc; w }
r1 <- nn_match(dcs$ln_exp, D, lps, 1, cal); r5 <- nn_match(dcs$ln_exp, D, lps, 5, cal)
kw <- kernel_weights(D, pcs, 0.06)
WTS <- list(nn1 = trong_so(r1$idx_t, r1$weights_c), nn5 = trong_so(r5$idx_t, r5$weights_c), ker = trong_so(kw$it, kw$W))
bal <- do.call(rbind, lapply(COV_MAIN, function(v) {
  x <- dcs[[v]]; s0 <- smd(x, D); sd0 <- sqrt((var(x[D == 1]) + var(x[D == 0])) / 2)
  row <- data.frame(var = v, T_before = s0[["m1"]], C_before = s0[["m0"]], smd_before = s0[["smd"]],
                    vr_before = var(x[D == 1]) / var(x[D == 0]))
  for (k in names(WTS)) {
    w <- WTS[[k]]; mt <- w > 0
    m1w <- weighted.mean(x[D == 1 & mt], w[D == 1 & mt]); m0w <- weighted.mean(x[D == 0 & mt], w[D == 0 & mt])
    row[[paste0("C_", k)]] <- m0w; row[[paste0("smd_", k)]] <- 100 * (m1w - m0w) / sd0
    row[[paste0("vr_", k)]] <- wvar(x[D == 1 & mt], w[D == 1 & mt]) / wvar(x[D == 0 & mt], w[D == 0 & mt])
  }
  row
}))
ghi(bal, file.path(OUT, "c3_balance.csv"), row.names = FALSE)
bal_sum <- do.call(rbind, lapply(names(WTS), function(k) {
  w <- WTS[[k]]; s <- dcs[w > 0, ]; r <- wlogit_ll(s, "insurance", COV_MAIN, w[w > 0])
  data.frame(method = k, pR2_after = r[["pR2"]], LRp_after = r[["LRp"]],
             mean_abs_smd_after = mean(abs(bal[[paste0("smd_", k)]])), max_abs_smd_after = max(abs(bal[[paste0("smd_", k)]])),
             n_over10 = sum(abs(bal[[paste0("smd_", k)]]) > 10))
}))
ghi(bal_sum, file.path(OUT, "c3_balance_tomtat.csv"), row.names = FALSE)

# ---------- (3b-7) Độ vững: đặc tả điểm xu hướng khác, OLS và WLS trên mẫu đã so khớp ----------
cat("Kiểm tra độ vững...\n")
rob <- list()
for (nm in names(mods)) {
  pm <- mods[[nm]]$ps; c_ <- common_support(pm, dd); s <- d[c_$keep, ]; p_ <- pm[c_$keep]
  l_ <- log(p_ / (1 - p_)); ds <- s$insurance; Ys <- as.matrix(s[, c("ln_exp", "exptot_health")])
  sek <- bootstrap_se_nhieu(function(i) {
    k <- kernel_weights(ds[i], p_[i], 0.06); Y <- Ys[i, , drop = FALSE]
    colMeans(Y[k$it, , drop = FALSE]) - colSums(k$W * Y[k$ic, , drop = FALSE]) / length(k$it) }, nrow(s), B)
  for (j in 1:2) {
    r <- nn_match(Ys[, j], ds, l_, 1, 0.2 * sd(l_)); rk <- kernel_att(Ys[, j], ds, p_, 0.06)
    rob[[length(rob) + 1]] <- data.frame(spec = nm, outcome = colnames(Ys)[j], nn1 = r$att, nn1_se = r$se, ker = rk$att,
                                         ker_se = sek[j], n1 = r$n_treated, pR2 = mods[[nm]]$pR2, off = sum(!c_$keep))
  }
}
for (yv in c("ln_exp", "exptot_health")) {
  f <- as.formula(paste(yv, "~ insurance +", paste(COV_MAIN, collapse = " + ")))
  o <- lm(f, d); ct <- coeftest(o, vcov = vcovHC(o, type = "HC1"), df = Inf)
  rob[[length(rob) + 1]] <- data.frame(spec = "ols", outcome = yv, nn1 = ct["insurance", 1], nn1_se = ct["insurance", 2],
                                       ker = NA, ker_se = NA, n1 = nobs(o), pR2 = summary(o)$r.squared, off = 0)
  if (yv == "ln_exp") ghi(data.frame(coef = ct[, 1], se = ct[, 2], p = ct[, 4]), file.path(OUT, "c3_ols_full.csv"))
  for (k in c("nn1", "ker")) {
    w <- WTS[[k]]; s <- dcs[w > 0, ]; s$w <- w[w > 0]
    ow <- lm(f, s, weights = w); cw <- coeftest(ow, vcov = vcovHC(ow, type = "HC1"), df = Inf)
    rob[[length(rob) + 1]] <- data.frame(spec = paste0("matched_wls_", k), outcome = yv, nn1 = cw["insurance", 1],
                                         nn1_se = cw["insurance", 2], ker = NA, ker_se = NA, n1 = nobs(ow),
                                         pR2 = summary(ow)$r.squared, off = 0)
  }
}
rob <- do.call(rbind, rob); rob$nn1_p <- p_norm(rob$nn1, rob$nn1_se); rob$ker_p <- p_norm(rob$ker, rob$ker_se)
ghi(rob, file.path(OUT, "c3_robust.csv"), row.names = FALSE)

# ---------- (3b-8) Độ nhạy Rosenbaum (cặp NN1 không caliper) ----------
it <- which(D == 1); ic <- which(D == 0)
nn <- nn_idx(lps[it], lps[ic], 1)
dif <- dcs$ln_exp[it] - dcs$ln_exp[ic[nn$idx[, 1]]]
gam <- c(1, 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 2.0)
ghi(data.frame(gamma = gam, p_upper = rosenbaum_bounds(dif, gam)), file.path(OUT, "c3_rosenbaum.csv"), row.names = FALSE)

# ---------- (3b-9) Tác động không đồng nhất: nông thôn / thành thị ----------
het <- do.call(rbind, lapply(0:1, function(u) {
  sel <- dcs$urban == u; y <- dcs$ln_exp[sel]; ds <- D[sel]; l_ <- lps[sel]; p_ <- pcs[sel]
  r <- nn_match(y, ds, l_, 1, cal); rk <- kernel_att(y, ds, p_, 0.06)
  sek <- bootstrap_se(function(i) kernel_att(y[i], ds[i], p_[i], 0.06)$att, length(y), B)
  data.frame(group = ifelse(u == 1, "urban", "rural"), nn1 = r$att, nn1_se = r$se, ker = rk$att, ker_se = sek,
             n1 = sum(ds), n0 = sum(1 - ds))
}))
het$nn1_p <- p_norm(het$nn1, het$nn1_se); het$ker_p <- p_norm(het$ker, het$ker_se)
ghi(het, file.path(OUT, "c3_het.csv"), row.names = FALSE)
ghi(data.frame(chi_tieu = names(KQ), gia_tri = unlist(KQ)), file.path(OUT, "c3_meta.csv"), row.names = FALSE)

# ---------- In kết quả chính ----------
cat("\n===== CÂU 3: TÁC ĐỘNG TRUNG BÌNH TRÊN NHÓM THAM GIA (ATT) =====\n")
print(format(att[, c("outcome", "raw", "nn1", "nn1_se", "nn5", "rad", "ker", "ker_se", "ipw")], digits = 4), row.names = FALSE)
cat(sprintf("\nHạt nhân, ln(1 + chi tiêu y tế): ATT = %.4f (SE bootstrap = %.4f)\n", att$ker[1], att$ker_se[1]))
cat(sprintf("Pseudo R2 logit = %.4f; vùng hỗ trợ chung [%.4f; %.4f]; loại %d hộ tham gia, %d hộ đối chứng\n",
            KQ$pseudoR2, KQ$cs_lo, KQ$cs_hi, KQ$off_T, KQ$off_C))
cat(sprintf("Thời gian chạy: %.1f giây. Kết quả ở %s\n", as.numeric(difftime(Sys.time(), t0, units = "secs")), OUT))
