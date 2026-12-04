# TP3 QoSI — Mecanismos de QoS com VNFs

Topologia tipo ISP em Containernet com uma cadeia de VNFs em Docker:
`vnf_fw` (controlo de acesso) → `vnf_cls` (classificação DSCP) → `vnf_tc` (policiamento e agendamento), e `vnf_mon` (monitorização) na rede de gestão.

## Requisitos

- VM Ubuntu 22.04 Server, 4 GB RAM, 2+ vCPU, 25 GB de disco
  - **PC / Mac Intel:** imagem amd64 (VirtualBox)
  - **Mac Apple Silicon (M1–M5):** imagem **arm64** ("Ubuntu Server for ARM"), em VirtualBox 7.1+ ou UTM. A imagem amd64 não arranca.
- Docker e [Containernet](https://github.com/containernet/containernet), instalados pelo `instalar_vm.sh`

## Instalação (uma vez, dentro da VM)

```bash
git clone https://github.com/icsousa/QoSI.git && cd QoSI/TP3
./instalar_vm.sh          # Containernet em ~/containernet (venv) + imagens qosi/base e qosi/mon
```

Numa VM onde a instalação já foi feita, depois de um `git pull` basta reconstruir as imagens:

```bash
sudo apt-get install -y python3-matplotlib    # para os gráficos (trafego/graficos.py)
sudo docker build -t qosi/base:latest docker/
sudo docker build -t qosi/mon:latest -f docker/Dockerfile.mon docker/
sudo modprobe nfnetlink_queue      # só se ainda não estiver em /etc/modules-load.d
```

## Arranque

O Containernet está num venv e o Mininet precisa de root, por isso usa-se `sudo -E env PATH=$PATH`:

```bash
source ~/containernet/venv/bin/activate
sudo -E env PATH=$PATH python3 topologia.py --check   # cria, testa ping e sai
sudo -E env PATH=$PATH python3 topologia.py           # cria e abre a CLI do Mininet
```

Se uma execução for interrompida e deixar contentores ou interfaces para trás: `sudo -E env PATH=$PATH mn -c` e `sudo docker rm -f $(sudo docker ps -aq --filter name=mn.)`.

## Cadeia de VNFs (fase 2)

Noutro terminal, com a topologia a correr. Cada VNF tem `vnfs/<vnf>/start.sh` e `stop.sh`, que correm dentro do contentor; o `cadeia.sh` orquestra-as pela ordem da cadeia.

```bash
sudo ./vnfs/cadeia.sh up                  # fw -> cls -> tc + mon (com QoS)
sudo ./vnfs/cadeia.sh down                # volta a "sem QoS" (só encaminham)
sudo ./vnfs/cadeia.sh down fw             # tudo menos a firewall (E4 "sem firewall")
sudo ./vnfs/cadeia.sh estado              # regras, classes tc, sondas e alvos do Prometheus

sudo CLS_MODO=scapy ./vnfs/cadeia.sh up cls          # classificação com Scapy + NFQUEUE
sudo TC_MODO=prio ./vnfs/cadeia.sh up tc             # PRIO estrito em vez de HTB (E5)
sudo VIDEO_RATE=3 BE_RATE=5 VIDEO_PRIO=1 BE_PRIO=1 ./vnfs/cadeia.sh up tc   # outros pesos HTB (E5)
sudo EF_POLICE=0 ./vnfs/cadeia.sh up tc              # sem policiamento do EF (E6)
```

| VNF | Ficheiros | O que faz |
| --- | --- | --- |
| `vnf_fw` | `vnfs/fw/regras.nft` | Lista branca com estado (nftables, `policy drop`): IP de origem + destino + porta por fluxo, ping só dos 3 clientes legítimos, respostas por conntrack. Cadeia `input` que protege a própria VNF (da LAN só aceita o ping dos clientes legítimos ao gateway). Um contador por regra (`voip`, `video`, `dados`, `ping`, `respostas`, `bloqueado`, `acesso_vnf`). |
| `vnf_cls` | `vnfs/cls/regras.nft`, `regras_scapy.nft`, `marcador.py` | Marca DSCP no sentido cliente → servidor. Modo `nft`: UDP 10000–10099 < 300 B → EF, UDP 5004 → AF41, resto → BE (apaga marcas do cliente). Modo `scapy`: a gama VoIP passa pela NFQUEUE e só é EF se tiver cabeçalho RTP v2 ou perfil de voz (pacotes < 300 B com intervalo médio de 10–60 ms). |
| `vnf_tc` | `vnfs/tc/start.sh` | Policiamento: token bucket de 1 Mbit/s (rajada 10 kB) só no EF, à entrada (`tc-in`). Agendamento à saída (`tc-out`), limitado a 9,5 Mbit/s: HTB com EF 1:10 (prio 0), AF41 1:20 (5 Mbit/s garantidos, teto 9), BE 1:30 (2 garantidos, teto 9,5, fq_codel). Alternativa PRIO de 3 bandas. Taxas, prioridades e policiamento configuráveis por variáveis de ambiente. |
| `vnf_mon` | `vnfs/mon/` | Prometheus (recolha a cada 1 s) e Grafana com o dashboard "QoSI TP3" já provisionado. As sondas são o `vnfs/exporter.py`, que corre em cada VNF e nos routers r1 e r2 e serve `/metrics` na rede de gestão: CPU do contentor, interfaces, contadores nftables, classes e qdiscs tc (incluindo o netem do núcleo), policiamento e marcador Scapy. |

Grafana em `http://<VM>:3000` (sem login) e Prometheus em `http://<VM>:9090`. A partir do Mac/PC, com a VM em NAT e SSH na porta 2222:

```bash
ssh -p 2222 -L 3000:localhost:3000 -L 9090:localhost:9090 <utilizador>@localhost
# e abrir http://localhost:3000
```

### Testes isolados de cada VNF

```bash
sudo ./vnfs/testar.sh fw          # ou cls, cls-scapy, tc, mon, todas
```

Cada teste desliga a cadeia, ativa só a VNF em teste, gera tráfego controlado e verifica o resultado (27 verificações no total). O registo fica em `resultados/testes/`.

Os parsers dos resultados (`trafego/resumo.py`) e o intervalo de confiança (`trafego/agregar.py`) têm um autoteste com saídas reais das ferramentas: `python3 trafego/teste_resumo.py`.

As pastas em `resultados/` são criadas como root. O `experiencias.sh` devolve-as ao utilizador no fim; as de execuções soltas do `run_cenario.sh` têm de ser apagadas ou processadas com `sudo`.

## Experiências (fases 3 e 4)

Tudo de uma vez, com a topologia a correr (≈ 2 h 15; põe a cadeia no estado certo antes de cada experiência):

```bash
sudo ./trafego/experiencias.sh tudo
sudo ./trafego/experiencias.sh e6 graficos             # ou só alguns passos
sudo REPS=1 DUR=15 REPS_C=1 DUR_C=10 DUR_V=10 ./trafego/experiencias.sh tudo   # ensaio rápido (≈ 30 min)
```

| Passo | Experiência | Resultado |
| --- | --- | --- |
| `campanhas` | E0–E4: as 4 misturas sem QoS e com QoS, e o ataque sem firewall (5 × 60 s) | `agregado_semqos.csv`, `agregado_comqos.csv`, `agregado_semfw.csv` |
| `e5` | HTB com taxas vídeo/BE 5/2, 3/5 e 2/6, com prioridades diferentes ou iguais, e PRIO estrito (3 × 60 s; o HTB por omissão vem do `misto` com QoS) | `agregado_e5.csv` |
| `carga` | VoIP + ping com UDP best effort de 2 a 13 Mbit/s, sem e com QoS, latência em função da carga (3 × 20 s por ponto) | `agregado_carga.csv` |
| `e6` | `h_voip` envia 6 Mbit/s marcados EF; HTB e PRIO, com e sem policiamento (3 × 30 s) | `agregado_e6.csv` |
| `falha` | a meio da mistura `misto` (3 × 30 s): morte do marcador Scapy (7 s) e perda total na ligação cls→tc (5 s) | `agregado_falha.csv` + séries de 1 s |
| `custo` | atraso acrescentado por cada VNF sem carga; classificador nft vs. Scapy de 1000 a 8000 pacotes/s (3 × 20 s por ponto) | `agregado_custo.csv` |
| `graficos` | gera os PNG para o relatório | `resultados/graficos/` |

O `experiencias.sh` devolve no fim a pasta `resultados/` ao utilizador que chamou o `sudo`. Uma execução já concluída é saltada, por isso um passo interrompido retoma onde ficou (as execuções a meio vão para `resultados/incompletas/`). Para repetir um passo de raiz, apagar as pastas antigas desse passo (p. ex. `rm -rf resultados/*_e5-*`) ou usar `REFAZER=1`. Durações e repetições ajustam-se com `REPS`, `DUR`, `REPS_C`, `DUR_C` e `DUR_V` (ver o cabeçalho do script).

### Cenários isolados

```bash
sudo ./vnfs/cadeia.sh down
sudo ./trafego/run_cenario.sh base   semqos       # E0
sudo ./trafego/run_cenario.sh misto  semqos       # E1
sudo ./vnfs/cadeia.sh up
sudo ./trafego/run_cenario.sh misto  comqos       # E2
sudo ./trafego/run_cenario.sh degradado comqos    # E3
sudo ./trafego/run_cenario.sh ataque comqos       # E4 com firewall
sudo ./trafego/campanha.sh comqos 5               # todas as misturas, 5 repetições
sudo CARGA=12 ./trafego/run_cenario.sh carga comqos 30      # VoIP com 12 Mbit/s de UDP BE
sudo ABUSO=6 ./trafego/run_cenario.sh abuso comqos          # EF abusivo
sudo PPS=4000 ./trafego/run_cenario.sh pps comqos 30        # 4000 pacotes/s na gama VoIP
sudo FALHA=ligacao ./trafego/run_cenario.sh misto comqos    # falha a meio (ou FALHA=marcador)
```

Cada execução cria `resultados/<mistura>_<etiqueta>_<data>/` com os JSON do iperf3, o log do D-ITG e as séries de 1 s do VoIP (`voip_*.dat`), `ping.txt`, os ficheiros do intruso e do fluxo abusivo, o CPU dos contentores e da VM (`cpu_inicio.txt`/`cpu_fim.txt`), `meta.txt` (estado das VNFs e do núcleo antes/depois) e `resumo.csv`. A `campanha.sh` junta tudo em `resultados/todos_<etiqueta>.csv` e calcula média, desvio-padrão e IC a 95 % em `resultados/agregado_<etiqueta>.csv` (`trafego/agregar.py`).

## Endereçamento

| Segmento | Rede | Nós |
| --- | --- | --- |
| LAN clientes | 10.0.1.0/24 | vnf_fw .1, h_voip .11, h_video .12, h_bulk .13, h_intruso .66 |
| fw → cls | 10.0.10.0/30 | fw-out .1, cls-in .2 |
| cls → tc | 10.0.11.0/30 | cls-out .1, tc-in .2 |
| tc → r1 (acesso, 10 Mbit/s) | 10.0.12.0/30 | tc-out .1, r1-in .2 |
| r1 → r2 (núcleo, 100 Mbit/s, 10 ms) | 10.0.20.0/30 | r1-core .1, r2-core .2 |
| LAN servidores | 10.0.2.0/24 | r2 .1, srv_voip .11, srv_video .12, srv_bulk .13 |
| Gestão | 10.0.100.0/24 | fw .2, cls .3, tc .4, r1 .5, r2 .6, mon .10 |

## Fluxos

| Fluxo | Porta | Ferramenta | Classe |
| --- | --- | --- | --- |
| VoIP | UDP 10000 (+ TCP 9000 sinalização D-ITG) | D-ITG G.711 (ou iperf3 64 kbit/s) | EF |
| Vídeo | UDP 5004 (+ TCP 5004 controlo) | iperf3 4 Mbit/s | AF41 |
| Dados | TCP 5201 | iperf3, 4 fluxos | BE |
| Carga variável | UDP 5201 | iperf3, 2–14 Mbit/s, 1400 B | BE |
| EF abusivo | UDP 10001 (do `h_voip`) | iperf (v2) 6 Mbit/s, 160 B | EF (policiado) |
| Intruso | UDP 5202, TCP 20–30 | iperf (v2) 20 Mbit/s + nmap | bloqueado |

## Notas

- Sem `cadeia.sh up`, as VNFs só encaminham: é o estado "sem QoS".
- A lista branca da `vnf_fw` filtra por IP de origem **e** porta. O `h_intruso` está na mesma LAN que os clientes legítimos, por isso só a porta não chega (com a porta 5201 passaria).
- O intruso usa o `iperf` versão 2: o `iperf3` abre primeiro uma ligação TCP de controlo que a firewall bloqueia, e nunca chegaria a enviar o UDP. O `nmap -sT` distingue porta `closed` (sem firewall) de `filtered` (descartada na `vnf_fw`).
- O D-ITG com `-h RTP` conta os 12 B do cabeçalho RTP no tamanho do pacote mas não escreve um cabeçalho RTP real (o payload começa pelo cabeçalho próprio do D-ITG). Por isso o modo `scapy` da `vnf_cls` também reconhece voz pelo perfil do fluxo.
- No modo `scapy`, o marcador acrescenta ≈ 1,3 ms ao VoIP e satura entre 6 000 e 7 000 pacotes/s (CPU a 95 %, VoIP com 221 ms e 2 % de perdas); o nftables não mostra limite até 8 000 pacotes/s. Serve para inspecionar a gama VoIP, não para marcar todo o tráfego.
- O teto da classe EF no HTB (1,5 Mbit/s) fica acima do policiamento (1 Mbit/s) porque o HTB conta o cabeçalho Ethernet e o `police` não; com o mesmo valor o EF era limitado duas vezes.
- O iproute2 5.15 do Ubuntu 22.04 não tem JSON para `tc class` e gera JSON inválido para `tc filter`; o exporter lê esses dois em texto.
- `ip_forward` e `rp_filter` são passados ao Docker na criação dos contentores (`sysctls`); dentro de um contentor não privilegiado `/proc/sys` é só de leitura. O `topologia.py` verifica-os no arranque.
- `tc-out` tem um `tbf` de 10 Mbit/s a emular a ligação; a `vnf_tc` substitui-o pelo HTB a 9,5 Mbit/s.
- O cenário `degradado` aplica o netem nos dois sentidos do núcleo (`r1-core` e `r2-core`) e repõe no fim os valores que lá estavam (os do `--core-delay`/`--core-bw`).
- Offloads (TSO/GSO/GRO) desligados nas interfaces de dados, incluindo as dos hosts, para o tc medir bem.
- O `topologia.py` repõe os IPs das ligações depois do `net.start()`, que põe o IP automático do Mininet (10.0.0.x/8) na primeira interface de cada nó.
- O CPU por contentor (cgroup) quase só mede trabalho em espaço de utilizador (o `marcador.py`, o exporter). O encaminhamento, o nftables e o tc correm no kernel, em softirq, e esse tempo é atribuído a quem estiver a correr no momento; por isso regista-se também o softirq da VM inteira.
- O policiamento do EF é por classe e não por fluxo: um fluxo EF abusivo gasta as mesmas fichas que o VoIP legítimo (ver a E6).
