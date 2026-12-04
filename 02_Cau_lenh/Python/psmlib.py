"""Thư viện tự viết cho so khớp điểm xu hướng (PSM) - dùng chung cho Câu 3 và Câu 4.
Các hàm: ước lượng điểm xu hướng (logit), so khớp láng giềng gần nhất (có hoàn lại, caliper),
so khớp bán kính, so khớp hạt nhân (Epanechnikov), trọng số nghịch đảo xác suất (IPW-ATT),
sai số chuẩn Abadie-Imbens (2006) cho ước lượng so khớp láng giềng, bootstrap,
kiểm định cân bằng (chênh lệch chuẩn hoá) và cận Rosenbaum (Wilcoxon signed-rank)."""
import numpy as np, pandas as pd
import statsmodels.api as sm
from scipy import stats

def logit_ps(df, treat, covs):
    X = sm.add_constant(df[covs].astype(float))
    m = sm.Logit(df[treat].astype(float), X).fit(disp=0, maxiter=200)
    return m, m.predict(X)

def common_support(ps, d):
    lo, hi = ps[d == 0].min(), ps[d == 0].max()
    lo1, hi1 = ps[d == 1].min(), ps[d == 1].max()
    lo_, hi_ = max(lo, lo1), min(hi, hi1)
    return (ps >= lo_) & (ps <= hi_), (lo_, hi_)

def _nn_idx(ps_t, ps_c, M):
    # trả về chỉ số M láng giềng gần nhất (theo |ps_t - ps_c|) cho từng đơn vị xử lý
    order = np.argsort(ps_c); sc = ps_c[order]
    out = np.empty((len(ps_t), M), dtype=int); dist = np.empty((len(ps_t), M))
    for i, p in enumerate(ps_t):
        j = np.searchsorted(sc, p)
        lo, hi = max(0, j - M), min(len(sc), j + M)
        cand = np.arange(lo, hi)
        dd = np.abs(sc[cand] - p)
        k = np.argsort(dd, kind='stable')[:M]
        out[i] = order[cand[k]]; dist[i] = dd[k]
    return out, dist

def nn_match(y, d, ps, M=1, caliper=None, se=True):
    """ATT bằng so khớp M láng giềng gần nhất có hoàn lại trên điểm xu hướng.
    Sai số chuẩn theo Abadie & Imbens (2006) cho ATT (phương sai có điều kiện ước lượng
    bằng cách so khớp trong cùng nhóm)."""
    y = np.asarray(y, float); d = np.asarray(d, int); ps = np.asarray(ps, float)
    it = np.where(d == 1)[0]; ic = np.where(d == 0)[0]
    idx, dist = _nn_idx(ps[it], ps[ic], M)
    keep = np.ones(len(it), bool)
    if caliper is not None:
        keep = dist[:, 0] <= caliper
    it_k = it[keep]; idx_k = idx[keep]; dist_k = dist[keep]
    valid = np.ones_like(dist_k, bool) if caliper is None else (dist_k <= caliper)
    y0hat = np.array([y[ic[r[v]]].mean() for r, v in zip(idx_k, valid)])
    tau_i = y[it_k] - y0hat
    att = tau_i.mean(); N1 = len(it_k)
    # K_j: tổng trọng số mỗi đối chứng được dùng
    K = np.zeros(len(ic))
    for r, v in zip(idx_k, valid):
        K[r[v]] += 1.0 / v.sum()
    res = dict(att=att, n_treated=N1, n_treated_off=int((~keep).sum()),
               n_controls_used=int((K > 0).sum()), weights_c=K, idx_t=it_k)
    if se:
        # sigma^2 cho đối chứng: so khớp với đối chứng gần nhất khác (J=1)
        psc = ps[ic]; order = np.argsort(psc); sc = psc[order]; yc = y[ic][order]
        sig2 = np.empty(len(ic))
        for pos in range(len(sc)):
            cands = [q for q in (pos - 1, pos + 1) if 0 <= q < len(sc)]
            q = min(cands, key=lambda q: abs(sc[q] - sc[pos]))
            sig2[order[pos]] = 0.5 * (yc[pos] - yc[q]) ** 2
        # Ghi chú: công thức AI(2006) cho ATT:
        # V = 1/N1^2 [ sum_{treated}(Y_i - Yhat0_i - att)^2 + sum_{controls} (K_j^2 - K_j') sigma^2_j ]
        # với K_j' = sum (1/M_i^2) ; khi M cố định, K_j' = K_j / M.
        Kp = np.zeros(len(ic))
        for r, v in zip(idx_k, valid):
            Kp[r[v]] += 1.0 / v.sum() ** 2
        V = (np.sum((tau_i - att) ** 2) + np.sum((K ** 2 - Kp) * sig2)) / N1 ** 2
        res['se'] = np.sqrt(V)
    return res

def kernel_weights(d, ps, bw=0.06, radius=None):
    """Trọng số cho đối chứng: hạt nhân Epanechnikov (bw) hoặc bán kính (radius, trọng số đều)."""
    d = np.asarray(d, int); ps = np.asarray(ps, float)
    it = np.where(d == 1)[0]; ic = np.where(d == 0)[0]
    U = ps[ic][None, :] - ps[it][:, None]          # ma trận chênh lệch (xử lý x đối chứng)
    if radius is not None:
        Wm = (np.abs(U) <= radius).astype(float)
    else:
        Z = U / bw; Wm = np.where(np.abs(Z) < 1, 0.75 * (1 - Z ** 2), 0.0)
    s = Wm.sum(1); used = s > 0
    W = (Wm[used] / s[used][:, None]).sum(0)
    return it[used], ic, W

def kernel_att(y, d, ps, bw=0.06, radius=None):
    y = np.asarray(y, float)
    it, ic, W = kernel_weights(d, ps, bw, radius)
    att = y[it].mean() - np.sum(W * y[ic]) / len(it)
    return dict(att=att, n_treated=len(it), n_treated_off=int((np.asarray(d) == 1).sum() - len(it)),
                n_controls_used=int((W > 0).sum()), weights_c=W, idx_t=it)

def ipw_att(y, d, ps):
    y = np.asarray(y, float); d = np.asarray(d, int); ps = np.asarray(ps, float)
    w = ps / (1 - ps)
    return y[d == 1].mean() - np.sum(w[d == 0] * y[d == 0]) / np.sum(w[d == 0])

def bootstrap(fun, n, B=500, seed=12345):
    rng = np.random.default_rng(seed); vals = []
    for b in range(B):
        idx = rng.integers(0, n, n)
        try:
            vals.append(fun(idx))
        except Exception:
            pass
    return np.std(vals, ddof=1), np.array(vals)

def smd(x, d, w=None):
    """Chênh lệch trung bình chuẩn hoá (%), mẫu số là căn của trung bình phương sai hai nhóm trước so khớp."""
    x = np.asarray(x, float); d = np.asarray(d, int)
    s = np.sqrt((x[d == 1].var(ddof=1) + x[d == 0].var(ddof=1)) / 2)
    if w is None:
        m1, m0 = x[d == 1].mean(), x[d == 0].mean()
    else:
        w = np.asarray(w, float)
        m1 = np.average(x[d == 1], weights=w[d == 1]); m0 = np.average(x[d == 0], weights=w[d == 0])
    return 100 * (m1 - m0) / s, m1, m0

def wvar(x, w):
    m = np.average(x, weights=w); return np.average((x - m) ** 2, weights=w)

def rosenbaum_bounds(diff, gammas):
    """Cận trên của p-value (một phía, giả thuyết H0: không có tác động, H1: tác động dương)
    cho thống kê Wilcoxon signed-rank theo Rosenbaum (2002), xấp xỉ chuẩn."""
    dd = np.asarray(diff, float); dd = dd[dd != 0]
    n = len(dd); r = stats.rankdata(np.abs(dd)); T = r[dd > 0].sum()
    out = []
    for g in gammas:
        p = g / (1 + g)
        E = p * n * (n + 1) / 2
        V = p * (1 - p) * n * (n + 1) * (2 * n + 1) / 6
        z = (T - E) / np.sqrt(V)
        out.append((g, 1 - stats.norm.cdf(z)))
    return out

def stars(p):
    return '***' if p < 0.01 else ('**' if p < 0.05 else ('*' if p < 0.1 else ''))
