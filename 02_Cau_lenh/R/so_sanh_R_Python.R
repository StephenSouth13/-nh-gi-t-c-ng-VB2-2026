# =====================================================================================
# SO SÁNH KẾT QUẢ R - PYTHON - SỐ TRONG BÀI THI
# Chạy sau khi đã chạy cau3.py, cau4.py, cau3.R, cau4.R:  Rscript 02_Cau_lenh/R/so_sanh_R_Python.R
# Đọc: 03_Ket_qua/Cau_X/Python/*.csv, 03_Ket_qua/Cau_X/R/*.csv, 03_Ket_qua/so_lieu_trong_bai.csv
# Ghi: 03_Ket_qua/so_sanh_R_Python_bai.csv
# Ghi chú: sai số chuẩn bootstrap (hạt nhân, bán kính, IPW) khác nhẹ giữa R và Python vì bộ sinh số ngẫu nhiên khác nhau;
# ước lượng điểm và sai số chuẩn Abadie-Imbens, sai số chuẩn cụm phải trùng nhau.
# =====================================================================================
a <- commandArgs(trailingOnly = FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)])
GOC <- if (length(f)) dirname(dirname(dirname(normalizePath(f)))) else getwd()
KQ <- file.path(GOC, "03_Ket_qua")
doc <- function(q, may, tep) read.csv(file.path(KQ, q, may, tep), fileEncoding = "UTF-8", check.names = FALSE)
lay <- function(may) {
  a3 <- doc("Cau_3", may, "c3_att.csv"); d4 <- doc("Cau_4", may, "c4_did.csv"); p4 <- doc("Cau_4", may, "c4_psmdid.csv")
  r <- list()
  for (m in c("raw", "nn1", "nn5", "rad", "ker", "ipw")) {
    r[[paste0("C3 ATT ln(1+chi tiêu y tế) - ", m)]] <- a3[a3$outcome == "ln_exp", m]
    r[[paste0("C3 ATT ln(1+chi tiêu y tế) - ", m, " SE")]] <- a3[a3$outcome == "ln_exp", paste0(m, "_se")]
  }
  r[["C3 ATT chi tiêu y tế (ngàn ĐVT) - ker"]] <- a3[a3$outcome == "exptot_health", "ker"]
  r[["C3 ATT có người đi khám - ker"]] <- a3[a3$outcome == "sickness", "ker"]
  for (y in c("ln_profit", "ln_revenue")) for (k in 1:5) {
    r[[sprintf("C4 DID %s - cột %d", y, k)]] <- d4[d4$outcome == y & d4$model == k, "coef"]
    r[[sprintf("C4 DID %s - cột %d SE", y, k)]] <- d4[d4$outcome == y & d4$model == k, "se"]
  }
  for (m in c("nn1", "nn5", "ker", "ipw")) {
    r[[paste0("C4 PSM-DID Δln lợi nhuận - ", m)]] <- p4[p4$outcome == "d_ln_profit", m]
    r[[paste0("C4 PSM-DID Δln doanh thu - ", m)]] <- p4[p4$outcome == "d_ln_revenue", m]
  }
  r[["C4 PSM-DID Δln lợi nhuận - ker SE"]] <- p4[p4$outcome == "d_ln_profit", "ker_se"]
  unlist(r)
}
py <- lay("Python"); rr <- lay("R")
bai <- read.csv(file.path(KQ, "so_lieu_trong_bai.csv"), fileEncoding = "UTF-8")
bai <- setNames(bai$gia_tri, bai$chi_tieu)[names(py)]
bang <- data.frame(chi_tieu = names(py), bai_thi = round(bai, 4), python = round(py, 4), r = round(rr, 4),
                   chenh_R_Python = signif(rr - py, 3), row.names = NULL)
bang$khop <- ifelse(abs(bang$chenh_R_Python) < 5e-4 & abs(round(py, 4) - bang$bai_thi) < 5e-4, "khớp",
                    ifelse(grepl("(rad|ker|ipw) SE", bang$chi_tieu), "bootstrap: lệch nhẹ do số ngẫu nhiên", "KIỂM TRA LẠI"))
write.csv(bang, file.path(KQ, "so_sanh_R_Python_bai.csv"), row.names = FALSE, fileEncoding = "UTF-8")
options(width = 200); print(bang, row.names = FALSE)
cat("\nSố chỉ tiêu khớp:", sum(bang$khop == "khớp"), "/", nrow(bang), "\n")
