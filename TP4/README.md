# TP4 QoSI — Estudo de QoS e Mecanismos de Controlo de Tráfego com o NS-2

Simulação em NS-2 de uma rede tipo ISP com três clientes de cada lado (`Cli1–3` → `E1` → `C0` → `E2` → `Cli4–6`), para comparar Best-Effort (DropTail e RED), tráfego misto UDP/TCP e Differentiated Services, e propor uma política de QoS com 30% de largura de banda garantida por cliente.

```
 Cli1 ─┐                                   ┌─ Cli4
 Cli2 ─┼─ E1 ──── 5 Mb/10 ms ──── C0 ──── 5 Mb/10 ms ──── E2 ─┼─ Cli5
 Cli3 ─┘  (acessos 5 Mb/5 ms)                   (acessos 5 Mb/5 ms) └─ Cli6
```

Os links `E1→C0` e `E2→C0` são os pontos de congestão e são os que se medem.

## Requisitos

- VM com **NS-2** (a VM Ubuntu-NS2 fornecida na UC)
  - **Mac Apple Silicon:** a VM é x86, por isso arranca-se por emulação em QEMU com o `arrancar_vm_prof.sh` (por omissão procura `~/Downloads/Ubuntu-NS2.vdi`)
- `awk`/`gawk`
- Opcional: `python3-matplotlib` para os gráficos PNG; sem ele usa-se o `xgraph`

```bash
./arrancar_vm_prof.sh [caminho/para/Ubuntu-NS2.vdi]   # só em Mac ARM
```

## Execução

Dentro da VM, nesta pasta:

```bash
chmod +x run_all.sh && ./run_all.sh
```

O script corre todos os cenários e, para cada um, cria `results/<cenario>/` com:

| Ficheiro | Conteúdo |
| --- | --- |
| `*.tr` | trace completo do NS-2 |
| `stats.txt` | saída da simulação (`printStats`, `limit_` das filas, …) |
| `bw*.gr`, `loss*.gr` | séries de largura de banda (links E1→C0 e E2→C0) e perdas, total e por fluxo |
| `drops_por_link.txt` | número de pacotes descartados por link |
| `summary.txt` | médias por fluxo (e por fase, nos cenários C.4) |
| `bw.png`, `bwE2.png`, `loss.png` | gráficos (se houver matplotlib) |

Sem matplotlib: `cd results/A_droptail && xgraph loss*.gr` ou `xgraph bw*.gr`.

Para correr um cenário isolado: `ns qosC4.tcl ds` (ou `rio`, `be`), e depois `python3 plot.py results/<cenario>/` para o resumo.

## Cenários

| Cenário | Script | Tarefa | Descrição |
| --- | --- | --- | --- |
| `A_droptail` | `qos0.tcl` | A.1, A.2 | Script original, Best-Effort com DropTail |
| `A_red` | `qos0_red.tcl` | A.3 | RED nos links E1–C0 e E2–C0 |
| `B` | `qosB.tcl` | B.1 | CBR 1↔6, FTP 2→5 e 4→2, voz 3↔4 (janela TCP aumentada) |
| `C_diffserv` | `qos1.tcl` (→ `qos1_info.tcl`) | C.1–C.3 | DiffServ original; o `run_all.sh` gera `qos1_info.tcl`, que imprime o `limit_` das filas |
| `C4_ds` | `qosC4.tcl ds` | C.4 | Proposta: Token Bucket por cliente + 2 filas WRR 9:1 + RED |
| `C4_rio` | `qosC4.tcl rio` | C.4 | Variante com uma única fila RIO-C e 2 precedências |
| `C4_be` | `qosC4.tcl be` | C.4 | O mesmo tráfego em Best-Effort, como referência |

### Política C.4 — 30% garantidos por cliente

- **Edge (E1→C0, E2→C0):** um Token Bucket por cliente com CIR = 1,5 Mbps (30% de 5 Mbps) e CBS = 10 pacotes. Tráfego conforme → DSCP 10; excesso → remarcado para DSCP 11.
- **Core:** duas filas físicas (fila 0 ← DSCP 10, fila 1 ← DSCP 11) com agendador WRR 9:1, ou seja 4,5 Mbps para o tráfego garantido (3 × 1,5 Mbps). Como o WRR é work-conserving, o que a fila 0 não usa fica para o excesso.
- **RED por fila:** limiares altos e `max_p` baixo na fila 0; limiares baixos e `max_p` alto na fila 1, para que o excesso seja descartado primeiro.
- **Tráfego de teste:** Cli1 envia CBR 3 Mbps desde t = 0 s, Cli2 CBR 3 Mbps desde t = 5 s e Cli3 (cliente "agressivo") CBR 4,5 Mbps desde t = 10 s.

## Resultados principais

Largura de banda média no link E1→C0 (Mbps), tirada dos `summary.txt`:

| Cenário | Cli1→Cli6 | Cli2→Cli5 | Cli3→Cli4 |
| --- | --- | --- | --- |
| A_droptail (1–15 s) | 2,95 | 1,97 | 0,02 |
| A_red (1–15 s) | 1,75 | 1,74 | 1,38 |
| C_diffserv (1–15 s) | 2,38 | 1,32 | 1,20 |
| C4_be — os 3 ativos (11–20 s) | 1,57 | 0,52 | 2,83 |
| C4_ds — os 3 ativos (11–20 s) | 1,60 | 1,58 | 1,72 |
| C4_rio — os 3 ativos (11–20 s) | 1,58 | 1,59 | 1,70 |

- Com **DropTail**, o fluxo Cli3→Cli4 fica praticamente sem débito; o **RED** reparte a capacidade de forma bem mais equilibrada.
- Em **C.4**, sem QoS o cliente agressivo (Cli3) fica com a maior parte do link e Cli2 desce para ~0,5 Mbps. Com a política DiffServ (ou RIO-C), todos os clientes ficam acima dos 1,5 Mbps garantidos, e as perdas recaem sobretudo sobre o excesso do Cli3.
- No cenário `C_diffserv`, o `limit_` das filas nos links E1–C0 e C0–E2 é de 50 pacotes.

A análise completa está em `relatorio.pdf`.

## Estrutura

```
TP4/
├── qos0.tcl, qos1.tcl          # scripts originais (cópias de files/)
├── qos0_red.tcl                # A.3 — RED
├── qosB.tcl                    # B — tráfego misto UDP/TCP
├── qosC4.tcl                   # C.4 — política proposta (ds | rio | be)
├── bw.awk, loss.awk            # scripts AWK fornecidos
├── bw_link.awk                 # bw.awk com link e prefixo parametrizáveis (-v s=5 -v d=4 -v outf=bwE2)
├── plot.py                     # summary.txt + gráficos PNG a partir dos .gr
├── run_all.sh                  # corre tudo e gera results/
├── arrancar_vm_prof.sh         # VM NS-2 em QEMU (Mac ARM)
├── files/                      # material original do enunciado
├── results/                    # resultados das simulações, por cenário
├── relatorio.tex / relatorio.pdf
├── QoSI_TP4.pdf, TP4_QoS_v3.pdf  # enunciado
└── LEIAME.txt
```

## Relatório

`relatorio.tex` usa a classe **LNCS** (`llncs`) e compila no Overleaf com o template LNCS. A pasta `results/` tem de estar ao lado do `.tex`, porque as figuras vêm de lá. Todos os valores do relatório foram medidos nas simulações (`summary.txt`, `stats.txt` e contagens diretas nos traces).

## Autores — Grupo 06

| Nome | Número | GitHub |
|------|--------|--------|
| Ivo Costa Sousa | pg63976 | [icsousa](https://github.com/icsousa) |
| João Afonso Almeida Sousa | pg62405 | [Sousini](https://github.com/Sousini) |
| João Carlos Teixeira Neiva | pg63978 | [JTN210](https://github.com/JTN210) |
