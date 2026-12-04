#!/usr/bin/env python3
"""Autoteste dos parsers do resumo.py e do IC do agregar.py, com excertos reais
das ferramentas (ensaio de 04/12/2026). Uso: python3 trafego/teste_resumo.py"""
import json
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import agregar  # noqa: E402
import resumo   # noqa: E402

FICHEIROS = {
    'voip_itgdec.txt': 'Average delay            =      0.010231 s\n'
                       'Average jitter           =      0.000081 s\n'
                       'Average bitrate          =     67.630042 Kbit/s\n'
                       'Packets dropped          =             0 (0.00 %)\n',
    'ping.txt': '75 packets transmitted, 75 received, 0% packet loss, time 14862ms\n'
                'rtt min/avg/max/mdev = 20.168/21.832/24.611/1.033 ms\n',
    'abuso_srv.txt': '[  1] 0.0000-15.0119 sec  1.52 MBytes   850 Kbits/sec   0.872 ms 63767/73732 (86%)\n',
    'bulk.json': json.dumps({'end': {'sum_sent': {'retransmits': 267},
                                     'sum_received': {'bits_per_second': 5879144.13}}}),
    'video.json': json.dumps({'end': {'sum': {'bits_per_second': 4e6, 'jitter_ms': 0.095,
                                              'lost_percent': 25}}}),
    'cpu_inicio.txt': 't 100\nvnf_tc 0\nvm 0 0 0 0 0 0 0\n',
    'cpu_fim.txt': 't 110\nvnf_tc 2000000\nvm 10 0 10 70 0 0 10\n',
}

with tempfile.TemporaryDirectory() as tmp:
    d = Path(tmp) / 'misto_comqos-r1_20261204-121057'
    d.mkdir()
    for nome, txt in FICHEIROS.items():
        (d / nome).write_text(txt)
    r = {l['fluxo']: l for l in resumo.resumir(d)}

assert r['voip']['atraso_ms'] == 10.231 and r['voip']['jitter_ms'] == 0.081, r['voip']   # segundos -> ms
assert r['voip']['perdas_pct'] == 0.0 and r['voip']['debito_mbps'] == 0.068, r['voip']
assert r['ping']['rtt_medio_ms'] == 21.832 and r['ping']['rtt_max_ms'] == 24.611, r['ping']
assert r['abuso']['debito_mbps'] == 0.85 and r['abuso']['perdas_pct'] == 86.0, r['abuso']   # Kbits -> Mbit/s
assert r['dados']['debito_mbps'] == 5.879 and r['dados']['retransmissoes'] == 267, r['dados']
assert r['video']['debito_mbps'] == 3.0, r['video']               # UDP: enviado x (1 - perdas)
assert r['cpu_vnf_tc']['cpu_pct'] == 20.0, r['cpu_vnf_tc']        # 2 s de CPU em 10 s
assert r['cpu_vm']['cpu_pct'] == 30.0 and r['cpu_vm_softirq']['cpu_pct'] == 10.0

assert agregar.chave('carga10_carga-comqos-r3_20261204-150000') == ('carga10', 'carga-comqos')

# n = 2, atrasos 1 e 3: média 2, desvio sqrt(2), IC = t(1 g.l.) * sqrt(2) / sqrt(2) = 12.706
with tempfile.TemporaryDirectory() as tmp:
    todos, saida = Path(tmp) / 'todos.csv', Path(tmp) / 'agregado.csv'
    todos.write_text('execucao,fluxo,atraso_ms\n'
                     'misto_comqos-r1_20261204-121057,voip,1\n'
                     'misto_comqos-r2_20261204-122000,voip,3\n')
    sys.argv = ['agregar.py', '--saida', str(saida), str(todos)]
    agregar.main()
    linha = saida.read_text().splitlines()[1].split(',')
assert linha == ['misto', 'comqos', 'voip', 'atraso_ms', '2', '2.0', '1.4142', '12.706'], linha
print('teste_resumo: OK')
