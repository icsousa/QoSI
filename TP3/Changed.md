# Changed — o que foi feito e o que falta

Atualizado a 04/12/2026. O relatório de progresso de 03/12 foi cancelado pelo professor: **só falta a entrega final, a 17/12** (relatório de 10 a 15 páginas, repositório e vídeo de 5 a 10 minutos).

O que está em "Fase 2" foi testado na VM (Ubuntu 22.04 arm64, Containernet) a 20/11. O que está em "Fase 3 e 4: scripts" foi escrito a 04/12 e **ainda não correu na VM**: começar pelo `testar.sh todas` e por um ensaio rápido (ver abaixo).

Os comandos estão no `README.md`.

---

## Antes de começar: atualizar a VM

Depois do `git pull` é preciso reconstruir as imagens Docker e instalar o matplotlib:

```bash
cd ~/QoSI/TP3 && git pull
sudo apt-get install -y python3-matplotlib
sudo docker build -t qosi/base:latest docker/
sudo docker build -t qosi/mon:latest -f docker/Dockerfile.mon docker/
sudo modprobe nfnetlink_queue
echo nfnetlink_queue | sudo tee /etc/modules-load.d/qosi.conf
```

Numa VM nova basta o `./instalar_vm.sh`, que já faz tudo isto. A topologia mudou (r1 e r2 estão agora na rede de gestão), por isso é preciso reiniciar o `topologia.py` se estiver a correr.

---

## Feito

### Fase 2: as VNFs (`vnfs/`)

| VNF | Ficheiros | O que faz | Testes |
| --- | --- | --- | --- |
| `vnf_fw` | `fw/regras.nft` | Lista branca com estado (nftables, `policy drop`): IP de origem + destino + porta por fluxo, ping só dos 3 clientes legítimos e respostas por conntrack. Cadeia `input` que protege a própria VNF. Um contador por regra. | 11 |
| `vnf_cls` | `cls/regras.nft`, `cls/regras_scapy.nft`, `cls/marcador.py` | Marcação DSCP (EF / AF41 / BE). Modo `nft`: por porta e tamanho. Modo `scapy`: a gama VoIP passa pela NFQUEUE e só é EF se tiver cabeçalho RTP ou perfil de voz (pacotes < 300 B com intervalo de 10 a 60 ms). | 4 + 5 |
| `vnf_tc` | `tc/start.sh` | Token bucket de 1 Mbit/s só no EF (entrada) e HTB a 9,5 Mbit/s à saída: EF prio 0, AF41 com 5 Mbit/s garantidos, BE com 2 Mbit/s garantidos e fq_codel. Modo PRIO. Taxas, prioridades e policiamento por variáveis de ambiente. | 3 |
| `vnf_mon` | `mon/`, `exporter.py` | Prometheus (recolha a cada 1 s) e Grafana com o dashboard "QoSI TP3". O `exporter.py` corre em cada VNF e em r1/r2 e publica CPU, interfaces, contadores nftables, classes tc, netem do núcleo, policiamento e marcador Scapy. | 4 |

Também foram feitos:
- **`vnfs/cadeia.sh`:** liga e desliga a cadeia (`up`, `down`, `estado`), toda ou só algumas VNFs.
- **`vnfs/testar.sh`:** testa cada VNF isoladamente com tráfego controlado, como pede o enunciado (27 verificações).

### Fase 3 e 4: scripts (04/12, por testar na VM)

| O quê | Ficheiro | Para que serve no enunciado |
| --- | --- | --- |
| Corre todas as experiências e põe a cadeia no estado certo antes de cada uma | `trafego/experiencias.sh` | Fases 3 e 4: "realizar experiências" |
| Mistura `carga`: VoIP + ping com UDP BE de 2 a 14 Mbit/s, sem e com QoS | `trafego/run_cenario.sh` | "cargas variáveis" e "gráficos de latência em função da carga" |
| Mistura `abuso` (E6): `h_voip` envia 6 Mbit/s marcados EF; HTB/PRIO com e sem policiamento (`EF_POLICE=0`) | `run_cenario.sh`, `vnfs/tc/start.sh` | "compare o jitter para VoIP com/sem policiamento" e "o policiamento reduz a taxa mas melhora a equidade" |
| E5 com prioridades HTB configuráveis (`VIDEO_PRIO`, `BE_PRIO`): com prioridades diferentes as taxas quase não contam | `vnfs/tc/start.sh`, `experiencias.sh` | "ajuste os parâmetros (pesos da fila)" |
| Falhas a meio de uma execução (`FALHA=marcador` ou `FALHA=ligacao`) com séries de 1 s | `run_cenario.sh` | "introduza ... falhas" |
| Custo da cadeia: atraso acrescentado por cada VNF, e nft vs. Scapy de 250 a 8000 pacotes/s (mistura `pps`) | `experiencias.sh` (passo `custo`) | "desafios como sobrecarga ou escalabilidade"; prometido na proposta |
| CPU de cada contentor e softirq da VM em todas as execuções | `run_cenario.sh`, `resumo.py` | idem |
| Gráficos PNG para o relatório | `trafego/graficos.py` | "resultados (tabelas/gráficos)" |
| Cadeia `input` na `vnf_fw`: o intruso já não chega à VNF nem à sonda dela (10.0.100.2:9101) | `vnfs/fw/regras.nft`, `testar.sh` | controlo de acesso |
| r1 e r2 na rede de gestão e monitorizados (fila e descartes do núcleo), com 2 painéis novos no Grafana | `topologia.py`, `mon/`, `exporter.py`, `cadeia.sh` | monitorização |
| `campanha.sh` aceita `MISTURAS=...` (o "sem firewall" só precisa do ataque) | `trafego/campanha.sh` | poupa ~20 min |

### Coisas descobertas que convém pôr no relatório

- **D-ITG:** com `-h RTP`, só conta os 12 B do cabeçalho RTP no tamanho do pacote e não escreve um RTP verdadeiro. Por isso o modo `scapy` também reconhece a voz pelo perfil do fluxo.
- **Custo do Scapy:** a estimativa inicial (≈ 0,43 ms por pacote, ≈ 2 300 pacotes/s) era pessimista. O passo `custo` mediu +1,3 ms no VoIP e saturação entre 6 000 e 7 000 pacotes/s. Continua a justificar deixar a marcação em massa no nftables (está na proposta).
- **Teto da classe EF:** no HTB é 1,5 Mbit/s, acima do policiamento (1 Mbit/s). O HTB conta o cabeçalho Ethernet e o `police` não; com o mesmo valor, o EF era limitado duas vezes.
- **Sem firewall, o VoIP e o vídeo continuam protegidos pelo HTB.** Quem perde é o BE (de 5,7 para 4,7 Mbit/s), porque o tráfego do intruso cai na classe BE.
- **No HTB, o policiamento é quase redundante** com o teto da classe EF; onde é indispensável é no PRIO, que não tem teto (a E6 mostra-o).
- **O policiamento é por classe, não por fluxo:** o fluxo abusivo e o VoIP legítimo partilham o mesmo token bucket, por isso o VoIP também perde pacotes. Protege as outras classes, não os fluxos da mesma classe. Uma melhoria seria policiar por fluxo.
- **CPU:** o cgroup de cada contentor quase só mede espaço de utilizador. O encaminhamento, o nftables e o tc correm no kernel (softirq) e esse tempo não é atribuído ao contentor da VNF. É um desafio real de medir o custo das VNFs em contentores; por isso regista-se o softirq da VM.
- **E3:** o `netem` com jitter (50 ± 10 ms) reordena pacotes e prejudica o TCP.

### Primeiros resultados (20 s, uma repetição, só indicativos)

| Cenário | VoIP atraso | VoIP jitter | Vídeo perdas | Ping RTT |
| --- | --- | --- | --- | --- |
| misto, sem QoS | 97,4 ms | 5,5 ms | 0,32 % | 107 ms |
| misto, com QoS (HTB) | 10,3 ms | 0,10 ms | 0 % | 22 ms |
| misto, com QoS (PRIO) | 10,9 ms | 0,64 ms | 0 % | 22 ms |
| ataque, com QoS | 10,2 ms | 0,09 ms | 0 % | 22 ms |
| ataque, sem firewall | 10,2 ms | 0,11 ms | 0 % | 22 ms |
| degradado, com QoS | 61,7 ms | 6,8 ms | 0,93 % | 117 ms |

---

## Diferenças face à proposta (justificar no relatório)

Texto pronto a adaptar para a secção de metodologia:

| Proposta | Implementação | Porquê |
| --- | --- | --- |
| Intruso com `iperf3` UDP e `nc` | `iperf` (v2) UDP e `nmap -sT` | O `iperf3` abre primeiro uma ligação TCP de controlo, que a firewall bloqueia, e nunca chegava a enviar o UDP; não havia ataque para medir. O `nmap` distingue porta `closed` (o servidor responde RST, sem firewall) de `filtered` (descartada na `vnf_fw`), o que o `nc` não mostra. |
| Lista branca só com as portas de dados | Também TCP 9000 (sinalização D-ITG), TCP 10000, TCP 5004 e TCP 5201 (controlo do iperf3) e UDP 5201 (carga variável) | Sem elas os geradores de tráfego não arrancavam. Continuam restritas ao par IP de origem/destino de cada fluxo. |
| `node_exporter` + exporter em Python | Só o exporter em Python (`vnfs/exporter.py`) | O `node_exporter` mede o anfitrião, não o contentor. O exporter lê o CPU do cgroup de cada contentor e as interfaces, e junta os contadores do nftables e do tc num só alvo por VNF. Menos um processo por VNF. |
| Monitorização só das VNFs | VNFs + routers r1 e r2 | Para confirmar que a fila se forma na `vnf_tc` e não depois dela, e para ver os descartes do `netem` no cenário degradado. |
| Firewall só na cadeia `forward` | Também na cadeia `input` | Sem ela, um cliente da LAN chegava à própria VNF, incluindo ao endereço de gestão (a sonda na porta 9101). |
| E0–E5 | E0–E5 + carga variável, E6 (policiamento), falhas e custo da cadeia | O enunciado pede "cargas variáveis ou falhas", "gráficos de latência em função da carga" e "jitter do VoIP com/sem policiamento", que a E0–E5 não cobria. |
| Proposta entregue a 12/11, progresso a 03/12 | Só a entrega final, a 17/12 | O professor cancelou a entrega intermédia. |
| A proposta tem 4 páginas | O enunciado pedia 2 a 3 | Já foi entregue; fica assim. |

---

## O que falta fazer

### 1. Na VM — feito a 04/12/2026

Execução completa em ~2 h 30 (`resultados/experiencias_20261204-143641.log`). Três execuções foram refeitas: `degradado comqos-r5` e `abuso e6-prio-sempol-r2` (um `ping` cortado pelo limite de tempo) e `base comqos-r5` (um salto do relógio da VM deu um RTT de 596 s). As capturas do Grafana estão em `resultados/capturas/`. Comandos usados, para referência:

```bash
cd ~/QoSI/TP3 && git pull                                 # + atualizar a VM (ver acima)
source ~/containernet/venv/bin/activate
sudo -E env PATH=$PATH python3 topologia.py               # terminal 1, deixar aberto
sudo ./vnfs/testar.sh todas                               # terminal 2: deve dar 27/27
sudo REPS=1 DUR=15 REPS_C=1 DUR_C=10 ./trafego/experiencias.sh tudo   # ensaio rápido, ~30 min
# ver resultados/graficos/ e o fim do registo; se estiver tudo bem:
sudo rm -rf resultados/*_20*-* resultados/todos_* resultados/agregado_* resultados/graficos resultados/experiencias_*.log
sudo ./trafego/experiencias.sh tudo                       # a sério, ~3 h 30
git add resultados && git commit -m "TP3: resultados das experiências"
```

- [ ] `testar.sh todas` com 27/27
- [ ] Ensaio rápido sem execuções falhadas (o registo lista-as no fim)
- [x] Execução completa (falta o `git push` dos resultados e dos gráficos)
- [x] **Capturas de ecrã** do Grafana a partir do histórico do Prometheus (`resultados/capturas/`); ficam por tirar, se quiserem, Grafana com tráfego (por exemplo durante a E6 ou uma falha), `sudo ./vnfs/cadeia.sh estado` e a saída do `testar.sh todas`

### 2. Relatório final (10 a 15 páginas, 17/12)

Rascunho completo em `doc/relatorio.tex` (15 páginas, com os resultados). Falta o link do vídeo e a revisão do grupo.

Introdução, metodologia, resultados (tabelas/gráficos), discussão, conclusão e referências IEEE. Na discussão: VNFs vs. hardware dedicado (flexibilidade, orquestração por scripts, custo medido no passo `custo`, escalabilidade do Scapy vs. nftables, dificuldade de medir o CPU no kernel), e as contrapartidas da E5/E6. Usar as tabelas "Coisas descobertas" e "Diferenças face à proposta" acima.

### 3. Vídeo (5 a 10 minutos, YouTube/Vimeo, link no relatório)

Topologia → `cadeia.sh up` → Grafana → uma experiência ao vivo (ataque ou falha) → gráficos principais.

### 4. Contribuições

- [ ] **`CONTRIBUICOES.md`:** quem fez o quê. O enunciado pede-o e só nós sabemos o que cada um fez.

### Opcional (bónus)

- [ ] Classificação por aprendizagem automática (árvore de decisão sobre o tamanho e o intervalo entre pacotes). O `marcador.py` já calcula estas duas características por fluxo, por isso é um bom ponto de partida.
- [ ] Encaminhamento da cadeia por regras OpenFlow no Open vSwitch, em vez de rotas estáticas.

### Notas

- Os resultados de teste em `resultados/` são criados como root. O `experiencias.sh` devolve-os ao utilizador no fim; fora dele, usar `sudo` para os apagar ou processar.
