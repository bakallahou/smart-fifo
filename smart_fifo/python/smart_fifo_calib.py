#!/usr/bin/env python3
# -*- coding: utf-8 -*-
'''
smart_fifo_calib.py - Calibrage des poids/seuils du neurone de la Smart-FIFO.
Le modele reproduit la logique de fifo_ai_engine.vhd.

Utilisation :
    python smart_fifo_calib.py              # trafic par defaut
    python smart_fifo_calib.py --short      # rafales courtes (plus exigeant)
    python smart_fifo_calib.py --fast       # 30 000 cycles seulement (test rapide)
    python smart_fifo_calib.py --plot       # affiche le graphique (matplotlib)
Parametres DE0-Nano : t_wr=10 ns (100 MHz), t_rd=28.571 ns (35 MHz).
'''
import argparse
import itertools
from dataclasses import dataclass
import numpy as np

WINDOW = 16  # cycles wr_clk par fenetre de mesure (identique au VHDL)
MAX_DUTY = 0.50  # une alerte active plus de 50 % du temps est inutile (anti-solution truquee)


@dataclass
class Traffic:
    depth: int = 32
    t_wr: float = 10.0
    t_rd: float = 17.0
    rd_phase: float = 3.0
    p_on: float = 0.90
    p_off: float = 0.10
    p_rd: float = 0.90
    burst_len: float = 120.0
    idle_len: float = 200.0


@dataclass
class AIParams:
    w_fill: int = 4
    w_wr: int = 2
    w_rd: int = 2
    bias: int = 0
    t_on: int = 56
    t_off: int = 44


def simulate_traffic(tr, n_cycles, seed=1):
    '''Simule la FIFO cycle par cycle wr_clk (rd_clk gere par evenements).'''
    rng = np.random.default_rng(seed)
    F = np.zeros(n_cycles, dtype=np.int32)
    VW = np.zeros(n_cycles, dtype=np.int32)
    VR = np.zeros(n_cycles, dtype=np.int32)
    FULL = np.zeros(n_cycles, dtype=bool)

    wr_total = rd_total = 0
    s1 = s2 = 0                   # synchroniseur 2 etages de rd_ptr vers wr_clk
    burst = False
    win_cnt = wr_cnt = rd_prev = vw_reg = vr_reg = 0
    t_wr, t_rd = 0.0, tr.rd_phase
    c = 0
    while c < n_cycles:
        if t_rd < t_wr:                       # front rd_clk
            if wr_total > rd_total and rng.random() < tr.p_rd:
                rd_total += 1
            t_rd += tr.t_rd
            continue
        fill_seen = wr_total - s2
        full = fill_seen >= tr.depth
        F[c] = 15 if full else (fill_seen * 16) // tr.depth
        VW[c], VR[c], FULL[c] = vw_reg, vr_reg, full
        fire = (rng.random() < (tr.p_on if burst else tr.p_off)) and not full
        total = wr_cnt + int(fire)
        if win_cnt == WINDOW - 1:
            vw_reg, wr_cnt = total, 0
            vr_reg, rd_prev = min(31, s2 - rd_prev), s2
        else:
            wr_cnt = total
        win_cnt = (win_cnt + 1) % WINDOW
        s2, s1 = s1, rd_total
        wr_total += int(fire)
        if burst:
            burst = not (rng.random() < 1.0 / tr.burst_len)
        else:
            burst = rng.random() < 1.0 / tr.idle_len
        t_wr += tr.t_wr
        c += 1
    return dict(F=F, VW=VW, VR=VR, FULL=FULL)


def run_ai(feat, p):
    '''Neurone + seuil a hysteresis (ai_warning registre : decalage 1 cycle).'''
    S = p.w_fill * feat['F'] + p.w_wr * feat['VW'] - p.w_rd * feat['VR'] + p.bias
    ev = np.where(S >= p.t_on, 1, np.where(S < p.t_off, 0, -1))
    idx = np.where(ev >= 0, np.arange(len(S)), -1)
    last = np.maximum.accumulate(idx)
    state = np.where(last >= 0, ev[np.maximum(last, 0)], 0)
    warn = np.zeros(len(S), dtype=bool)
    warn[1:] = state[:-1] == 1
    return S, warn


def rising(x):
    xi = np.concatenate(([0], x.astype(np.int8)))
    return np.flatnonzero(np.diff(xi) == 1)


def full_episodes(full, gap=64):
    '''Premier cycle de chaque episode de saturation (cycles full separes de
    moins de gap cycles = meme episode).'''
    idx = np.flatnonzero(full)
    if len(idx) == 0:
        return idx
    return idx[np.concatenate(([True], np.diff(idx) > gap))]


def metrics(warn, full, F, horizon=64, lead_min=8, near=14):
    fi, wi = full_episodes(full), rising(warn)
    m = dict(n_full=len(fi), n_warn=len(wi), duty=float(warn.mean()))
    if len(fi) == 0 or len(wi) == 0:
        m.update(recall=0.0, precision=0.0, precision_near=0.0, lead=0.0, lead_med=0.0)
        return m
    ok = (fi >= lead_min) & warn[np.maximum(fi - lead_min, 0)]
    k = np.searchsorted(wi, fi, side='right') - 1
    leads = (fi - wi[np.maximum(k, 0)])[ok]
    j = np.searchsorted(fi, wi, side='right')
    valid = j < len(fi)
    hit = np.zeros(len(wi), dtype=bool)
    hit[valid] = (fi[j[valid]] - wi[valid]) <= horizon
    close = np.array([F[t:t + horizon + 1].max() >= near for t in wi])
    m.update(recall=float(ok.mean()),
             precision=float(hit.mean()),
             precision_near=float((hit | close).mean()),
             lead=float(leads.mean()) if len(leads) else 0.0,
             lead_med=float(np.median(leads)) if len(leads) else 0.0)
    return m


def objective(m, alpha=0.6):
    return alpha * m['recall'] + (1 - alpha) * m['precision_near'] + 1e-4 * min(m['lead'], 50)


def grid_search(feat, alpha=0.6):
    ranking = []
    for w_f, w_w, w_r, gap in itertools.product(range(1, 7), range(0, 5), range(0, 5), (8, 12, 16)):
        if w_r > w_w:
            continue
        for t_on in range(16, 112, 4):
            p = AIParams(w_f, w_w, w_r, 0, t_on, t_on - gap)
            _, warn = run_ai(feat, p)
            m = metrics(warn, feat['FULL'], feat['F'])
            if m['duty'] > MAX_DUTY:
                continue
            ranking.append((objective(m, alpha), p, m))
    ranking.sort(key=lambda r: r[0], reverse=True)
    return ranking


def best_f_only(feat, alpha=0.6):
    '''Reference sans IA : seuil a hysteresis sur le remplissage F seul.'''
    best = None
    for t_on in range(2, 16):
        for gap in (1, 2, 3):
            if t_on - gap < 1:
                continue
            p = AIParams(1, 0, 0, 0, t_on, t_on - gap)
            _, warn = run_ai(feat, p)
            m = metrics(warn, feat['FULL'], feat['F'])
            if m['duty'] > MAX_DUTY:
                continue
            j = objective(m, alpha)
            if best is None or j > best[0]:
                best = (j, p, m)
    return best


def show(title, p, m):
    smin, smax = p.bias - 31 * p.w_rd, p.bias + 15 * p.w_fill + 16 * p.w_wr
    print('%-22s wF=%d wW=%d wR=%d b=%d T_ON=%d T_OFF=%d | S in [%d,%d]' % (
        title, p.w_fill, p.w_wr, p.w_rd, p.bias, p.t_on, p.t_off, smin, smax))
    print('    saturations=%d alertes=%d recall=%.3f precision=%.3f (quasi-sat. incluse %.3f)'
          ' avance moy/med=%.1f/%.1f duty=%.3f' % (
              m['n_full'], m['n_warn'], m['recall'], m['precision'], m['precision_near'],
              m['lead'], m['lead_med'], m['duty']))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--short', action='store_true', help='rafales courtes (trafic exigeant)')
    ap.add_argument('--fast', action='store_true', help='30 000 cycles (test rapide)')
    ap.add_argument('--plot', action='store_true', help='affiche le graphique')
    a = ap.parse_args()

    tr = Traffic(t_wr=10.0, t_rd=28.571, burst_len=60, idle_len=200)   # DE0-Nano : 100 MHz / 35 MHz
    if a.short:
        tr = Traffic(t_wr=10.0, t_rd=28.571, burst_len=20, idle_len=120,
                     p_on=1.0, p_off=0.1, p_rd=1.0)
    n = 30_000 if a.fast else 100_000
    train = simulate_traffic(tr, n, seed=1)
    test = simulate_traffic(tr, n, seed=2)
    print('Saturations (episodes fusionnes) : calibrage=%d validation=%d' % (
        len(full_episodes(train['FULL'])), len(full_episodes(test['FULL']))))

    default = AIParams()
    for name, feat in (('defaut/calibrage', train), ('defaut/validation', test)):
        _, warn = run_ai(feat, default)
        show(name, default, metrics(warn, feat['FULL'], feat['F']))

    print('Recherche de la meilleure configuration (peut prendre 1 a 2 minutes)...')
    ranking = grid_search(train)
    if not ranking:
        print('Aucune configuration ne respecte duty <= %.2f : trafic trop charge.' % MAX_DUTY)
        return
    for rank, (j, p, m) in enumerate(ranking[:5], 1):
        show('top %d (J=%.3f)' % (rank, j), p, m)
    best = ranking[0][1]
    _, warn = run_ai(test, best)
    show('meilleur/validation', best, metrics(warn, test['FULL'], test['F']))

    fo = best_f_only(train)
    if fo is not None:
        jf, pf, mf = fo
        show('seuil sur F seul', pf, mf)
        print('apport du neurone vs seuil F seul : J %.3f -> %.3f' % (jf, ranking[0][0]))

    print('\n-- A reporter dans de0nano_top.vhd (generic map de u_fifo) --')
    print('W_FILL => %d, W_WR => %d, W_RD => %d, BIAS => %d, T_ON => %d, T_OFF => %d' % (
        best.w_fill, best.w_wr, best.w_rd, best.bias, best.t_on, best.t_off))

    if a.plot:
        import matplotlib.pyplot as plt
        fi = full_episodes(train['FULL'])
        a0 = max(0, int(fi[0]) - 300) if len(fi) else 0
        b0 = a0 + 600
        S, warn = run_ai(train, best)
        x = np.arange(a0, b0)
        fig, ax = plt.subplots(3, 1, sharex=True, figsize=(9, 6))
        ax[0].plot(x, train['F'][a0:b0]); ax[0].set_ylabel('F (0..15)')
        ax[1].plot(x, S[a0:b0]); ax[1].axhline(best.t_on, ls='--'); ax[1].axhline(best.t_off, ls=':')
        ax[1].set_ylabel('score S')
        ax[2].step(x, warn[a0:b0], label='ai_warning'); ax[2].step(x, train['FULL'][a0:b0], label='full')
        ax[2].legend(); ax[2].set_xlabel('cycle wr_clk')
        plt.tight_layout(); plt.show()


if __name__ == '__main__':
    main()
