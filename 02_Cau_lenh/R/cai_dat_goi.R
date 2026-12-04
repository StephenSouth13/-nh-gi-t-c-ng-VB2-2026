# =====================================================================================
# CÀI ĐẶT GÓI R CẦN THIẾT CHO CÂU 3 VÀ CÂU 4 (chạy một lần)
# Chạy từ thư mục gốc dự án:  Rscript 02_Cau_lenh/R/cai_dat_goi.R
# Gói cần: readxl (đọc .xls), sandwich + lmtest (sai số chuẩn vững, theo cụm), MatchIt (kiểm tra chéo PSM).
# Nếu thư viện chung của R không ghi được, gói được cài vào thư mục riêng của dự án: 02_Cau_lenh/R/thu_vien
# =====================================================================================
a <- commandArgs(trailingOnly = FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)])
THU_MUC_R <- if (length(f)) dirname(normalizePath(f)) else file.path(getwd(), "02_Cau_lenh", "R")
can <- c("readxl", "sandwich", "lmtest", "MatchIt")
lib_chung <- .libPaths()[1]
ghi_duoc <- file.access(lib_chung, 2) == 0
lib <- if (ghi_duoc) lib_chung else file.path(THU_MUC_R, "thu_vien")
dir.create(lib, showWarnings = FALSE, recursive = TRUE)
.libPaths(unique(c(lib, file.path(THU_MUC_R, "thu_vien"), .libPaths())))
thieu <- can[!vapply(can, requireNamespace, logical(1), quietly = TRUE)]
if (length(thieu)) {
  cat("Cài các gói còn thiếu vào", lib, ":", paste(thieu, collapse = ", "), "\n")
  install.packages(thieu, lib = lib, repos = "https://cloud.r-project.org", type = "binary")
} else cat("Đã có đủ gói.\n")
for (p in can) cat(sprintf("%-9s %s\n", p, as.character(packageVersion(p))))
cat("R:", R.version.string, "\n")
