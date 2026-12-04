# =====================================================================================
# CÂU 4 - ĐÁNH GIÁ TÁC ĐỘNG CHƯƠNG TRÌNH ĐÀO TẠO ESG MIỄN PHÍ (TRIỂN KHAI 2011, ĐÁNH GIÁ 2015)
# Phương pháp chính: khác biệt kép (DID) trên dữ liệu bảng 2011-2015; PSM-DID; kiểm tra độ vững.
# Dữ liệu: 01_So_lieu/Cau_4/data_4_11.xls (sheet Q4), 1.952 quan sát, 1.172 doanh nghiệp.
# Chạy từ thư mục gốc dự án:  Rscript 02_Cau_lenh/R/cau4.R
# Kết quả ghi vào: 03_Ket_qua/Cau_4/R/
# Bản R lặp lại 02_Cau_lenh/Python/cau4.py. Về sai số chuẩn mô hình hiệu ứng cố định (FE):
#  - Python (linearmodels PanelOLS, debiased = True) nhân ma trận cụm thô với N/(N - K),
#    K đếm cả 780 hiệu ứng doanh nghiệp + hiệu ứng năm + biến DID, KHÔNG nhân G/(G - 1).
#  - R lm() với biến giả + vcovCL(type = "HC1") nhân với G/(G - 1) * (N - 1)/(N - K).
#  Tỷ số hai phương sai = G/(G-1) * (N-1)/N = 780/779 * 1559/1560 => SE R lớn hơn 0,032%
#  (0,176022 so với 0,175966). Script in cả hai: "se_HC1" (cách mặc định của R) và "se" (đúng công thức linearmodels).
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
OUT <- file.path(GOC, "03_Ket_qua", "Cau_4", "R"); dir.create(OUT, recursive = TRUE, showWarnings = FALSE)
t0 <- Sys.time()

d <- as.data.frame(read_excel(file.path(GOC, "01_So_lieu", "Cau_4", "data_4_11.xls"), sheet = "Q4"))
stopifnot(nrow(d) == 1952, !anyNA(d))
stopifnot(all(tapply(d$training, d$firm_id, function(x) length(unique(x))) == 1))  # training không đổi trong từng DN

# ---------- (4b-1) Tạo biến ----------
d$post <- as.integer(d$year == 2015); d$did <- d$training * d$post
d$ln_profit <- log1p(d$profit); d$ln_revenue <- log1p(d$revenue)
d$ihs_profit <- asinh(d$profit); d$ihs_revenue <- asinh(d$revenue)
d$ln_size <- log(d$firm_size); d$ln_dsup <- log(d$distance_sup)
nyear <- ave(d$year, d$firm_id, FUN = function(x) length(unique(x))); d$balanced <- as.integer(nyear == 2)
COV_ALL <- c("internet", "gender", "location", "age", "age_firm", "hh_firm", "main_road", "port_rail", "ln_size",
             "diverse", "advertise", "edu", "new_equip", "export", "network", "ln_dsup")
COV_PRE <- c("gender", "age", "edu", "location", "age_firm", "hh_firm", "main_road", "port_rail")  # ít bị chương trình tác động
KQ <- list(N = nrow(d), firms = length(unique(d$firm_id)), bal_firms = length(unique(d$firm_id[d$balanced == 1])))

# ---------- (4b-2) Đặc điểm năm 2011 của hai nhóm ----------
b <- d[d$year == 2011, ]
base <- do.call(rbind, lapply(c("ln_profit", "ln_revenue", COV_ALL), function(v) {
  a1 <- b[b$training == 1, v]; a0 <- b[b$training == 0, v]
  data.frame(var = v, T = mean(a1), C = mean(a0), diff = mean(a1) - mean(a0), p = t.test(a1, a0)$p.value,
             smd = smd(b[[v]], b$training)[["smd"]])
}))
ghi(base, file.path(OUT, "c4_base2011.csv"), row.names = FALSE)

# ---------- (4b-3) Mất mẫu ----------
b$stay <- b$balanced
hc1 <- function(m, v) { ct <- coeftest(m, vcov = vcovHC(m, type = "HC1"), df = Inf); ct[v, ] }
a1 <- hc1(lm(stay ~ training, b), "training")
a2 <- hc1(lm(as.formula(paste("stay ~ training + ln_profit + ln_revenue +", paste(COV_ALL, collapse = " + "))), b), "training")
a3 <- hc1(lm(stay ~ training * ln_profit, b), "training:ln_profit")
KQ$stay_T <- mean(b$stay[b$training == 1]); KQ$stay_C <- mean(b$stay[b$training == 0])
KQ$attr_coef <- a1[1]; KQ$attr_p <- a1[4]; KQ$attr_p2 <- a2[4]; KQ$attr_int_p <- a3[4]

# ---------- (4b-4) Ước lượng DID ----------
cl <- function(m, data) vcovCL(m, cluster = data$firm_id, type = "HC1")   # = statsmodels cluster (G/(G-1)*(N-1)/(N-K))
fe_se <- function(m, data, v = "did") {
  # SE theo công thức linearmodels: ma trận cụm thô (HC0, không hiệu chỉnh cụm) nhân N/(N - K), K = hạng ma trận X
  V0 <- vcovCL(m, cluster = data$firm_id, type = "HC0", cadjust = FALSE)
  N <- nobs(m); K <- m$rank
  c(se = sqrt(V0[v, v] * N / (N - K)), se_HC1 = sqrt(cl(m, data)[v, v]), df = N - K)
}
did_table <- function(yv) {
  out <- list()
  fs <- list(paste(yv, "~ training + post + did"),
             paste(yv, "~ training + post + did +", paste(COV_PRE, collapse = " + ")),
             paste(yv, "~ training + post + did +", paste(COV_ALL, collapse = " + ")))
  for (k in 1:3) {
    m <- lm(as.formula(fs[[k]]), d); ct <- coeftest(m, vcov = cl(m, d), df = Inf)   # p-value phân phối chuẩn như statsmodels
    out[[k]] <- data.frame(model = k, coef = ct["did", 1], se = ct["did", 2], se_HC1 = ct["did", 2], p = ct["did", 4],
                           N = nobs(m), firms = KQ$firms, r2 = summary(m)$r.squared,
                           b_train = ct["training", 1], se_train = ct["training", 2], p_train = ct["training", 4])
    if (k == 3) full3 <- data.frame(coef = ct[, 1], se = ct[, 2], p = ct[, 4])
  }
  p <- d[d$balanced == 1, ]
  # (4) FE doanh nghiệp và năm, mẫu cân bằng: hồi quy với biến giả doanh nghiệp
  m4 <- lm(as.formula(paste(yv, "~ did + factor(firm_id) + factor(year)")), p)
  # (5) FE + đặc điểm năm 2011 (trừ trung bình) nhân với post
  b11 <- p[p$year == 2011, c("firm_id", COV_ALL)]; X <- b11[match(p$firm_id, b11$firm_id), COV_ALL]
  X <- sweep(X, 2, colMeans(X)); for (c in COV_ALL) p[[paste0(c, "_xpost")]] <- X[[c]] * p$post
  m5 <- lm(as.formula(paste(yv, "~ did +", paste(paste0(COV_ALL, "_xpost"), collapse = " + "), "+ factor(firm_id) + factor(year)")), p)
  for (k in 4:5) {
    m <- if (k == 4) m4 else m5; s <- fe_se(m, p)
    out[[k]] <- data.frame(model = k, coef = coef(m)[["did"]], se = s[["se"]], se_HC1 = s[["se_HC1"]],
                           p = 2 * pt(abs(coef(m)[["did"]] / s[["se"]]), df = s[["df"]], lower.tail = FALSE),
                           N = nobs(m), firms = KQ$bal_firms, r2 = NA, b_train = NA, se_train = NA, p_train = NA)
  }
  list(tab = do.call(rbind, out), full3 = full3)
}
did_all <- list()
for (yv in c("ln_profit", "ln_revenue", "ihs_profit", "ihs_revenue")) {
  r <- did_table(yv); did_all[[yv]] <- cbind(outcome = yv, r$tab)
  if (yv == "ln_profit") ghi(r$full3, file.path(OUT, "c4_did_full_profit.csv"))
}
did_all <- do.call(rbind, did_all); rownames(did_all) <- NULL
ghi(did_all, file.path(OUT, "c4_did.csv"), row.names = FALSE)
p <- d[d$balanced == 1, ]
tab <- aggregate(cbind(ln_profit, ln_revenue) ~ training + year, p, mean)
ghi(tab, file.path(OUT, "c4_2x2.csv"), row.names = FALSE)

# ---------- (4b-5) PSM-DID trên mẫu cân bằng ----------
w11 <- d[d$balanced == 1 & d$year == 2011, ]; w11 <- w11[order(w11$firm_id), ]
w15 <- d[d$balanced == 1 & d$year == 2015, ]; w15 <- w15[match(w11$firm_id, w15$firm_id), ]
pdid <- w11[, c("firm_id", COV_ALL, "training")]
for (yv in c("ln_profit", "ln_revenue")) {
  pdid[[paste0("d_", yv)]] <- w15[[yv]] - w11[[yv]]; pdid[[paste0("y15_", yv)]] <- w15[[yv]]; pdid[[paste0("y11_", yv)]] <- w11[[yv]]
}
lg <- logit_ps(pdid, "training", COV_ALL); ps <- lg$ps; dd <- pdid$training
ghi(data.frame(coef = coef(lg$model), se = sqrt(diag(vcov(lg$model))), p = summary(lg$model)$coefficients[, 4]),
    file.path(OUT, "c4_logit.csv"))
cs <- common_support(ps, dd); KQ$pseudoR2 <- lg$pR2; KQ$cs_lo <- cs$lo; KQ$cs_hi <- cs$hi; KQ$off_T <- sum(!cs$keep & dd == 1)
sub <- pdid[cs$keep, ]; p_ <- ps[cs$keep]; l_ <- log(p_ / (1 - p_)); ds <- sub$training; cal <- 0.2 * sd(l_)
YV <- c("d_ln_profit", "d_ln_revenue", "y15_ln_profit", "y15_ln_revenue", "y11_ln_profit", "y11_ln_revenue")
Ym <- as.matrix(sub[, YV]); B <- 500
cat("Bootstrap PSM-DID (hạt nhân B = 500, IPW B = 300)...\n")
se_k <- bootstrap_se_nhieu(function(i) {
  k <- kernel_weights(ds[i], p_[i], 0.06); Y <- Ym[i, , drop = FALSE]
  colMeans(Y[k$it, , drop = FALSE]) - colSums(k$W * Y[k$ic, , drop = FALSE]) / length(k$it) }, nrow(sub), B)
se_i <- bootstrap_se_nhieu(function(i) {
  s <- sub[i, ]; pp <- logit_ps(s, "training", COV_ALL)$ps; sapply(YV, function(v) ipw_att(s[[v]], s$training, pp)) }, nrow(sub), 300)
pdd <- do.call(rbind, lapply(seq_along(YV), function(j) {
  y <- Ym[, j]; raw <- mean(y[ds == 1]) - mean(y[ds == 0]); tt <- t.test(y[ds == 1], y[ds == 0])
  r1 <- nn_match(y, ds, l_, 1, cal); r5 <- nn_match(y, ds, l_, 5, cal); rk <- kernel_att(y, ds, p_, 0.06)
  data.frame(outcome = YV[j], raw = raw, raw_se = raw / tt$statistic, nn1 = r1$att, nn1_se = r1$se, nn5 = r5$att, nn5_se = r5$se,
             ker = rk$att, ker_se = se_k[j], ipw = ipw_att(y, ds, p_), ipw_se = se_i[j], n1 = sum(ds), n0 = sum(1 - ds))
}))
for (c in c("raw", "nn1", "nn5", "ker", "ipw")) pdd[[paste0(c, "_p")]] <- p_norm(pdd[[c]], pdd[[paste0(c, "_se")]])
rownames(pdd) <- NULL
ghi(pdd, file.path(OUT, "c4_psmdid.csv"), row.names = FALSE)
r1 <- nn_match(sub$d_ln_profit, ds, l_, 1, cal)
w <- numeric(nrow(sub)); w[r1$idx_t] <- 1; w[which(ds == 0)] <- r1$weights_c
bal <- do.call(rbind, lapply(c(COV_ALL, "y11_ln_profit", "y11_ln_revenue"), function(v) {
  x <- sub[[v]]; s0 <- smd(x, ds); s1 <- smd(x[w > 0], ds[w > 0], w[w > 0])
  sd0 <- sqrt((var(x[ds == 1]) + var(x[ds == 0])) / 2)
  data.frame(var = v, smd_before = s0[["smd"]], smd_after = 100 * (s1[["m1"]] - s1[["m0"]]) / sd0)
}))
ghi(bal, file.path(OUT, "c4_balance.csv"), row.names = FALSE)

# ---------- (4b-6) Độ vững: PSM cắt ngang năm 2015 ----------
c15 <- d[d$year == 2015, ]; rob <- list()
for (nm in c("2015_pre", "2015_all")) {
  cv <- if (nm == "2015_pre") COV_PRE else COV_ALL
  g <- logit_ps(c15, "training", cv); c_ <- common_support(g$ps, c15$training)
  s <- c15[c_$keep, ]; pp <- g$ps[c_$keep]; ll <- log(pp / (1 - pp)); dt <- s$training
  Ys <- as.matrix(s[, c("ln_profit", "ln_revenue")])
  sek <- bootstrap_se_nhieu(function(i) {
    k <- kernel_weights(dt[i], pp[i], 0.06); Y <- Ys[i, , drop = FALSE]
    colMeans(Y[k$it, , drop = FALSE]) - colSums(k$W * Y[k$ic, , drop = FALSE]) / length(k$it) }, nrow(s), B)
  for (j in 1:2) {
    r <- nn_match(Ys[, j], dt, ll, 1, 0.2 * sd(ll)); rk <- kernel_att(Ys[, j], dt, pp, 0.06)
    rob[[length(rob) + 1]] <- data.frame(spec = nm, outcome = colnames(Ys)[j], nn1 = r$att, nn1_se = r$se, ker = rk$att, ker_se = sek[j])
  }
}
rob <- do.call(rbind, rob); rob$nn1_p <- p_norm(rob$nn1, rob$nn1_se); rob$ker_p <- p_norm(rob$ker, rob$ker_se)
ghi(rob, file.path(OUT, "c4_robust_2015.csv"), row.names = FALSE)

# ---------- (4b-7) Không đồng nhất theo quy mô năm 2011 (FE) ----------
med <- median(w11$firm_size); big <- as.integer(w11$firm_size > med)
p$big <- big[match(p$firm_id, w11$firm_id)]; p$did_big <- p$did * p$big; p$post_big <- p$post * p$big
het <- do.call(rbind, lapply(c("ln_profit", "ln_revenue"), function(yv) {
  m <- lm(as.formula(paste(yv, "~ did + did_big + post_big + factor(firm_id) + factor(year)")), p)
  V0 <- vcovCL(m, cluster = p$firm_id, type = "HC0", cadjust = FALSE) * nobs(m) / (nobs(m) - m$rank)
  sb <- sqrt(V0["did", "did"] + V0["did_big", "did_big"] + 2 * V0["did", "did_big"])
  data.frame(outcome = yv, did = coef(m)[["did"]], did_se = sqrt(V0["did", "did"]), did_big = coef(m)[["did_big"]],
             did_big_se = sqrt(V0["did_big", "did_big"]), sum_big = coef(m)[["did"]] + coef(m)[["did_big"]], sum_big_se = sb)
}))
ghi(het, file.path(OUT, "c4_het.csv"), row.names = FALSE)
ghi(data.frame(chi_tieu = names(KQ), gia_tri = unlist(KQ)), file.path(OUT, "c4_meta.csv"), row.names = FALSE)

# ---------- In kết quả chính ----------
cat("\n===== CÂU 4: HỆ SỐ DID (training x post) =====\n")
print(format(did_all[did_all$outcome %in% c("ln_profit", "ln_revenue"), c("outcome", "model", "coef", "se", "se_HC1", "p", "N")], digits = 5), row.names = FALSE)
f4 <- did_all[did_all$outcome == "ln_profit" & did_all$model == 4, ]
cat(sprintf("\nFE DID ln(1 + lợi nhuận): %.4f; SE theo linearmodels = %.6f; SE HC1 mặc định của R = %.6f; p = %.3f\n",
            f4$coef, f4$se, f4$se_HC1, f4$p))
cat("\n===== PSM-DID (mẫu cân bằng) =====\n")
print(format(pdd[1:2, c("outcome", "raw", "nn1", "nn5", "ker", "ipw")], digits = 4), row.names = FALSE)
cat(sprintf("Thời gian chạy: %.1f giây. Kết quả ở %s\n", as.numeric(difftime(Sys.time(), t0, units = "secs")), OUT))
