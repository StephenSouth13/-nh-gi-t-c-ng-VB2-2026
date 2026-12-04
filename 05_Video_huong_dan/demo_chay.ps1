# Kịch bản demo chạy trong terminal VS Code (dùng để quay video hướng dẫn)
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$env:PYTHONUTF8 = '1'
$GOC = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path "$GOC\02_Cau_lenh")) { $GOC = (Get-Location).Path }
Set-Location $GOC
$code = 'D:\Microsoft VS Code\bin\code.cmd'
$py = '.\02_Cau_lenh\Python\.venv\Scripts\python.exe'
$rs = 'D:\R-4.5.2\bin\Rscript.exe'
$M = 'C:\Users\Admin\vb2-exam\video\markers.txt'
function Buoc($n, $ten) { "$n`t$([DateTimeOffset]::Now.ToUnixTimeMilliseconds())" | Add-Content $M; Write-Host ""; Write-Host "===== BƯỚC $n. $ten =====" -ForegroundColor Cyan }
$U = 'C:\Users\Admin\vb2-exam\vscode-rec'
function Mo($f) { & $code --user-data-dir $U --extensions-dir "$U\ext" -r $f | Out-Null }
Clear-Host
Start-Sleep 8
Buoc 1 'Cấu trúc thư mục bài làm'
Mo 'README.md'
Get-ChildItem -Directory | Where-Object Name -ne 'Data' | Select-Object -ExpandProperty Name
Start-Sleep 6
Buoc 2 'Số liệu gốc: 01_So_lieu'
Get-ChildItem 01_So_lieu -Recurse -File | ForEach-Object { '{0,-40} {1,8:N0} KB' -f $_.FullName.Substring($GOC.Length+1), ($_.Length/1KB) }
Start-Sleep 6
Buoc 3 'Môi trường Python (.venv) và gói đã cài'
Mo '02_Cau_lenh\Python\requirements.txt'
& $py -c "import sys,pandas,numpy,statsmodels,linearmodels,scipy;print('Python',sys.version.split()[0]);print('pandas',pandas.__version__,'| numpy',numpy.__version__,'| statsmodels',statsmodels.__version__,'| linearmodels',linearmodels.__version__,'| scipy',scipy.__version__)"
Start-Sleep 5
Buoc 4 'Câu 4 - chạy Python: python 02_Cau_lenh\Python\cau4.py'
Mo '02_Cau_lenh\Python\cau4.py'
Start-Sleep 4
$t = Get-Date
& $py 02_Cau_lenh\Python\cau4.py
Write-Host ("Xong cau4.py sau {0:N0} giây" -f ((Get-Date) - $t).TotalSeconds) -ForegroundColor Green
Buoc 5 'Câu 4 - đọc bảng DID (Bảng 4.5a/4.5b)'
Mo '03_Ket_qua\Cau_4\Python\c4_did.csv'
Import-Csv 03_Ket_qua\Cau_4\Python\c4_did.csv | Select-Object outcome, model, @{n='he_so';e={[math]::Round([double]$_.coef,4)}}, @{n='sai_so';e={[math]::Round([double]$_.se,4)}}, @{n='p';e={[math]::Round([double]$_.p,3)}} | Format-Table -AutoSize | Out-String -Width 120 | Write-Host
Start-Sleep 8
Buoc 6 'Câu 4 - PSM-DID'
Mo '03_Ket_qua\Cau_4\Python\c4_psmdid.csv'
Import-Csv 03_Ket_qua\Cau_4\Python\c4_psmdid.csv | Select-Object outcome, @{n='NN1';e={[math]::Round([double]$_.nn1,4)}}, @{n='NN5';e={[math]::Round([double]$_.nn5,4)}}, @{n='hat_nhan';e={[math]::Round([double]$_.ker,4)}}, @{n='IPW';e={[math]::Round([double]$_.ipw,4)}} | Format-Table -AutoSize | Out-String -Width 120 | Write-Host
Start-Sleep 7
Buoc 7 'Câu 3 - PSM: cau3.py (đã chạy sẵn vì bootstrap lâu) và bảng ATT'
Mo '02_Cau_lenh\Python\cau3.py'
Start-Sleep 4
Mo '03_Ket_qua\Cau_3\Python\c3_att.csv'
Import-Csv 03_Ket_qua\Cau_3\Python\c3_att.csv | Select-Object outcome, @{n='Chenh_lech';e={[math]::Round([double]$_.raw,4)}}, @{n='NN1';e={[math]::Round([double]$_.nn1,4)}}, @{n='NN5';e={[math]::Round([double]$_.nn5,4)}}, @{n='Ban_kinh';e={[math]::Round([double]$_.rad,4)}}, @{n='Hat_nhan';e={[math]::Round([double]$_.ker,4)}}, @{n='IPW';e={[math]::Round([double]$_.ipw,4)}} | Format-Table -AutoSize | Out-String -Width 140 | Write-Host
Start-Sleep 8
Buoc 8 'Kiểm tra chéo bằng R: Rscript 02_Cau_lenh\R\kiem_tra_cheo.R'
Mo '02_Cau_lenh\R\kiem_tra_cheo.R'
Start-Sleep 3
& $rs 02_Cau_lenh\R\kiem_tra_cheo.R
Get-Content 03_Ket_qua\kiem_tra_cheo_R.txt -Encoding UTF8 | Write-Host
Start-Sleep 8
Buoc 9 'So sánh R - Python - số trong bài'
& $rs 02_Cau_lenh\R\so_sanh_R_Python.R
Mo '03_Ket_qua\so_sanh_R_Python_bai.csv'
$b = Import-Csv 03_Ket_qua\so_sanh_R_Python_bai.csv -Encoding UTF8
$b | Group-Object khop | Select-Object @{n='ket_qua';e={$_.Name}}, Count | Format-Table -AutoSize | Out-String | Write-Host
$b | Where-Object khop -ne 'khớp' | Select-Object chi_tieu, bai_thi, python, r | Format-Table -AutoSize | Out-String -Width 140 | Write-Host
Start-Sleep 8
Buoc 10 'Bài nộp: 04_Bai_nop'
Get-ChildItem 04_Bai_nop | ForEach-Object { '{0,-50} {1,8:N0} KB' -f $_.Name, ($_.Length/1KB) }
Start-Sleep 7
Buoc 11 'Kết thúc'
Start-Sleep 3
"KETTHUC`t$([DateTimeOffset]::Now.ToUnixTimeMilliseconds())" | Add-Content $M
