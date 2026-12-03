# -*- coding: utf-8 -*-
"""In nhanh bảng kết quả trong 03_Ket_qua ra terminal (dùng khi quay video hướng dẫn).
Cách dùng: python 05_Video_huong_dan/xem_bang.py c4_did | c4_psmdid | c3_att | so_sanh"""
import sys
from pathlib import Path
import pandas as pd

GOC = Path(__file__).resolve().parents[1]
KQ = GOC / '03_Ket_qua'
pd.set_option('display.width', 200); pd.set_option('display.max_columns', 20); pd.set_option('display.max_colwidth', 48)
ten = sys.argv[1] if len(sys.argv) > 1 else 'c4_did'

if ten == 'c4_did':
    d = pd.read_csv(KQ / 'Cau_4/Python/c4_did.csv')
    d = d[d.outcome.isin(['ln_profit', 'ln_revenue'])]
    d = d[['outcome', 'model', 'coef', 'se', 'p', 'N', 'firms']].rename(columns={'model': 'cot', 'coef': 'training×post', 'se': 'SE_cum', 'firms': 'so_DN'})
    print('Bảng 4.5a/4.5b – Khác biệt kép, hệ số training × post (SE cụm theo doanh nghiệp)')
    print(d.round({'training×post': 5, 'SE_cum': 5, 'p': 3}).to_string(index=False))
elif ten == 'c4_psmdid':
    d = pd.read_csv(KQ / 'Cau_4/Python/c4_psmdid.csv')
    d = d[d.outcome.isin(['d_ln_profit', 'd_ln_revenue'])]
    cols = ['outcome', 'raw', 'nn1', 'nn1_p', 'nn5', 'ker', 'ker_se', 'ker_p', 'ipw', 'ipw_p']
    print('Bảng 4.6 – PSM-DID trên Δln (2015 − 2011), mẫu cân bằng')
    print(d[cols].round(4).to_string(index=False))
elif ten == 'c3_att':
    d = pd.read_csv(KQ / 'Cau_3/Python/c3_att.csv')
    cols = ['outcome', 'raw', 'nn1', 'nn1_se', 'nn5', 'rad', 'ker', 'ker_se', 'ipw']
    print('Bảng 3.6 – ATT của bảo hiểm y tế (Câu 3, PSM)')
    print(d[cols].round(4).to_string(index=False))
elif ten == 'so_sanh':
    d = pd.read_csv(KQ / 'so_sanh_R_Python_bai.csv')
    print('So sánh số trong bài – Python – R:', (d.khop == 'khớp').sum(), '/', len(d), 'chỉ tiêu khớp')
    print(d.khop.value_counts().to_string())
    print()
    print(d[d.khop != 'khớp'][['chi_tieu', 'bai_thi', 'python', 'r']].to_string(index=False))
