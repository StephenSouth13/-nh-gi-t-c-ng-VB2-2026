# Cài môi trường (chạy một lần): tạo .venv cho Python và cài gói R còn thiếu.
# powershell -ExecutionPolicy Bypass -File .\cai_dat_moi_truong.ps1
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$python = "C:\Users\Admin\AppData\Local\Programs\Python\Python312\python.exe"
if (-not (Test-Path .\02_Cau_lenh\Python\.venv\Scripts\python.exe)) { & $python -m venv .\02_Cau_lenh\Python\.venv }
& .\02_Cau_lenh\Python\.venv\Scripts\python.exe -m pip install --upgrade pip
& .\02_Cau_lenh\Python\.venv\Scripts\python.exe -m pip install -r .\02_Cau_lenh\Python\requirements.txt
& "D:\R-4.5.2\bin\Rscript.exe" .\02_Cau_lenh\R\cai_dat_goi.R
