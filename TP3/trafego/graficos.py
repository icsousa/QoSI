#!/usr/bin/env python3
"""
Gera os gráficos do relatório a partir de resultados/agregado_*.csv (média e
IC a 95 %) e, para as falhas, das séries de 1 s de cada execução.

Uso: python3 trafego/graficos.py [resultados]      -> resultados/graficos/*.png
Precisa do matplotlib (sudo apt-get install python3-matplotlib).
Cada gráfico só é gerado se houver dados para ele.

  comparacao_e0_e4.png       sem QoS vs. com QoS vs. sem firewall, por mistura
  carga_latencia.png         atraso/jitter/perdas do VoIP e RTT em função da carga
  e5_agendamento.png         pesos e prioridades do HTB vs. PRIO
  e6_policiamento.png        EF abusivo: HTB/PRIO com e sem policiamento
  custo_cadeia.png           atraso acrescentado por cada VNF (sem carga)
  custo_classificador.png    nft vs. Scapy em função dos pacotes/s
  cpu_vnfs.png               CPU por contentor e softirq da VM (mistura misto)
  falha_<tipo>.png           série temporal durante uma falha
"""
import csv
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt  # noqa: E402
from matplotlib.ticker import NullFormatter, NullLocator  # noqa: E402

# Paleta categórica de referência (primeiros 3 tons validados para daltonismo)
AZUL, LARANJA, AQUA = '#257de0', '#f47230', '#00b894'
TEXTO, TEXTO2, GRELHA = '#191919', '#666666', '#e6e6e6'
COR_ESTADO = {'semqos': LARANJA, 'comqos': AZUL, 'semfw': AQUA}
NOME_ESTADO = {'semqos': 'sem QoS', 'comqos': 'com QoS', 'semfw': 'com QoS, sem firewall'}

plt.rcParams.update({
    'font.size': 9, 'axes.titlesize': 9.5, 'axes.labelsize': 9,
    'axes.edgecolor': TEXTO2, 'axes.labelcolor': TEXTO, 'text.color': TEXTO,
    'xtick.color': TEXTO2, 'ytick.color': TEXTO2,
    'axes.spines.top': False, 'axes.spines.right': False,
    'axes.grid': True, 'axes.grid.axis': 'y', 'grid.color': GRELHA, 'grid.linewidth': 0.8,
    'axes.axisbelow': True, 'legend.frameon': False, 'savefig.dpi': 200,
    'savefig.bbox': 'tight',
})


# ----------------------------------------------------------------- dados
# Configurações que já foram medidas noutro passo, nas mesmas condições, e não se
# repetem: a E5 "HTB 5/2, prio 1/2" é o HTB por omissão, ou seja, o misto com QoS.
EQUIVALENTES = {('misto', 'e5-htb-v5b2'): ('misto', 'comqos')}


def carregar(res: Path):
    """{(mistura, etiqueta, fluxo, metrica): (media, ic95, n)} de todos os agregados."""
    d = {}
    for f in sorted(res.glob('agregado_*.csv')):
        for l in csv.DictReader(open(f)):
            d[(l['mistura'], l['etiqueta'], l['fluxo'], l['metrica'])] = (
                float(l['media']), float(l['ic95']), int(l['n']))
    for (mix, tag), origem in EQUIVALENTES.items():
        for (m, t, fl, met), v in list(d.items()):
            if (m, t) == origem:
                d.setdefault((mix, tag, fl, met), v)
    return d


def valor(d, mix, tag, fluxo, met):
    return d.get((mix, tag, fluxo, met))


def guardar(fig, saida, nome):
    p = saida / nome
    fig.savefig(p)
    plt.close(fig)
    print(f'  {p}')


def barras_agrupadas(ax, d, grupos, series, fluxo, met, titulo, cores, nomes):
    """grupos no eixo x (misturas), uma barra por série (etiqueta)."""
    n = len(series)
    larg = 0.8 / n
    algum = False
    for j, s in enumerate(series):
        xs, ys, es = [], [], []
        for i, g in enumerate(grupos):
            v = valor(d, g, s, fluxo, met)
            if v:
                xs.append(i - 0.4 + larg * (j + 0.5)); ys.append(v[0]); es.append(v[1])
        if xs:
            algum = True
            ax.bar(xs, ys, larg * 0.92, yerr=es, color=cores[s], label=nomes[s],
                   error_kw=dict(ecolor=TEXTO2, elinewidth=0.8, capsize=2))
    ax.set_xticks(range(len(grupos)), grupos)
    ax.set_xlim(-0.5, len(grupos) - 0.5)
    ax.set_title(titulo)
    ax.grid(axis='x', visible=False)
    return algum


def barras_simples(ax, d, mix, tags, fluxo, met, titulo, rotulos=None, cor=AZUL):
    xs, ys, es = [], [], []
    for i, t in enumerate(tags):
        v = valor(d, mix, t, fluxo, met)
        if v:
            xs.append(i); ys.append(v[0]); es.append(v[1])
    ax.bar(xs, ys, 0.6, yerr=es, color=cor,
           error_kw=dict(ecolor=TEXTO2, elinewidth=0.8, capsize=2))
    ax.set_xticks(range(len(tags)), rotulos or tags, rotation=30, ha='right')
    ax.set_xlim(-0.5, len(tags) - 0.5)
    ax.set_title(titulo)
    ax.grid(axis='x', visible=False)
    return bool(xs)


# ----------------------------------------------------------------- E0–E4
PAINEIS_E0_E4 = [
    ('voip', 'atraso_ms', 'VoIP: atraso num sentido (ms)'),
    ('voip', 'jitter_ms', 'VoIP: jitter (ms)'),
    ('voip', 'perdas_pct', 'VoIP: perdas (%)'),
    ('ping', 'rtt_medio_ms', 'Ping (BE): RTT médio (ms)'),
    ('video', 'debito_mbps', 'Vídeo: débito recebido (Mbit/s)'),
    ('video', 'perdas_pct', 'Vídeo: perdas (%)'),
    ('dados', 'debito_mbps', 'Dados (TCP): débito (Mbit/s)'),
    ('intruso', 'debito_mbps', 'Intruso: débito que chega (Mbit/s)'),
]


def comparacao(d, saida):
    mixes = ['base', 'misto', 'ataque', 'degradado']
    estados = [e for e in ('semqos', 'comqos', 'semfw') if any(k[1] == e for k in d)]
    if not estados:
        return
    fig, axs = plt.subplots(2, 4, figsize=(13, 5.6))
    for ax, (fl, met, tit) in zip(axs.flat, PAINEIS_E0_E4):
        barras_agrupadas(ax, d, mixes, estados, fl, met, tit, COR_ESTADO, NOME_ESTADO)
    h, l = axs.flat[0].get_legend_handles_labels()
    fig.legend(h, l, loc='upper center', ncol=len(estados), bbox_to_anchor=(0.5, 1.03))
    fig.tight_layout()
    guardar(fig, saida, 'comparacao_e0_e4.png')


# ----------------------------------------------------------------- carga
def num(mix, pref):
    m = re.fullmatch(pref + r'([\d.]+)', mix)
    return float(m.group(1)) if m else None


def linhas_vs_x(ax, d, pref, tags, fluxo, met, titulo, cores, nomes, xlabel):
    algum = False
    for t in tags:
        pts = sorted((num(k[0], pref), *d[k][:2]) for k in d
                     if k[1] == t and k[2] == fluxo and k[3] == met and num(k[0], pref) is not None)
        if not pts:
            continue
        algum = True
        x, y, e = zip(*pts)
        ax.errorbar(x, y, yerr=e, color=cores[t], label=nomes[t], lw=2, marker='o', ms=4,
                    capsize=2, elinewidth=0.8, ecolor=TEXTO2)
    ax.set_title(titulo)
    ax.set_xlabel(xlabel)
    return algum


def carga(d, saida):
    tags = ['carga-semqos', 'carga-comqos']
    if not any(k[1] in tags for k in d):
        return
    cores = {'carga-semqos': LARANJA, 'carga-comqos': AZUL}
    nomes = {'carga-semqos': 'sem QoS', 'carga-comqos': 'com QoS'}
    paineis = [('voip', 'atraso_ms', 'VoIP: atraso num sentido (ms)'),
               ('voip', 'jitter_ms', 'VoIP: jitter (ms)'),
               ('voip', 'perdas_pct', 'VoIP: perdas (%)'),
               ('ping', 'rtt_medio_ms', 'Ping (BE): RTT médio (ms)')]
    fig, axs = plt.subplots(1, 4, figsize=(13, 3.2))
    for ax, (fl, met, tit) in zip(axs, paineis):
        linhas_vs_x(ax, d, 'carga', tags, fl, met, tit, cores, nomes,
                    'carga UDP best effort (Mbit/s)')
        ax.axvline(9.5, color=TEXTO2, lw=0.8, ls='--')
    axs[0].text(9.7, 0.3, 'capacidade\n9,5 Mbit/s', transform=axs[0].get_xaxis_transform(),
                fontsize=7.5, color=TEXTO2, va='center')
    h, l = axs[0].get_legend_handles_labels()
    fig.legend(h, l, loc='upper center', ncol=2, bbox_to_anchor=(0.5, 1.08))
    fig.tight_layout()
    guardar(fig, saida, 'carga_latencia.png')


# ----------------------------------------------------------------- E5 / E6
def e5(d, saida):
    tags = ['e5-htb-v5b2', 'e5-htb-v5b2-iguais', 'e5-htb-v3b5-iguais', 'e5-htb-v2b6-iguais', 'e5-prio']
    rot = ['HTB 5/2\nprio 1/2', 'HTB 5/2\niguais', 'HTB 3/5\niguais', 'HTB 2/6\niguais', 'PRIO']
    if not any(k[1] in tags for k in d):
        return
    paineis = [('video', 'debito_mbps', 'Vídeo: débito (Mbit/s)'),
               ('video', 'perdas_pct', 'Vídeo: perdas (%)'),
               ('dados', 'debito_mbps', 'Dados (TCP): débito (Mbit/s)'),
               ('voip', 'atraso_ms', 'VoIP: atraso (ms)'),
               ('voip', 'jitter_ms', 'VoIP: jitter (ms)'),
               ('ping', 'rtt_medio_ms', 'Ping (BE): RTT médio (ms)')]
    fig, axs = plt.subplots(2, 3, figsize=(12, 6))
    for ax, (fl, met, tit) in zip(axs.flat, paineis):
        barras_simples(ax, d, 'misto', tags, fl, met, tit, rot)
        ax.tick_params(axis='x', rotation=0)
    fig.suptitle('E5 — agendamento: taxas garantidas vídeo/BE (Mbit/s); "prio 1/2": o vídeo leva o excedente\n'
                 'antes do BE; "iguais": o excedente reparte-se pelas taxas; PRIO: prioridade estrita', y=1.03)
    fig.tight_layout()
    guardar(fig, saida, 'e5_agendamento.png')


def e6(d, saida):
    tags = ['e6-htb-compol', 'e6-htb-sempol', 'e6-prio-compol', 'e6-prio-sempol']
    rot = ['HTB\ncom pol.', 'HTB\nsem pol.', 'PRIO\ncom pol.', 'PRIO\nsem pol.']
    if not any(k[1] in tags for k in d):
        return
    paineis = [('voip', 'perdas_pct', 'VoIP legítimo: perdas (%)'),
               ('voip', 'atraso_ms', 'VoIP legítimo: atraso (ms)'),
               ('abuso', 'debito_mbps', 'Fluxo EF abusivo: débito que chega (Mbit/s)'),
               ('video', 'debito_mbps', 'Vídeo: débito (Mbit/s)'),
               ('dados', 'debito_mbps', 'Dados (TCP): débito (Mbit/s)'),
               ('ping', 'rtt_medio_ms', 'Ping (BE): RTT médio (ms)')]
    fig, axs = plt.subplots(2, 3, figsize=(12, 6))
    for ax, (fl, met, tit) in zip(axs.flat, paineis):
        barras_simples(ax, d, 'abuso', tags, fl, met, tit, rot)
        ax.tick_params(axis='x', rotation=0)
    fig.suptitle('E6 — fluxo EF abusivo de 6 Mbit/s: com e sem policiamento (pol.: token bucket de 1 Mbit/s no EF)', y=1.01)
    fig.tight_layout()
    guardar(fig, saida, 'e6_policiamento.png')


# ----------------------------------------------------------------- custo
def custo(d, saida):
    tags = ['custo-nenhuma', 'custo-fw', 'custo-fwcls', 'custo-fwcls-scapy', 'custo-fwclstc']
    rot = ['só encaminham', '+ fw', '+ fw + cls (nft)', '+ fw + cls (Scapy)', '+ fw + cls + tc']
    if valor(d, 'base', 'custo-nenhuma', 'voip', 'atraso_ms'):
        fig, axs = plt.subplots(1, 2, figsize=(10, 3.4))
        for ax, (fl, met, tit) in zip(axs, [('voip', 'atraso_ms', 'VoIP: atraso num sentido acrescentado (µs)'),
                                            ('ping', 'rtt_medio_ms', 'Ping: RTT acrescentado (µs)')]):
            ref = valor(d, 'base', 'custo-nenhuma', fl, met)
            xs, ys, es = [], [], []
            for i, t in enumerate(tags):
                v = valor(d, 'base', t, fl, met)
                if v and ref:
                    # diferença de duas médias: as incertezas somam-se em quadratura
                    ic = v[1] if t == 'custo-nenhuma' else (v[1] ** 2 + ref[1] ** 2) ** 0.5
                    xs.append(i); ys.append((v[0] - ref[0]) * 1000); es.append(ic * 1000)
            ax.bar(xs, ys, 0.6, yerr=es, color=AZUL,
                   error_kw=dict(ecolor=TEXTO2, elinewidth=0.8, capsize=2))
            ax.axhline(0, color=TEXTO2, lw=0.8)
            ax.set_xticks(range(len(tags)), rot, rotation=25, ha='right')
            ax.set_title(tit)
            ax.grid(axis='x', visible=False)
        fig.suptitle('Custo da cadeia sem carga (diferença face às VNFs só a encaminhar; barras: IC 95 %)', y=1.02)
        fig.tight_layout()
        guardar(fig, saida, 'custo_cadeia.png')

    tags = ['custo-nft', 'custo-scapy']
    if any(k[1] in tags for k in d):
        cores = {'custo-nft': AZUL, 'custo-scapy': LARANJA}
        nomes = {'custo-nft': 'nftables', 'custo-scapy': 'Scapy + NFQUEUE'}
        paineis = [('voip', 'atraso_ms', 'Atraso num sentido (ms)'),
                   ('voip', 'perdas_pct', 'Perdas (%)'),
                   ('cpu_vnf_cls', 'cpu_pct', 'CPU do contentor vnf_cls (% de 1 núcleo)'),
                   ('cpu_vm_softirq', 'cpu_pct', 'Softirq da VM (% do total)')]
        fig, axs = plt.subplots(1, 4, figsize=(13, 3.2))
        for ax, (fl, met, tit) in zip(axs, paineis):
            linhas_vs_x(ax, d, 'pps', tags, fl, met, tit, cores, nomes, 'pacotes/s na gama VoIP (64 B)')
            ax.set_xscale('log')
            pps = sorted({num(k[0], 'pps') for k in d if k[1] in tags})
            ax.xaxis.set_minor_locator(NullLocator()); ax.xaxis.set_minor_formatter(NullFormatter())
            ax.set_xticks(pps, [f'{p:g}' for p in pps], rotation=45)
        h, l = axs[0].get_legend_handles_labels()
        fig.legend(h, l, loc='upper center', ncol=2, bbox_to_anchor=(0.5, 1.08))
        fig.tight_layout()
        guardar(fig, saida, 'custo_classificador.png')


def cpu(d, saida):
    contentores = ['cpu_vnf_fw', 'cpu_vnf_cls', 'cpu_vnf_tc', 'cpu_r1', 'cpu_r2', 'cpu_vm_softirq']
    rot = ['vnf_fw', 'vnf_cls', 'vnf_tc', 'r1', 'r2', 'softirq\nda VM']
    estados = [e for e in ('semqos', 'comqos') if valor(d, 'misto', e, 'cpu_vnf_fw', 'cpu_pct')]
    if not estados:
        return
    fig, ax = plt.subplots(figsize=(7, 3.2))
    larg = 0.8 / len(estados)
    for j, e in enumerate(estados):
        xs, ys, es = [], [], []
        for i, c in enumerate(contentores):
            v = valor(d, 'misto', e, c, 'cpu_pct')
            if v:
                xs.append(i - 0.4 + larg * (j + 0.5)); ys.append(v[0]); es.append(v[1])
        ax.bar(xs, ys, larg * 0.92, yerr=es, color=COR_ESTADO[e], label=NOME_ESTADO[e],
               error_kw=dict(ecolor=TEXTO2, elinewidth=0.8, capsize=2))
    ax.set_xticks(range(len(contentores)), rot)
    ax.set_ylabel('% de CPU')
    ax.set_title('CPU na mistura "misto" (contentores: % de 1 núcleo; softirq: % da VM)')
    ax.grid(axis='x', visible=False)
    ax.legend()
    guardar(fig, saida, 'cpu_vnfs.png')


# ----------------------------------------------------------------- falhas (séries temporais)
def dat(path):
    """Ficheiro .dat do ITGDec: 1.ª coluna tempo, última o agregado."""
    pts = []
    try:
        for l in path.read_text().splitlines():
            try:
                v = [float(x) for x in l.split()]
            except ValueError:
                continue
            if len(v) >= 2:
                pts.append((v[0], v[-1]))
    except OSError:
        return [], []
    if not pts:
        return [], []
    t0 = pts[0][0]
    return [t - t0 for t, _ in pts], [v for _, v in pts]


RE_INTERVALO = re.compile(r'^\[\s*\d+\]\s+([\d.]+)-([\d.]+)\s+sec\s+[\d.]+ \w?Bytes\s+([\d.]+) (\w?)bits/sec')
MULT = {'': 1e-6, 'K': 1e-3, 'M': 1.0, 'G': 1e3}


def iperf_intervalos(path, servidor=False, desvio=0.0):
    """Débito por intervalo (Mbit/s). Com servidor=True usa o que o servidor
    recebeu (--get-server-output): JSON no iperf3 recente, texto no 3.9."""
    try:
        d = json.loads(path.read_text())
    except (OSError, ValueError):
        return [], []
    if servidor and isinstance(d.get('server_output_json'), dict):
        d = d['server_output_json']
    elif servidor and d.get('server_output_text'):
        t, v = [], []
        for l in d['server_output_text'].splitlines():
            m = RE_INTERVALO.match(l)
            if m and 'receiver' not in l and 'sender' not in l:
                ini, fim = float(m.group(1)), float(m.group(2))
                if fim - ini <= 1.5:          # intervalos de 1 s, não o total
                    t.append(ini + desvio); v.append(float(m.group(3)) * MULT[m.group(4)])
        return t, v
    t, v = [], []
    for it in d.get('intervals', []):
        s = it['sum']
        t.append(s['start'] + desvio)
        v.append(s['bits_per_second'] / 1e6)
    return t, v


def falhas(res, saida):
    for tipo, descr in (('marcador', 'morte do marcador Scapy na vnf_cls'),
                        ('ligacao', 'perda total na ligação vnf_cls → vnf_tc')):
        pastas = sorted(res.glob(f'misto_falha-{tipo}-r1_*'))
        if not pastas:
            continue
        p = pastas[-1]
        meta = dict(l.split('=', 1) for l in (p / 'falha.txt').read_text().split()
                    if '=' in l) if (p / 'falha.txt').exists() else {}
        ini, fim = float(meta.get('inicio_rel', 'nan')), float(meta.get('fim_rel', 'nan'))
        fig, axs = plt.subplots(3, 1, figsize=(9, 7), sharex=True)
        tb_, vb_ = dat(p / 'voip_debito.dat')
        sem_pacotes = {round(t) for t, v in zip(tb_, vb_) if v == 0}
        t, v = dat(p / 'voip_atraso.dat')
        # segundos sem pacotes recebidos: o ITGDec escreve 0, que não é um atraso
        v = [float('nan') if round(ti) in sem_pacotes else x * 1000 for ti, x in zip(t, v)]
        axs[0].plot(t, v, color=AZUL, lw=2, marker='o', ms=3)
        axs[0].set_ylabel('ms'); axs[0].set_title('VoIP: atraso num sentido (média por segundo; sem ponto = nenhum pacote chegou)')
        axs[1].plot(tb_, vb_, color=AZUL, lw=2)
        axs[1].set_ylabel('kbit/s'); axs[1].set_title('VoIP: débito recebido por segundo')
        axs[1].set_ylim(bottom=0)
        tv, vv = iperf_intervalos(p / 'video.json', servidor=True)
        tb, vb = iperf_intervalos(p / 'bulk.json', desvio=-3.0)   # os dados arrancam 3 s antes
        axs[2].plot(tv, vv, color=AZUL, lw=2, label='vídeo (AF41, recebido)')
        axs[2].plot(tb, vb, color=LARANJA, lw=2, label='dados (TCP, BE)')
        axs[2].set_ylabel('Mbit/s'); axs[2].set_title('Débito por segundo')
        axs[2].set_xlabel('tempo desde o arranque do VoIP (s)')
        axs[2].legend(loc='upper right')
        axs[2].set_ylim(bottom=0)
        for ax in axs:
            if ini == ini:   # não é NaN
                ax.axvspan(ini, fim, color=GRELHA, alpha=0.9, lw=0, zorder=0)
            ax.grid(axis='x', visible=False)
        if ini == ini:
            axs[0].text(ini + 0.3, 0.95, 'falha', color=TEXTO2, fontsize=8, va='top',
                        transform=axs[0].get_xaxis_transform())
        fig.suptitle(f'Falha: {descr} ({p.name})', y=1.0)
        fig.tight_layout()
        guardar(fig, saida, f'falha_{tipo}.png')


def main():
    res = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / 'resultados')
    saida = res / 'graficos'
    saida.mkdir(parents=True, exist_ok=True)
    d = carregar(res)
    print(f'>> {len(d)} valores agregados lidos de {res}')
    for f in (comparacao, carga, e5, e6, custo, cpu):
        f(d, saida)
    falhas(res, saida)


if __name__ == '__main__':
    main()
