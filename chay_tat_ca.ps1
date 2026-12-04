# Chạy toàn bộ câu lệnh Câu 3 và Câu 4 (Python rồi R) và so sánh kết quả.
# Mở PowerShell tại thư mục gốc dự án rồi gõ:  powershell -ExecutionPolicy Bypass -File .\chay_tat_ca.ps1
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$env:PYTHONUTF8 = "1"
$py = ".\02_Cau_lenh\Python\.venv\Scripts\python.exe"
$rs = "D:\R-4.5.2\bin\Rscript.exe"
& $py 02_Cau_lenh\Python\cau3.py
& $py 02_Cau_lenh\Python\cau4.py
& $rs 02_Cau_lenh\R\cau3.R
& $rs 02_Cau_lenh\R\cau4.R
& $rs 02_Cau_lenh\R\kiem_tra_cheo.R
& $rs 02_Cau_lenh\R\so_sanh_R_Python.R
