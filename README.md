# Đánh giá tác động VB2-2026 – Bài thi kết thúc học phần

Tác giả: Quách Thành Long. Thư mục này chứa số liệu, câu lệnh R và Python, kết quả và bài nộp cho Câu 3 (Dự án bảo hiểm y tế, so khớp điểm xu hướng) và Câu 4 (Chương trình đào tạo ESG, khác biệt kép và PSM-DID).

## Cấu trúc thư mục

```
01_So_lieu/
  Cau_3/                   data_3_11.xls (sheet Q3, 6.390 hộ) và bản .xlsx
  Cau_4/                   data_4_11.xls (sheet Q4, 1.952 quan sát) và bản .xlsx
02_Cau_lenh/
  Python/                  psmlib.py (hàm PSM dùng chung), cau3.py, cau4.py, requirements.txt, .venv/
  R/                       ham_psm.R, cau3.R, cau4.R, kiem_tra_cheo.R, so_sanh_R_Python.R, cai_dat_goi.R
03_Ket_qua/
  Cau_3/Python, Cau_3/R    Bảng kết quả Câu 3 (CSV, hình phân phối điểm xu hướng)
  Cau_4/Python, Cau_4/R    Bảng kết quả Câu 4
  so_lieu_trong_bai.csv    Các con số chính đã đưa vào bài thi
  so_sanh_R_Python_bai.csv Bảng đối chiếu R – Python – bài thi
  kiem_tra_cheo_R.txt      Kết quả kiểm tra chéo bằng gói MatchIt
04_Bai_nop/                Bài làm (PDF và DOCX)
05_Video_huong_dan/        Video hướng dẫn chạy bài trên VS Code
```

Mọi câu lệnh dùng đường dẫn tương đối tính từ thư mục gốc, nên có thể chép cả thư mục sang máy khác mà không phải sửa.

## Cài đặt (một lần)

Mở thư mục gốc trong VS Code (File → Open Folder), mở Terminal (Ctrl + `) rồi gõ:

```
powershell -ExecutionPolicy Bypass -File .\cai_dat_moi_truong.ps1
```

Lệnh này tạo môi trường ảo `02_Cau_lenh\Python\.venv` bằng Python 3.12, cài các gói trong `requirements.txt` (numpy, pandas, scipy, statsmodels, linearmodels, matplotlib, openpyxl, xlrd), sau đó chạy `cai_dat_goi.R` để cài các gói R còn thiếu (sandwich, lmtest, MatchIt; readxl đã có). Nếu thư viện chung của R không ghi được, gói R được cài vào `02_Cau_lenh\R\thu_vien`, và các script R tự nhận thư mục này.

## Chạy bài

Chạy tất cả một lần:

```
powershell -ExecutionPolicy Bypass -File .\chay_tat_ca.ps1
```

Hoặc chạy từng bước trong Terminal của VS Code (đứng ở thư mục gốc):

| Bước | Lệnh | Việc làm |
|---|---|---|
| 1 | `.\02_Cau_lenh\Python\.venv\Scripts\python.exe 02_Cau_lenh\Python\cau3.py` | Câu 3: logit điểm xu hướng, vùng hỗ trợ chung, ATT (NN1, NN5, bán kính, hạt nhân, IPW), cân bằng, độ vững, Rosenbaum |
| 2 | `.\02_Cau_lenh\Python\.venv\Scripts\python.exe 02_Cau_lenh\Python\cau4.py` | Câu 4: thống kê năm 2011, mất mẫu, DID gộp và hiệu ứng cố định, PSM-DID, PSM 2015, không đồng nhất theo quy mô |
| 3 | `D:\R-4.5.2\bin\Rscript.exe 02_Cau_lenh\R\cau3.R` | Lặp lại Câu 3 bằng R |
| 4 | `D:\R-4.5.2\bin\Rscript.exe 02_Cau_lenh\R\cau4.R` | Lặp lại Câu 4 bằng R |
| 5 | `D:\R-4.5.2\bin\Rscript.exe 02_Cau_lenh\R\kiem_tra_cheo.R` | Kiểm tra chéo bằng MatchIt (Phụ lục C.4–C.5 của bài) |
| 6 | `D:\R-4.5.2\bin\Rscript.exe 02_Cau_lenh\R\so_sanh_R_Python.R` | Lập bảng so sánh R – Python – số trong bài |

Các bước bootstrap mất vài phút; Câu 3 lâu nhất.

## Số liệu trong bài lấy từ đâu

Mọi con số trong bảng của bài làm do bản Python (`cau3.py`, `cau4.py`) tạo ra. Bản R lặp lại cùng thuật toán để người học dùng R kiểm tra:

- ước lượng điểm (ATT, hệ số DID) và sai số chuẩn Abadie–Imbens, sai số chuẩn cụm trùng với Python;
- sai số chuẩn bootstrap (hạt nhân, bán kính, IPW) chênh nhẹ vì R và Python dùng bộ sinh số ngẫu nhiên khác nhau;
- riêng PSM cắt ngang năm 2015 chỉ với tám biến ít bị tác động (Bảng 4.7, dòng đầu), nhiều doanh nghiệp có điểm xu hướng trùng nhau; khi có nhiều đối chứng cách đều, R và Python chọn láng giềng khác nhau, nên ATT NN1 lệch ở chữ số thứ ba (0,321 so với 0,319). Kết luận không đổi;
- sai số chuẩn mô hình hiệu ứng cố định: `cau4.R` in cả hai cách tính. Cột `se` theo đúng công thức của linearmodels (Python), ma trận cụm thô nhân N/(N − K), với K gồm 780 hiệu ứng doanh nghiệp, hiệu ứng năm và biến DID, nên ra 0,175966 như bài. Cột `se_HC1` là cách mặc định của R (`vcovCL`, type = "HC1"), nhân thêm G/(G − 1) và dùng N − 1 thay cho N, nên ra 0,176022. Hai con số lệch nhau đúng bằng hệ số √[(780/779)·(1559/1560)] ≈ 1,00032.

## Kết quả chính

- Câu 3: so khớp hạt nhân cho ATT của bảo hiểm y tế lên ln(1 + chi tiêu y tế) bằng 0,211 (sai số chuẩn 0,071): hộ có bảo hiểm chi cho y tế nhiều hơn, không ít hơn.
- Câu 4: hệ số DID hiệu ứng cố định của ln(1 + lợi nhuận) bằng −0,244 (sai số chuẩn 0,176, p = 0,166): không có bằng chứng chương trình làm tăng lợi nhuận hay doanh thu đến năm 2015.

## Ghi chú

Đề thi gốc (bản in từ LMS) không đưa vào kho này vì có thông tin tài khoản cá nhân. Thư mục `.venv`, `__pycache__` và `02_Cau_lenh/R/thu_vien` được tạo khi cài đặt và không đưa lên kho.
