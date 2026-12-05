# T03 — Mecanismos de QoS / Controlo de Tráfego

## 1. Objetivos do controlo de tráfego
- **Genéricos:** proteger a rede e o utilizador, otimizar o uso dos recursos, evitar a propagação de condições adversas
- **Específicos:** suportar serviços diversos, dar feedback às camadas superiores, minimizar complexidade, maximizar utilização, **satisfazer a QoS mesmo com congestão**
- **Tarefas:** controlo de parâmetros utilizador/rede (policing), controlo de prioridades, alocação e gestão de recursos, shaping
- **Dificuldades:**
  - há tráfego que não é controlável
  - as redes reagem devagar porque **t_prop >> t_pkt** (latência)
  - os padrões de tráfego são variáveis e incertos
  - **demasiada reatividade** nos mecanismos causa flutuações na rede

**Os 4 mecanismos autónomos principais: Policing, Shaping, Queuing/Scheduling e AQM.**

## 2. Policing (policiamento)
- Faz **condicionamento de tráfego (TC)**: verifica se o tráfego está **in-profile ou out-of-profile** e atua segundo a política definida (marcar ou descartar). **Não atrasa pacotes.**
- Pode basear-se em **créditos (tokens)** ou na **medição contínua da taxa**.
- **srTCM — Single-Rate Three-Color Marker (RFC 2697)**
  - Parâmetros: **CIR**, **CBS**, **EBS**; dois buckets Tc (capacidade CBS) e Te (capacidade EBS), ambos enchidos à taxa CIR
  - Para um pacote de tamanho B:
    - B ≤ Tc → **verde**
    - senão, B ≤ Te → **amarelo**
    - senão → **vermelho**
- **trTCM — Two-Rate Three-Color Marker (RFC 2698)**
  - Parâmetros: **CIR + PIR**, **CBS + PBS**; buckets Tc (enche a CIR) e Tp (enche a PIR)
  - Para um pacote de tamanho B:
    - excede Tp → **vermelho**
    - senão, excede Tc → **amarelo**
    - senão → **verde**
- **TSW3CM — Time Sliding Window 3 Color Marker (RFC 2859)**: marca com base no **débito medido** (janela deslizante) comparado com **CTR** (committed) e **PTR** (peak target rate)

*(A lógica das cores do srTCM e do trTCM está em figuras nos slides; o resumo acima segue os RFCs.)*

## 3. Traffic shaping
- **Controla o volume e a taxa de saída**, impondo um perfil ao tráfego. **Atrasa pacotes num buffer** (o policer descarta ou marca). Num domínio, normalmente aplica-se ao tráfego agregado nos **routers de saída**.
- **Leaky bucket**: saída a **taxa constante**; **elimina bursts**, mas usa mal os recursos.
- **Token bucket**: só transmite se houver tokens; **permite bursts até b**.
  - Taxa média **r**, burst **b** → num intervalo T, o tráfego admitido é **≤ r·T + b**.
- Há também mecanismos **híbridos** (token bucket seguido de leaky bucket).

## 4. Queuing / Scheduling
O queuing inclui **buffering, descarte e escalonamento**. Diferenciar tráfego implica usar **filas distintas**.

| Disciplina | Funcionamento | Prós / contras |
|---|---|---|
| **FIFO** | uma fila, ordem de chegada | **não diferencia** |
| **Priority Queuing (PQ)** | serve o nível k só se as filas mais prioritárias (k+1…n) estiverem vazias | forma inicial de diferenciar, mas **starvation**: pode monopolizar recursos (exige policing e controlo de admissão); pesado se for implementado numa fila única |
| **CBQ (Class-Based)** | variante do PQ; *i* filas; serve **x_i bytes** de cada fila em round-robin | **resolve a starvation**; escala mal com muitas classes e débitos altos |
| **WRR (Weighted Round Robin)** | filas com **pesos fixos**; na versão simples serve 1 pacote por fila, ciclicamente | **work-conserving**; protege contra fontes mal comportadas e **garante largura de banda mínima** |
| **WFQ (Weighted Fair Queuing)** | a fila *i* recebe a fração **W_i / ΣW_j** (com link R: **R·W_i/ΣW_j**); pesos recalculados dinamicamente | evita **starvation de buffer e de largura de banda** |

**Exemplo WFQ** (peso = precedência + 1, precedências 0–7):
- Um fluxo de cada precedência: soma = 1+2+…+8 = **36** → a precedência 0 recebe 1/36, a 7 recebe 8/36
- Chegam mais 18 fluxos de precedência 1: soma = 1 + 2·**18** + 3+4+5+6+7+8 = **70** → a precedência 0 recebe 1/70, cada fluxo de precedência 1 recebe 2/70, a precedência 7 recebe 8/70
- A largura de banda vai sendo realocada à medida que fluxos entram e saem

## 5. Gestão ativa de filas (AQM)
- Objetivo: **controlar o tamanho das filas**, **evitar congestão e tail drop**. Também se chamam *congestion avoidance mechanisms*.
- São **droppers**: as fontes TCP detetam as perdas e abrandam.
- **RED (Random Early Detection)**
  - Descarta **aleatoriamente** antes de a fila encher. A probabilidade cresce entre min_th e max_th e é 1 acima de max_th.
  - A notificação de congestão é **implícita e indiscriminada**.
- **RIO (RED with In and Out)**
  - Usa um RED diferente para pacotes in-profile e out-of-profile.
  - Entre A e B descarta só pacotes **out**; a partir de B descarta também os **in**.
  - Com vários limiares (A, B, C…) chama-se **WRED**.
- **ECN (Explicit Congestion Notification)**: em vez de descartar, **marca**. Usa os **2 bits ECN** do campo ToS/Traffic Class e flags do TCP.
  - **ECT** (ECN-Capable Transport): posto pela **fonte**; indica que os end-points reagem a marcas
  - **CE** (Congestion Experienced): posto pelo **router** quando o AQM teria descartado o pacote; a fonte reage como se houvesse perda (reduz a taxa)

## 6. Mecanismos por classe (DiffServ)
- A RFC 4594 dá exemplos de que mecanismo (policing, shaping, scheduling, AQM) aplicar a cada classe de serviço.

## Possíveis perguntas
- Diferença entre **policing e shaping** (descarta/marca vs atrasa).
- Leaky bucket vs token bucket. Quanto tráfego admite um token bucket em T? (**rT + b**)
- srTCM vs trTCM: parâmetros e regra das cores.
- PQ vs CBQ vs WRR vs WFQ. Qual sofre de starvation?
- Calcula frações WFQ dados os pesos.
- RED vs RIO vs ECN. Qual o papel dos bits ECT e CE?
