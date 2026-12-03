# -*- coding: utf-8 -*-
"""CÂU 4 - Đánh giá tác động Chương trình đào tạo ESG miễn phí (triển khai 2011, đánh giá 2015).
Phương pháp chính: Khác biệt kép (DID) trên dữ liệu bảng 2011-2015; kết hợp PSM-DID; kiểm tra độ vững.
Dữ liệu: data_4_11.xls (sheet Q4), 1.952 quan sát, 1.172 doanh nghiệp.
Chạy (từ thư mục gốc dự án): python 02_Cau_lenh/Python/cau4.py
Kết quả ghi vào 03_Ket_qua/Cau_4/Python/"""
import json, warnings, numpy as np, pandas as pd, statsmodels.api as sm
warnings.filterwarnings("ignore")
import sys
if hasattr(sys.stdout, "reconfigure"): sys.stdout.reconfigure(encoding="utf-8")  # in tiếng Việt ổn định trên Windows
import statsmodels.formula.api as smf
from linearmodels.panel import PanelOLS
from psmlib import *

from pathlib import Path
# Đường dẫn tương đối: thư mục gốc của dự án nằm trên 02_Cau_lenh/Python hai cấp
GOC = Path(__file__).resolve().parents[2]
OUT = str(GOC / '03_Ket_qua' / 'Cau_4' / 'Python') + '/'
Path(OUT).mkdir(parents=True, exist_ok=True)
d = pd.read_excel(GOC / '01_So_lieu' / 'Cau_4' / 'data_4_11.xls', sheet_name='Q4', engine='xlrd')
assert d.shape[0] == 1952 and d.isna().sum().sum() == 0
assert (d.groupby('firm_id').training.nunique() == 1).all()   # training không đổi trong từng DN

# ---------- (4b-1) Tạo biến ----------
d['post'] = (d.year == 2015).astype(int)
d['did'] = d.training * d.post
d['ln_profit'] = np.log1p(d.profit); d['ln_revenue'] = np.log1p(d.revenue)
d['ihs_profit'] = np.arcsinh(d.profit); d['ihs_revenue'] = np.arcsinh(d.revenue)
d['ln_size'] = np.log(d.firm_size); d['ln_dsup'] = np.log(d.distance_sup)
d['edu_uni'] = (d.edu == 3).astype(int)
nyear = d.groupby('firm_id').year.transform('nunique'); d['balanced'] = (nyear == 2).astype(int)
R = {}
R['N'] = len(d); R['firms'] = int(d.firm_id.nunique()); R['bal_firms'] = int(d[d.balanced == 1].firm_id.nunique())
R['cells'] = {f'{y}_{t}': int(((d.year == y) & (d.training == t)).sum()) for y in (2011, 2015) for t in (0, 1)}
R['bal_cells'] = {f'{t}': int(d[(d.balanced == 1) & (d.year == 2011) & (d.training == t)].shape[0]) for t in (0, 1)}

COV_ALL = ['internet', 'gender', 'location', 'age', 'age_firm', 'hh_firm', 'main_road', 'port_rail', 'ln_size',
           'diverse', 'advertise', 'edu', 'new_equip', 'export', 'network', 'ln_dsup']
COV_PRE = ['gender', 'age', 'edu', 'location', 'age_firm', 'hh_firm', 'main_road', 'port_rail']   # ít bị chương trình tác động
LABEL = {'internet': 'Có thuê bao internet', 'gender': 'Chủ/giám đốc là nam', 'location': 'Thành phố ≥ 5 triệu dân',
 'age': 'Tuổi chủ/giám đốc (năm)', 'age_firm': 'Tuổi doanh nghiệp (năm)', 'hh_firm': 'Doanh nghiệp gia đình',
 'main_road': 'Tọa lạc tại đường lớn', 'port_rail': 'Gần cảng biển/ga đường sắt', 'ln_size': 'Logarit số lao động',
 'diverse': 'Đa dạng sản phẩm', 'advertise': 'Có chi quảng cáo', 'edu': 'Học vấn chủ/giám đốc (0–3)',
 'new_equip': 'Tỷ lệ thiết bị mới (%)', 'export': 'Xuất khẩu trực tiếp', 'network': 'Tham gia hiệp hội',
 'ln_dsup': 'Logarit khoảng cách đến nhà cung cấp', 'const': 'Hằng số'}

# ---------- (4b-2) Thống kê mô tả ----------
desc = d.groupby(['year', 'training'])[['profit', 'revenue', 'ln_profit', 'ln_revenue', 'firm_size'] + [c for c in COV_ALL if c != 'ln_size']].mean().T
desc.to_csv(OUT + 'c4_desc.csv')
# Kiểm định khác biệt năm 2011 giữa hai nhóm (trước can thiệp theo giả định chính)
b = d[d.year == 2011]; rows = []
for v in ['ln_profit', 'ln_revenue'] + COV_ALL:
    a1, a0 = b.loc[b.training == 1, v], b.loc[b.training == 0, v]
    rows.append([v, a1.mean(), a0.mean(), a1.mean() - a0.mean(), stats.ttest_ind(a1, a0, equal_var=False).pvalue, smd(b[v], b.training)[0]])
pd.DataFrame(rows, columns=['var', 'T', 'C', 'diff', 'p', 'smd']).to_csv(OUT + 'c4_base2011.csv', index=False)

# ---------- (4b-3) Kiểm tra mất mẫu (attrition) ----------
b = d[d.year == 2011].copy(); b['stay'] = b.balanced
att_lpm = smf.ols('stay ~ training', b).fit(cov_type='HC1')
att_lpm2 = smf.ols('stay ~ training + ln_profit + ln_revenue + ' + ' + '.join(COV_ALL), b).fit(cov_type='HC1')
R['attrition'] = dict(stay_T=float(b.loc[b.training == 1, 'stay'].mean()), stay_C=float(b.loc[b.training == 0, 'stay'].mean()),
                      coef=float(att_lpm.params['training']), se=float(att_lpm.bse['training']), p=float(att_lpm.pvalues['training']),
                      coef2=float(att_lpm2.params['training']), se2=float(att_lpm2.bse['training']), p2=float(att_lpm2.pvalues['training']))
# tương tác: mất mẫu có khác nhau theo kết quả ban đầu giữa hai nhóm không
att_int = smf.ols('stay ~ training*ln_profit', b).fit(cov_type='HC1')
R['attrition']['int_coef'] = float(att_int.params['training:ln_profit']); R['attrition']['int_p'] = float(att_int.pvalues['training:ln_profit'])

# ---------- (4b-4) Ước lượng DID ----------
def did_table(yv):
    res = {}
    # (1) DID gộp, toàn bộ mẫu không cân bằng, sai số chuẩn cụm theo doanh nghiệp
    m1 = smf.ols(f'{yv} ~ training + post + did', d).fit(cov_type='cluster', cov_kwds={'groups': d.firm_id})
    # (2) + biến kiểm soát ít bị tác động
    m2 = smf.ols(f'{yv} ~ training + post + did + ' + ' + '.join(COV_PRE), d).fit(cov_type='cluster', cov_kwds={'groups': d.firm_id})
    # (3) + toàn bộ biến kiểm soát (gồm biến có thể là kênh tác động - chỉ để tham chiếu)
    m3 = smf.ols(f'{yv} ~ training + post + did + ' + ' + '.join(COV_ALL), d).fit(cov_type='cluster', cov_kwds={'groups': d.firm_id})
    # (4) Hiệu ứng cố định doanh nghiệp và năm, mẫu bảng cân bằng
    p = d[d.balanced == 1].set_index(['firm_id', 'year'])
    m4 = PanelOLS(p[yv], p[['did']], entity_effects=True, time_effects=True).fit(cov_type='clustered', cluster_entity=True)
    # (5) FE + đặc điểm năm 2011 nhân với post (cho phép xu hướng khác nhau theo đặc điểm ban đầu)
    base = d[(d.balanced == 1) & (d.year == 2011)].set_index('firm_id')[COV_ALL]
    pp = d[d.balanced == 1].copy()
    Xb = base.loc[pp.firm_id].reset_index(drop=True); Xb = (Xb - Xb.mean())
    for c in COV_ALL:
        pp[c + '_xpost'] = Xb[c].values * pp.post.values
    pp = pp.set_index(['firm_id', 'year'])
    m5 = PanelOLS(pp[yv], pp[['did'] + [c + '_xpost' for c in COV_ALL]], entity_effects=True, time_effects=True,
                  drop_absorbed=True).fit(cov_type='clustered', cluster_entity=True)
    out = []
    for k, m in enumerate([m1, m2, m3], 1):
        out.append(dict(model=k, coef=m.params['did'], se=m.bse['did'], p=m.pvalues['did'], N=int(m.nobs),
                        firms=int(d.firm_id.nunique()), r2=m.rsquared, controls={1: 'none', 2: 'pre', 3: 'all'}[k],
                        b_train=m.params['training'], se_train=m.bse['training'], p_train=m.pvalues['training'],
                        b_post=m.params['post'], se_post=m.bse['post'], p_post=m.pvalues['post']))
    for k, m in [(4, m4), (5, m5)]:
        out.append(dict(model=k, coef=m.params['did'], se=m.std_errors['did'], p=m.pvalues['did'], N=int(m.nobs),
                        firms=R['bal_firms'], r2=m.rsquared, controls={4: 'FE', 5: 'FE+X2011xPost'}[k],
                        b_train=np.nan, se_train=np.nan, p_train=np.nan, b_post=np.nan, se_post=np.nan, p_post=np.nan))
    return pd.DataFrame(out), m3
did_all = []
for yv in ['ln_profit', 'ln_revenue', 'ihs_profit', 'ihs_revenue']:
    t, m3 = did_table(yv); t.insert(0, 'outcome', yv); did_all.append(t)
    if yv == 'ln_profit':
        pd.DataFrame({'coef': m3.params, 'se': m3.bse, 'p': m3.pvalues}).to_csv(OUT + 'c4_did_full_profit.csv')
    if yv == 'ln_revenue':
        pd.DataFrame({'coef': m3.params, 'se': m3.bse, 'p': m3.pvalues}).to_csv(OUT + 'c4_did_full_revenue.csv')
did_all = pd.concat(did_all); did_all.to_csv(OUT + 'c4_did.csv', index=False)

# Bảng 2x2 giá trị trung bình (mẫu cân bằng) để minh họa DID
p = d[d.balanced == 1]
tab = p.groupby(['training', 'year'])[['ln_profit', 'ln_revenue']].mean().unstack()
tab.to_csv(OUT + 'c4_2x2.csv')

# ---------- (4b-5) PSM-DID trên mẫu bảng cân bằng ----------
w11 = d[(d.balanced == 1) & (d.year == 2011)].set_index('firm_id')
w15 = d[(d.balanced == 1) & (d.year == 2015)].set_index('firm_id').loc[w11.index]
pdid = w11[COV_ALL + ['training']].copy()
for yv in ['ln_profit', 'ln_revenue']:
    pdid['d_' + yv] = w15[yv] - w11[yv]
    pdid['y15_' + yv] = w15[yv]; pdid['y11_' + yv] = w11[yv]
pdid = pdid.reset_index()
m_ps, ps = logit_ps(pdid, 'training', COV_ALL)
pd.DataFrame({'coef': m_ps.params, 'se': m_ps.bse, 'p': m_ps.pvalues}).to_csv(OUT + 'c4_logit.csv')
R['logit'] = dict(N=int(m_ps.nobs), pseudoR2=float(m_ps.prsquared), LR=float(m_ps.llr), LRp=float(m_ps.llr_pvalue))
dd = pdid.training.values
cs, (lo, hi) = common_support(ps.values, dd)
R['cs'] = dict(lo=float(lo), hi=float(hi), off_T=int(((~cs) & (dd == 1)).sum()), off_C=int(((~cs) & (dd == 0)).sum()))
import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
plt.rcParams['font.family'] = 'Times New Roman'
fig, ax = plt.subplots(figsize=(6.3, 3.2)); bins = np.linspace(0, 1, 41)
ax.hist(ps[dd == 1], bins=bins, alpha=.6, density=True, label='DN có cử nhân viên tham gia (training = 1)')
ax.hist(ps[dd == 0], bins=bins, alpha=.6, density=True, label='DN không tham gia (training = 0)')
ax.set_xlabel('Điểm xu hướng ước lượng (đặc điểm năm 2011)'); ax.set_ylabel('Mật độ'); ax.legend(fontsize=9, loc='upper left')
fig.tight_layout(); fig.savefig(OUT + 'c4_ps_hist.png', dpi=200); plt.close(fig)

sub = pdid[cs].reset_index(drop=True); p_ = ps[cs].values; l_ = np.log(p_ / (1 - p_)); ds = sub.training.values
cal = 0.2 * l_.std(); R['caliper_logit'] = float(cal)
B = 500; rows = []
for yv in ['d_ln_profit', 'd_ln_revenue', 'y15_ln_profit', 'y15_ln_revenue', 'y11_ln_profit', 'y11_ln_revenue']:
    y = sub[yv].values
    raw = y[ds == 1].mean() - y[ds == 0].mean(); traw = stats.ttest_ind(y[ds == 1], y[ds == 0], equal_var=False)
    r1 = nn_match(y, ds, l_, 1, cal); r5 = nn_match(y, ds, l_, 5, cal)
    rk = kernel_att(y, ds, p_, 0.06)
    se_k, _ = bootstrap(lambda idx: kernel_att(y[idx], ds[idx], p_[idx], 0.06)['att'], len(y), B)
    ipw = ipw_att(y, ds, p_)
    def ipw_b(idx):
        s_ = sub.iloc[idx]; _, pp_ = logit_ps(s_, 'training', COV_ALL)
        return ipw_att(s_[yv].values, s_.training.values, pp_.values)
    se_i, _ = bootstrap(ipw_b, len(y), 300)
    rows.append(dict(outcome=yv, raw=raw, raw_se=raw / traw.statistic, nn1=r1['att'], nn1_se=r1['se'], nn1_n1=r1['n_treated'],
                     nn1_nc=r1['n_controls_used'], nn5=r5['att'], nn5_se=r5['se'], ker=rk['att'], ker_se=se_k, ker_n1=rk['n_treated'],
                     ipw=ipw, ipw_se=se_i, n1=int(ds.sum()), n0=int((1 - ds).sum())))
pdd = pd.DataFrame(rows)
for c in ['raw', 'nn1', 'nn5', 'ker', 'ipw']:
    pdd[c + '_p'] = 2 * (1 - stats.norm.cdf(np.abs(pdd[c] / pdd[c + '_se'])))
pdd.to_csv(OUT + 'c4_psmdid.csv', index=False)
# cân bằng sau so khớp NN1
r1 = nn_match(sub.d_ln_profit.values, ds, l_, 1, cal)
w = np.zeros(len(sub)); w[r1['idx_t']] = 1.0; w[np.where(ds == 0)[0]] = r1['weights_c']
bal = []
for c in COV_ALL + ['y11_ln_profit', 'y11_ln_revenue']:
    x = sub[c].values; s0, m1, m0 = smd(x, ds); s1, m1w, m0w = smd(x, ds, w=w)
    bal.append([c, m1, m0, s0, m1w, m0w, s1])
bal = pd.DataFrame(bal, columns=['var', 'T_before', 'C_before', 'smd_before', 'T_after', 'C_after', 'smd_after'])
bal.to_csv(OUT + 'c4_balance.csv', index=False)
s2 = sub[w > 0].copy(); s2['w'] = w[w > 0]
mw = sm.GLM(s2.training, sm.add_constant(s2[COV_ALL].astype(float)), family=sm.families.Binomial(), freq_weights=s2.w).fit()
m0_ = sm.GLM(s2.training, np.ones((len(s2), 1)), family=sm.families.Binomial(), freq_weights=s2.w).fit()
R['balance'] = dict(pR2_before=float(m_ps.prsquared), pR2_after=float(1 - mw.llf / m0_.llf),
                    LRp_after=float(stats.chi2.sf(2 * (mw.llf - m0_.llf), len(COV_ALL))),
                    mean_abs_smd_before=float(bal.smd_before[:len(COV_ALL)].abs().mean()),
                    mean_abs_smd_after=float(bal.smd_after[:len(COV_ALL)].abs().mean()),
                    max_abs_smd_after=float(bal.smd_after[:len(COV_ALL)].abs().max()))

# ---------- (4b-6) Độ vững: nếu năm 2011 đã chịu tác động -> PSM cắt ngang năm 2015 ----------
rob = []
c15 = d[d.year == 2015].reset_index(drop=True)
for name, covs in [('2015_pre', COV_PRE), ('2015_all', COV_ALL)]:
    m_, ps15 = logit_ps(c15, 'training', covs); cs15, _ = common_support(ps15.values, c15.training.values)
    s_ = c15[cs15].reset_index(drop=True); pp_ = ps15[cs15].values; ll_ = np.log(pp_ / (1 - pp_)); dts = s_.training.values
    for yv in ['ln_profit', 'ln_revenue']:
        y = s_[yv].values
        r = nn_match(y, dts, ll_, 1, 0.2 * ll_.std()); rk = kernel_att(y, dts, pp_, 0.06)
        se_k, _ = bootstrap(lambda idx: kernel_att(y[idx], dts[idx], pp_[idx], 0.06)['att'], len(y), B)
        rob.append(dict(spec=name, outcome=yv, nn1=r['att'], nn1_se=r['se'], ker=rk['att'], ker_se=se_k, n1=int(dts.sum()), n0=int((1 - dts).sum()),
                        pR2=float(m_.prsquared)))
rob = pd.DataFrame(rob)
rob['nn1_p'] = 2 * (1 - stats.norm.cdf(np.abs(rob.nn1 / rob.nn1_se))); rob['ker_p'] = 2 * (1 - stats.norm.cdf(np.abs(rob.ker / rob.ker_se)))
rob.to_csv(OUT + 'c4_robust_2015.csv', index=False)

# ---------- (4b-7) Không đồng nhất theo quy mô ban đầu (DID ba lớp, FE) ----------
het = []
med = w11.firm_size.median(); R['size_median_2011'] = float(med)
pp = d[d.balanced == 1].copy()
big = (w11.firm_size > med).astype(int); pp['big'] = big.loc[pp.firm_id].values
pp['did_big'] = pp.did * pp.big; pp['post_big'] = pp.post * pp.big
pp = pp.set_index(['firm_id', 'year'])
for yv in ['ln_profit', 'ln_revenue']:
    m = PanelOLS(pp[yv], pp[['did', 'did_big', 'post_big']], entity_effects=True, time_effects=True).fit(cov_type='clustered', cluster_entity=True)
    het.append(dict(outcome=yv, did=m.params['did'], did_se=m.std_errors['did'], did_p=m.pvalues['did'],
                    did_big=m.params['did_big'], did_big_se=m.std_errors['did_big'], did_big_p=m.pvalues['did_big'],
                    sum_big=m.params['did'] + m.params['did_big'],
                    sum_big_se=float(np.sqrt(m.cov.loc['did', 'did'] + m.cov.loc['did_big', 'did_big'] + 2 * m.cov.loc['did', 'did_big'])),
                    N=int(m.nobs), r2=m.rsquared))
het = pd.DataFrame(het); het['sum_big_p'] = 2 * (1 - stats.norm.cdf(np.abs(het.sum_big / het.sum_big_se)))
het.to_csv(OUT + 'c4_het.csv', index=False)

json.dump(R, open(OUT + 'c4_meta.json', 'w', encoding='utf-8'), indent=1, ensure_ascii=False)
json.dump(dict(LABEL=LABEL, COV_ALL=COV_ALL, COV_PRE=COV_PRE), open(OUT + 'c4_labels.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
pd.set_option('display.width', 250); pd.set_option('display.max_columns', 40)
print(json.dumps(R, indent=1)); print(did_all.round(4)); print(tab.round(3)); print(pdd.round(4).T); print(bal.round(2)); print(rob.round(4)); print(het.round(4))
