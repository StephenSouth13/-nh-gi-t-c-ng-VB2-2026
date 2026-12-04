# KIỂM TRA CHÉO BẰNG R (ngôn ngữ dùng trên lớp) cho kết quả chính của Câu 3 và Câu 4, dùng gói MatchIt.
# Chạy từ thư mục gốc dự án: Rscript 02_Cau_lenh/R/kiem_tra_cheo.R
# Kết quả in ra màn hình và ghi vào 03_Ket_qua/kiem_tra_cheo_R.txt
# Thêm thư viện riêng của dự án (nếu gói được cài vào 02_Cau_lenh/R/thu_vien)
local({ a <- commandArgs(trailingOnly = FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)])
  tv <- file.path(if (length(f)) dirname(normalizePath(f)) else file.path(getwd(), "02_Cau_lenh", "R"), "thu_vien")
  if (dir.exists(tv)) .libPaths(c(tv, .libPaths())) })
suppressMessages({library(readxl); library(MatchIt); library(sandwich); library(lmtest)})
a <- commandArgs(trailingOnly = FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)])
GOC <- if (length(f)) dirname(dirname(dirname(normalizePath(f)))) else getwd()
sink(file.path(GOC, "03_Ket_qua", "kiem_tra_cheo_R.txt"), split = TRUE)

## ===== CÂU 3: PSM, so khớp 1 láng giềng gần nhất có hoàn lại, caliper 0,2 độ lệch chuẩn logit điểm xu hướng =====
d3 <- as.data.frame(read_excel(file.path(GOC, "01_So_lieu", "Cau_3", "data_3_11.xls"), sheet = "Q3"))
d3 <- within(d3, {
  ln_exp <- log1p(exptot_health); agehead2 <- agehead^2/100
  single <- as.integer(married == 2); mar_other <- as.integer(married == 3)
  edu1 <- as.integer(educhead == 1); edu2 <- as.integer(educhead == 2)
  edu3 <- as.integer(educhead == 3); edu4 <- as.integer(educhead == 4)
  job1 <- as.integer(job == 1); job2p <- as.integer(job >= 2)
  ln_income <- log1p(income); inc0 <- as.integer(income == 0); ln_house <- log(house_size)
})
f3 <- insurance ~ agehead + agehead2 + genderhead + single + mar_other + edu1 + edu2 + edu3 + edu4 +
  famsize + urban + job1 + job2p + ln_income + inc0 + ln_house + water + saving + internet + network +
  distance + free_day
set.seed(12345)
m3 <- matchit(f3, data = d3, method = "nearest", distance = "glm", link = "linear.logit",
              replace = TRUE, ratio = 1, caliper = 0.2, std.caliper = TRUE, discard = "both", estimand = "ATT")
print(summary(m3, un = FALSE)$nn)
md3 <- match.data(m3, distance = "pscore")
fit3 <- lm(ln_exp ~ insurance, data = md3, weights = weights)
cat("\nCau 3 - ATT tren ln(1+chi tieu y te), sai so chuan vung HC1:\n")
print(coeftest(fit3, vcov. = vcovHC(fit3, type = "HC1"))["insurance", ])
fit3b <- lm(exptot_health ~ insurance, data = md3, weights = weights)
cat("\nCau 3 - ATT tren chi tieu y te (ngan DVT), sai so chuan vung HC1:\n")
print(coeftest(fit3b, vcov. = vcovHC(fit3b, type = "HC1"))["insurance", ])

## ===== CÂU 4: DID gộp (cụm theo doanh nghiệp) và DID hiệu ứng cố định trên mẫu cân bằng =====
d4 <- as.data.frame(read_excel(file.path(GOC, "01_So_lieu", "Cau_4", "data_4_11.xls"), sheet = "Q4"))
d4$post <- as.integer(d4$year == 2015); d4$did <- d4$training * d4$post
d4$ln_profit <- log1p(d4$profit); d4$ln_revenue <- log1p(d4$revenue)
for (y in c("ln_profit", "ln_revenue")) {
  m <- lm(as.formula(paste(y, "~ training + post + did")), data = d4)
  cat("\nCau 4 - DID gop,", y, "(SE cum theo firm_id):\n")
  print(coeftest(m, vcov. = vcovCL(m, cluster = ~firm_id, type = "HC1"))["did", ])
  bal <- d4[ave(d4$year, d4$firm_id, FUN = function(x) length(unique(x))) == 2, ]
  mfe <- lm(as.formula(paste(y, "~ did + factor(year) + factor(firm_id)")), data = bal)
  cat("Cau 4 - DID hieu ung co dinh DN va nam (mau can bang),", y, "(SE cum theo firm_id):\n")
  print(coeftest(mfe, vcov. = vcovCL(mfe, cluster = ~firm_id, type = "HC1"))["did", ])
}
sink()
