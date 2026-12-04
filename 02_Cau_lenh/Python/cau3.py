# -*- coding: utf-8 -*-
"""CÂU 3 - Đánh giá tác động Dự án BHYT bằng So khớp điểm xu hướng (PSM).
Dữ liệu: data_3_11.xls (sheet Q3), 6.390 hộ, khảo sát quý 4/2019.
Chạy (từ thư mục gốc dự án): python 02_Cau_lenh/Python/cau3.py
Kết quả ghi vào 03_Ket_qua/Cau_3/Python/"""
import json, warnings, numpy as np, pandas as pd, statsmodels.api as sm
warnings.filterwarnings("ignore")
import sys
if hasattr(sys.stdout, "reconfigure"): sys.stdout.reconfigure(encoding="utf-8")  # in tiếng Việt ổn định trên Windows
import statsmodels.formula.api as smf
from psmlib import *
from psmlib import _nn_idx

from pathlib import Path
# Đường dẫn tương đối: thư mục gốc của dự án nằm trên 02_Cau_lenh/Python hai cấp
GOC = Path(__file__).resolve().parents[2]
OUT = str(GOC / '03_Ket_qua' / 'Cau_3' / 'Python') + '/'
Path(OUT).mkdir(parents=True, exist_ok=True)
d = pd.read_excel(GOC / '01_So_lieu' / 'Cau_3' / 'data_3_11.xls', sheet_name='Q3', engine='xlrd')
assert d.shape == (6390, 19) and d.isna().sum().sum() == 0

# ---------- (3b-1) Tạo biến ----------
d['ln_exp'] = np.log1p(d.exptot_health)            # ln(1 + chi tiêu y tế)
d['ihs_exp'] = np.arcsinh(d.exptot_health)         # biến đổi sin hyperbolic ngược
p99 = d.exptot_health.quantile(0.99)
d['exp_w99'] = d.exptot_health.clip(upper=p99)     # chi tiêu y tế winsorize tại phân vị 99
d['agehead2'] = d.agehead ** 2 / 100
d['single'] = (d.married == 2).astype(int); d['mar_other'] = (d.married == 3).astype(int)
for k in range(1, 5): d[f'edu{k}'] = (d.educhead == k).astype(int)
d['job1'] = (d.job == 1).astype(int); d['job2p'] = (d.job >= 2).astype(int)
d['ln_income'] = np.log1p(d.income); d['inc0'] = (d.income == 0).astype(int)
d['ln_house'] = np.log(d.house_size)

COV_MAIN = ['agehead', 'agehead2', 'genderhead', 'single', 'mar_other', 'edu1', 'edu2', 'edu3', 'edu4',
            'famsize', 'urban', 'job1', 'job2p', 'ln_income', 'inc0', 'ln_house', 'water', 'saving',
            'internet', 'network', 'distance', 'free_day']
COV_NOINC = [c for c in COV_MAIN if c not in ('ln_income', 'inc0', 'saving')]
COV_SICK = COV_MAIN + ['sickness']
LABEL = {'agehead': 'Tuổi chủ hộ (năm)', 'agehead2': 'Tuổi chủ hộ bình phương/100', 'genderhead': 'Chủ hộ là nữ',
 'single': 'Chủ hộ độc thân', 'mar_other': 'Tình trạng hôn nhân khác', 'edu1': 'Học vấn: tiểu học',
 'edu2': 'Học vấn: trung học cơ sở', 'edu3': 'Học vấn: trung học phổ thông', 'edu4': 'Học vấn: cao đẳng/đại học',
 'famsize': 'Quy mô hộ (người)', 'urban': 'Thành thị', 'job1': 'Chủ hộ có một việc làm', 'job2p': 'Chủ hộ có từ hai việc làm',
 'ln_income': 'Logarit (1 + thu nhập hộ)', 'inc0': 'Hộ báo cáo thu nhập bằng 0', 'ln_house': 'Logarit diện tích nhà ở',
 'water': 'Tiếp cận nước máy', 'saving': 'Có gửi tiết kiệm', 'internet': 'Có thuê bao internet',
 'network': 'Tham gia hội/nhóm xã hội', 'distance': 'Thời gian đến cơ sở y tế nhà nước (phút)',
 'free_day': 'Số ngày rảnh/tháng của chủ hộ', 'sickness': 'Có thành viên đi khám chữa bệnh', 'const': 'Hằng số'}
OUTC = {'ln_exp': 'Logarit (1 + chi tiêu y tế)', 'ihs_exp': 'IHS (chi tiêu y tế)',
        'exptot_health': 'Chi tiêu y tế (ngàn ĐVT)', 'exp_w99': 'Chi tiêu y tế, winsorize 1% (ngàn ĐVT)',
        'sickness': 'Có thành viên đi khám chữa bệnh (0/1)'}
R = {}

# ---------- (3b-2) Thống kê mô tả theo nhóm ----------
desc_vars = ['exptot_health', 'ln_exp', 'sickness', 'income', 'famsize', 'genderhead', 'agehead', 'educhead',
             'urban', 'job', 'house_size', 'water', 'saving', 'internet', 'network', 'distance', 'free_day']
rows = []
for v in desc_vars:
    a, b = d.loc[d.insurance == 1, v], d.loc[d.insurance == 0, v]
    t = stats.ttest_ind(a, b, equal_var=False)
    rows.append([v, d[v].mean(), d[v].std(), a.mean(), b.mean(), a.mean() - b.mean(), t.pvalue])
desc = pd.DataFrame(rows, columns=['var', 'mean_all', 'sd_all', 'mean_T', 'mean_C', 'diff', 'p'])
desc.to_csv(OUT + 'c3_desc.csv', index=False)
R['N'] = len(d); R['N1'] = int(d.insurance.sum()); R['N0'] = int((1 - d.insurance).sum())
R['p99'] = float(p99); R['share_zero_exp'] = float((d.exptot_health == 0).mean())
R['share_inc0'] = float((d.income == 0).mean())

# ---------- (3b-3) Mô hình logit điểm xu hướng ----------
models = {}
for name, covs in [('main', COV_MAIN), ('noinc', COV_NOINC), ('sick', COV_SICK)]:
    m, ps = logit_ps(d, 'insurance', covs)
    models[name] = (m, ps, covs)
m, ps, covs = models['main']
mfx = m.get_margeff(at='overall').summary_frame()
lt = pd.DataFrame({'coef': m.params, 'se': m.bse, 'p': m.pvalues})
lt['mfx'] = mfx['dy/dx'].reindex(lt.index); lt['mfx_se'] = mfx['Std. Err.'].reindex(lt.index)
lt.to_csv(OUT + 'c3_logit.csv')
R['logit'] = dict(N=int(m.nobs), pseudoR2=float(m.prsquared), ll=float(m.llf), LR=float(m.llr), LRp=float(m.llr_pvalue))
# logit với biến sickness (đặc tả độ vững) - lưu để báo cáo
ms = models['sick'][0]
pd.DataFrame({'coef': ms.params, 'se': ms.bse, 'p': ms.pvalues}).to_csv(OUT + 'c3_logit_sick.csv')

# ---------- (3b-4) Vùng hỗ trợ chung ----------
dd = d.insurance.values
cs, (lo, hi) = common_support(ps.values, dd)
R['cs'] = dict(lo=float(lo), hi=float(hi), off_T=int(((~cs) & (dd == 1)).sum()), off_C=int(((~cs) & (dd == 0)).sum()),
               ps_T=[float(x) for x in np.percentile(ps[dd == 1], [0, 1, 5, 25, 50, 75, 95, 99, 100])],
               ps_C=[float(x) for x in np.percentile(ps[dd == 0], [0, 1, 5, 25, 50, 75, 95, 99, 100])])
# biểu đồ phân phối điểm xu hướng (hình vẽ bằng matplotlib, không phải ảnh chụp màn hình)
import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
plt.rcParams['font.family'] = 'Times New Roman'
fig, ax = plt.subplots(figsize=(6.3, 3.2))
bins = np.linspace(0, 1, 41)
ax.hist(ps[dd == 1], bins=bins, alpha=.6, density=True, label='Hộ có mua BHYT (insurance = 1)')
ax.hist(ps[dd == 0], bins=bins, alpha=.6, density=True, label='Hộ không mua BHYT (insurance = 0)')
ax.set_xlabel('Điểm xu hướng ước lượng'); ax.set_ylabel('Mật độ'); ax.legend(fontsize=9, loc='upper left')
fig.tight_layout(); fig.savefig(OUT + 'c3_ps_hist.png', dpi=200); plt.close(fig)

# ---------- (3b-5) Ước lượng ATT ----------
dcs = d[cs].reset_index(drop=True); pcs = ps[cs].values; dcs_d = dcs.insurance.values
lps = np.log(pcs / (1 - pcs)); cal = 0.2 * lps.std()
# caliper trên thang điểm xu hướng tương ứng: dùng caliper trên logit(ps) theo Austin (2011)
def nn_on_logit(y, M, caliper):
    return nn_match(y, dcs_d, lps, M=M, caliper=caliper)
B = 300
att_rows = []
for yv in ['ln_exp', 'ihs_exp', 'exptot_health', 'exp_w99', 'sickness']:
    y = dcs[yv].values
    raw = y[dcs_d == 1].mean() - y[dcs_d == 0].mean()
    traw = stats.ttest_ind(y[dcs_d == 1], y[dcs_d == 0], equal_var=False)
    r1 = nn_on_logit(y, 1, cal); r5 = nn_on_logit(y, 5, cal)
    rk = kernel_att(y, dcs_d, pcs, bw=0.06)
    se_k, _ = bootstrap(lambda idx: kernel_att(y[idx], dcs_d[idx], pcs[idx], 0.06)['att'], len(y), B)
    rr = kernel_att(y, dcs_d, pcs, radius=0.01)
    se_r, _ = bootstrap(lambda idx: kernel_att(y[idx], dcs_d[idx], pcs[idx], radius=0.01)['att'], len(y), B)
    # IPW-ATT với điểm xu hướng ước lượng lại trong mỗi mẫu bootstrap
    ipw = ipw_att(y, dcs_d, pcs)
    def ipw_b(idx):
        sub = dcs.iloc[idx]; _, p_ = logit_ps(sub, 'insurance', COV_MAIN)
        return ipw_att(sub[yv].values, sub.insurance.values, p_.values)
    se_i, _ = bootstrap(ipw_b, len(y), 150)
    rec = dict(outcome=yv, raw=raw, raw_se=raw / traw.statistic,
               nn1=r1['att'], nn1_se=r1['se'], nn1_n1=r1['n_treated'], nn1_off=r1['n_treated_off'], nn1_nc=r1['n_controls_used'],
               nn5=r5['att'], nn5_se=r5['se'], nn5_n1=r5['n_treated'], nn5_nc=r5['n_controls_used'],
               rad=rr['att'], rad_se=se_r, rad_n1=rr['n_treated'], rad_nc=rr['n_controls_used'],
               ker=rk['att'], ker_se=se_k, ker_n1=rk['n_treated'], ker_nc=rk['n_controls_used'],
               ipw=ipw, ipw_se=se_i, n1=int(dcs_d.sum()), n0=int((1 - dcs_d).sum()))
    att_rows.append(rec)
att = pd.DataFrame(att_rows)
for c in ['raw', 'nn1', 'nn5', 'rad', 'ker', 'ipw']:
    att[c + '_p'] = 2 * (1 - stats.norm.cdf(np.abs(att[c] / att[c + '_se'])))
att.to_csv(OUT + 'c3_att.csv', index=False)
R['caliper_logit'] = float(cal)

# ---------- (3b-6) Kiểm định cân bằng cho ba thuật toán so khớp chính ----------
def weights_from(res_t, wc):
    w = np.zeros(len(dcs)); w[res_t] = 1.0; w[np.where(dcs_d == 0)[0]] = wc; return w
r1 = nn_on_logit(dcs.ln_exp.values, 1, cal); r5 = nn_on_logit(dcs.ln_exp.values, 5, cal)
itk, ick, Wk = kernel_weights(dcs_d, pcs, 0.06)
WTS = {'nn1': weights_from(r1['idx_t'], r1['weights_c']), 'nn5': weights_from(r5['idx_t'], r5['weights_c']),
       'ker': weights_from(itk, Wk)}
bal = []
for c in COV_MAIN:
    x = dcs[c].values
    s0, m1, m0 = smd(x, dcs_d)
    vr0 = x[dcs_d == 1].var(ddof=1) / x[dcs_d == 0].var(ddof=1)
    row = [c, m1, m0, s0, vr0]
    for k in ['nn1', 'nn5', 'ker']:
        w_ = WTS[k]; mt = w_ > 0
        s1, m1w, m0w = smd(x[mt], dcs_d[mt], w=w_[mt])
        # smd() dùng phương sai của mẫu truyền vào; chuẩn hoá lại theo phương sai trước so khớp
        s1 = 100 * (m1w - m0w) / np.sqrt((x[dcs_d == 1].var(ddof=1) + x[dcs_d == 0].var(ddof=1)) / 2)
        vr1 = wvar(x[(dcs_d == 1) & mt], w_[(dcs_d == 1) & mt]) / wvar(x[(dcs_d == 0) & mt], w_[(dcs_d == 0) & mt])
        row += [m0w, s1, vr1]
    bal.append(row)
bal = pd.DataFrame(bal, columns=['var', 'T_before', 'C_before', 'smd_before', 'vr_before',
                                 'C_nn1', 'smd_nn1', 'vr_nn1', 'C_nn5', 'smd_nn5', 'vr_nn5', 'C_ker', 'smd_ker', 'vr_ker'])
bal.to_csv(OUT + 'c3_balance.csv', index=False)
# pseudo R2 và kiểm định LR trước/sau so khớp (logit có trọng số trên mẫu đã so khớp)
R['balance'] = dict(pR2_before=float(m.prsquared), mean_abs_smd_before=float(bal.smd_before.abs().mean()))
for k in ['nn1', 'nn5', 'ker']:
    w_ = WTS[k]; sub = dcs[w_ > 0].copy(); sub['w'] = w_[w_ > 0]
    mw = sm.GLM(sub.insurance, sm.add_constant(sub[COV_MAIN].astype(float)), family=sm.families.Binomial(), freq_weights=sub.w).fit()
    m_null = sm.GLM(sub.insurance, np.ones((len(sub), 1)), family=sm.families.Binomial(), freq_weights=sub.w).fit()
    R['balance'][k] = dict(pR2_after=float(1 - mw.llf / m_null.llf), LRp_after=float(stats.chi2.sf(2 * (mw.llf - m_null.llf), len(COV_MAIN))),
                           mean_abs_smd_after=float(bal['smd_' + k].abs().mean()), max_abs_smd_after=float(bal['smd_' + k].abs().max()),
                           n_over10=int((bal['smd_' + k].abs() > 10).sum()))
w = WTS['nn1']
# ---------- (3b-7) Độ vững: đặc tả điểm xu hướng khác & hồi quy ----------
rob = []
for name in ['main', 'noinc', 'sick']:
    m_, ps_, covs_ = models[name]
    cs_, _ = common_support(ps_.values, dd)
    sub = d[cs_].reset_index(drop=True); p_ = ps_[cs_].values; l_ = np.log(p_ / (1 - p_)); dsub = sub.insurance.values
    for yv in ['ln_exp', 'exptot_health']:
        r = nn_match(sub[yv].values, dsub, l_, M=1, caliper=0.2 * l_.std())
        rk = kernel_att(sub[yv].values, dsub, p_, 0.06)
        se_k, _ = bootstrap(lambda idx: kernel_att(sub[yv].values[idx], dsub[idx], p_[idx], 0.06)['att'], len(sub), B)
        rob.append(dict(spec=name, outcome=yv, nn1=r['att'], nn1_se=r['se'], ker=rk['att'], ker_se=se_k,
                        n1=r['n_treated'], pR2=float(m_.prsquared), off=int((~cs_).sum())))
# Hồi quy OLS có biến kiểm soát (tham chiếu, không phải kết quả chính) với sai số chuẩn vững HC1
for yv in ['ln_exp', 'exptot_health']:
    f = yv + ' ~ insurance + ' + ' + '.join(COV_MAIN)
    o = smf.ols(f, d).fit(cov_type='HC1')
    rob.append(dict(spec='ols', outcome=yv, nn1=o.params['insurance'], nn1_se=o.bse['insurance'], ker=np.nan, ker_se=np.nan,
                    n1=int(o.nobs), pR2=float(o.rsquared), off=0))
    # Hồi quy có trọng số trên mẫu đã so khớp NN1 (điều chỉnh sai lệch dư)
    for k in ['nn1', 'ker']:
        w_ = WTS[k]; sub = dcs[w_ > 0].copy(); sub['w'] = w_[w_ > 0]
        ow = smf.wls(f, sub, weights=sub.w).fit(cov_type='HC1')
        rob.append(dict(spec='matched_wls_' + k, outcome=yv, nn1=ow.params['insurance'], nn1_se=ow.bse['insurance'], ker=np.nan, ker_se=np.nan,
                        n1=int(ow.nobs), pR2=float(ow.rsquared), off=0))
rob = pd.DataFrame(rob)
rob['nn1_p'] = 2 * (1 - stats.norm.cdf(np.abs(rob.nn1 / rob.nn1_se)))
rob['ker_p'] = 2 * (1 - stats.norm.cdf(np.abs(rob.ker / rob.ker_se)))
rob.to_csv(OUT + 'c3_robust.csv', index=False)
# Lưu bảng OLS đầy đủ cho phụ lục
o = smf.ols('ln_exp ~ insurance + ' + ' + '.join(COV_MAIN), d).fit(cov_type='HC1')
pd.DataFrame({'coef': o.params, 'se': o.bse, 'p': o.pvalues}).to_csv(OUT + 'c3_ols_full.csv')
R['ols_r2'] = float(o.rsquared); R['ols_n'] = int(o.nobs)

# ---------- (3b-8) Phân tích độ nhạy Rosenbaum (cặp NN1 không caliper trên mẫu hỗ trợ chung) ----------
r1nc = nn_match(dcs.ln_exp.values, dcs_d, lps, M=1, caliper=None, se=False)
it = np.where(dcs_d == 1)[0]; ic = np.where(dcs_d == 0)[0]
idx, _ = _nn_idx(lps[it], lps[ic], 1)
diff = dcs.ln_exp.values[it] - dcs.ln_exp.values[ic[idx[:, 0]]]
gam = [1, 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 2.0]
rb = rosenbaum_bounds(diff, gam)
pd.DataFrame(rb, columns=['gamma', 'p_upper']).to_csv(OUT + 'c3_rosenbaum.csv', index=False)

# ---------- (3b-9) Tác động không đồng nhất: thành thị/nông thôn ----------
het = []
for u in [0, 1]:
    sel = (dcs.urban.values == u)
    y = dcs.ln_exp.values[sel]; dsel = dcs_d[sel]; l_ = lps[sel]; p_ = pcs[sel]
    r = nn_match(y, dsel, l_, M=1, caliper=cal)
    rk = kernel_att(y, dsel, p_, 0.06)
    se_k, _ = bootstrap(lambda idx: kernel_att(y[idx], dsel[idx], p_[idx], 0.06)['att'], len(y), B)
    het.append(dict(group='urban' if u else 'rural', nn1=r['att'], nn1_se=r['se'], ker=rk['att'], ker_se=se_k,
                    n1=int(dsel.sum()), n0=int((1 - dsel).sum())))
het = pd.DataFrame(het)
het['nn1_p'] = 2 * (1 - stats.norm.cdf(np.abs(het.nn1 / het.nn1_se)))
het['ker_p'] = 2 * (1 - stats.norm.cdf(np.abs(het.ker / het.ker_se)))
het.to_csv(OUT + 'c3_het.csv', index=False)

json.dump(R, open(OUT + 'c3_meta.json', 'w', encoding='utf-8'), indent=1, ensure_ascii=False)
json.dump(dict(LABEL=LABEL, OUTC=OUTC, COV_MAIN=COV_MAIN), open(OUT + 'c3_labels.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
pd.set_option('display.width', 250); pd.set_option('display.max_columns', 40)
print(desc.round(3)); print(lt.round(4)); print(json.dumps(R, indent=1))
print(att.round(4).T); print(bal.round(2)); print(rob.round(4)); print(rb); print(het.round(4))
