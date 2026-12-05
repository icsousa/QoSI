# T04 — Modelos de QoS: IntServ e DiffServ

## 1. Modelo de serviço
- Regula o **comportamento de QoS observado externamente**, independentemente da implementação.
- Modelos IETF: **Integrated Services (IntServ)** e **Differentiated Services (DiffServ)**.
- Critérios para avaliar uma solução: **custos de integração/migração, nível de garantias, escalabilidade, eficiência, flexibilidade**.
- Objetivos: reduzir overhead, manter o plano de controlo simples, encontrar o **compromisso entre garantias e complexidade**, criar contexto e diferenciação.

## 2. Conceito de fluxo
- **Fluxo individual**: pacotes com o mesmo **5-tuplo** (IP src/dst, porta src/dst, protocolo); resulta de uma atividade de um utilizador e precisa da mesma QoS.
- **Fluxo agregado**: junção de fluxos individuais com os mesmos objetivos de QoS.
- Identificadores: **FlowID** (IPv6 Flow Label) e **DSCP**.

## 3. IntServ
- A **aplicação dispara a sinalização** de QoS (**RSVP**): indica o tipo de serviço, o perfil de tráfego e os requisitos, e reserva recursos.
- 2 tipos de serviço: **Guaranteed Service** e **Controlled Load**.
- Garantias implicam **reserva de recursos**, logo é preciso **controlo de admissão** e **reserva**.
- Os routers mantêm **estado por fluxo**. É uma grande mudança: antes, o estado só existia nos end-systems.
- **Limitações:**
  - estado e reservas por fluxo para muitos fluxos
  - **overhead de sinalização**
  - todos os routers do caminho precisam de AC, classificação, policing, etc.
  - controlo do caminho
  - migração difícil
  - **não escala**
- O **Aggregated RSVP (RFC 3175)** em domínios de trânsito reduz o problema mas não o resolve.
- Espectro: Best Effort (sem estado) → DiffServ (estado por agregado) → IntServ (estado por fluxo). Existe também a combinação **RSVP + DiffServ** (IntServ no acesso, DiffServ no core).

## 4. DiffServ — princípios
- Diferenciação **escalável**; serviço **dissociado da aplicação**, **transparente** às apps, **sem sinalização**.
- **Core simples, complexidade na periferia (edge)**.
- Funciona com redes não-DiffServ e permite **implantação incremental**.
- Define-se um **número limitado de classes de serviço**; tráfego com requisitos semelhantes forma um **agregado**. A definição de serviço é **unidirecional**.
- Classe de serviço = regras + mecanismos de controlo → QoS. Em cada nó o pacote é tratado segundo a sua classe.
- A diferenciação baseia-se numa **marca** no cabeçalho IP; **perde-se a granularidade por fluxo**.

## 5. DS-field e DSCP (RFC 2474, 3168)
- Usa o byte **ToS (IPv4)** / **Traffic Class (IPv6)**: **6 bits DSCP + 2 bits ECN**.
- O valor DSCP determina o **PHB (Per-Hop Behavior)**, ou seja, o tratamento em cada nó.
- **DSCP 0 = best-effort (DF / CS0)**.
- Compatível com o IP Precedence: **Class Selectors CS0–CS7 = `xxx000`**.
- Valores a decorar:
  - **EF = 101110** (46)
  - CS1 = 001000, CS2 = 010000, …, CS6 = 110000

## 6. PHBs normalizados
- **EF — Expedited Forwarding (RFC 3246/3247)**: **baixo atraso, baixo jitter, baixa perda, largura de banda garantida**, alta fiabilidade ("linha virtual"). Usado para voz.
- **AF — Assured Forwarding (RFC 2597)**: grupo de **4 classes independentes × 3 precedências de descarte**.
  - **AFij**: *i* = classe 1–4, ou seja, o nível de recursos (buffers e largura de banda) no nó; *j* = drop precedence 1–3, que decide o que se descarta primeiro em congestão.
  - Tráfego in-profile tem maior probabilidade de ser entregue; out-of-profile tem menor.
  - A precedência é definida **nas fronteiras do domínio**.
  - Padrão binário: `ccc dd0`, com ccc = classe e dd = precedência (01 baixa, 10 média, 11 alta)

| | AF1x | AF2x | AF3x | AF4x |
|---|---|---|---|---|
| low | 001010 | 010010 | 011010 | 100010 |
| med | 001100 | 010100 | 011100 | 100100 |
| high | 001110 | 010110 | 011110 | 100110 |

- Exemplo de escalonamento (Cisco): **EF numa Priority Queue**; classes AF e default em **WFQ**.

## 7. Componentes e nós
- **Boundary/edge nodes** (ingress IR, egress ER): fazem **MF classification, policing, marking, shaping**, gestão de filas e escalonamento.
- **Core nodes** (CR): só **BA classification + queue management + scheduling**.
- **Classificação:**
  - **MF (Multi-Field)**: vários campos (IPs, portas, protocolo, DS-field). Feita à **entrada do domínio**, por fluxo individual; decide a marcação.
  - **BA (Behavior Aggregate)**: só pelo **DSCP**. Usada **dentro da rede**, para agregados ou tráfego já marcado.
- **Traffic Conditioning (TC)**: garante que o tráfego cumpre o contrato. Aplica-se nos ingress/egress e as regras ficam na **TCS**. Componentes:
  - **Meter**: mede e verifica a conformidade (in/out-of-profile); pode acionar o marker, o shaper ou o dropper
  - **Marker**: escreve o DSCP
  - **Dropper**: descarta segundo o meter e as regras
  - **Shaper**: impõe o perfil temporal

## 8. SLA / SLS / TCS
- **SLA**: contrato cliente–ISP com aspetos administrativos e técnicos.
- Inclui a **SLS (Service Level Specification)**: parâmetros técnicos do serviço.
- Que inclui a **TCS (Traffic Conditioning Specification)**: regras de classificação e de TC.

## 9. DiffServ vs IntServ
| | DiffServ | IntServ |
|---|---|---|
| Escalabilidade | **boa** | **fraca** |
| Sinalização | não | **sim (RSVP)** |
| Alocação de recursos / estado | por **classe** | por **fluxo** |
| Agregação de fluxos | sim | possível |
| Implementação global | pouco difícil | difícil |
| Ações de controlo | **na periferia** | **em toda a rede** |
| Alterações a hosts/routers | pequenas | grandes |
| Garantias de QoS | **médias** | **muito boas** |

- RFCs DiffServ:
  - arquitetura: **RFC 2475**
  - terminologia: RFC 3260
  - DS-field: RFC 2474 e 3168
  - PHBs: RFC 2597, 3246, 3247
  - **PDBs** (Per-Domain Behaviors): RFC 3086, 3662
- O WG DiffServ fechou em **2003**. Testes em Internet2/QBone, TF-TANT, MESCAL.

## Possíveis perguntas
- Porque não escala o IntServ? O que o DiffServ faz de diferente?
- Estrutura do DS-field. Que PHB corresponde ao DSCP 101110? E ao 010100 (AF22)?
- EF vs AF. O que significam *i* e *j* em AFij?
- Classificação MF vs BA: onde se aplica cada uma?
- Funções do traffic conditioner (meter, marker, dropper, shaper).
- Relação SLA / SLS / TCS.
