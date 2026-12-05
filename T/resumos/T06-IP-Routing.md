# T06 — IP Routing (Pedro Sousa)

## 1. Routing vs QoS
- O routing decide **o caminho**; a QoS **prioriza e gere** o tráfego. Os dois trabalham em conjunto.
- O routing contribui para a QoS escolhendo caminhos que cumprem os requisitos e **reagindo dinamicamente** a mudanças de topologia (fiabilidade e estabilidade).

## 2. Requisitos de um protocolo de routing
- **Precisão**: encontrar mesmo a melhor rota
- **Simplicidade**: pouco overhead de memória e CPU
- **Robustez**: aguentar falhas e situações anómalas
- **Convergência rápida**: recálculo coerente em todo o domínio
- **Flexibilidade**: várias métricas, rotas por defeito, hierarquia
- Outros, como segurança

## 3. Classificação
- **Global (Link State)**: todos conhecem a topologia completa e os custos.
- **Descentralizado (Distance Vector)**: cada router só conhece os vizinhos e o custo dos links para eles; cálculo **iterativo** com trocas entre vizinhos.
- **Estático vs dinâmico**: as rotas dinâmicas mudam com updates periódicos, alterações de custo ou de topologia e falhas.

**Distance Vector (Bellman-Ford)**
- Cada router anuncia aos vizinhos a melhor rota que conhece; quem descobre uma rota melhor volta a anunciar.
- Processo iterativo, com **tempo de convergência** que pode ser longo.

**Link State (Dijkstra)**
- A topologia é difundida por **broadcast/flooding**; todos ficam com uma **visão idêntica** e cada nó calcula os caminhos mais curtos.
- O Dijkstra faz inicialização + ciclo com nº de iterações = nº de nós; ao fim de k iterações conhece os k destinos mais próximos.
- Heurísticas de pesos:
  - **Unit** (custo 1 = conta saltos)
  - **InvCap** (custo ∝ 1/capacidade, favorece links rápidos)
  - **L2-norm** (distância euclidiana entre os routers, ≈ atraso de propagação)
  - A escolha dos pesos é um problema de **engenharia de tráfego**.

**LS vs DV**
| | LS | DV |
|---|---|---|
| Complexidade das mensagens | **maior**: uma mudança de custo vai para todos os nós | menor: só divulga se a mudança cria um caminho melhor |
| Convergência | **mais rápida** (pode oscilar) | lenta (ciclos, count-to-infinity) |
| Robustez | **superior**: com visão global, o problema fica isolado | inferior |
| Resumo | **mais estável, menos escalável** | |

**Exemplos**
- **Link State:** OSPF, IS-IS
- **Distance Vector:** RIP, IGRP, EIGRP (dentro do AS, IGP)
- **Exterior:** EGP, **BGP (path vector)**

## 4. RIP (Routing Information Protocol)
- **Distance vector**; métrica = **número de saltos**; **16 = infinito** (inatingível), logo diâmetro máximo de **15**.
- Versões: RIPv1 classful, RIPv2 classless, RIPng (IPv6).
- Mensagens em **UDP, porta 520**; envia a **tabela completa a cada 30 s**. Versões mais recentes variam este tempo para evitar sincronização global.
- Timers:
  - **update**
  - **invalid**: sem updates durante este tempo, a rota fica inválida
  - **holddown**: durante este tempo não se aceitam "melhores" rotas
  - **flush**: remove a entrada
- **Problemas de convergência**: ciclos, **count-to-infinity**, tempo de propagação. Os timers agravam-nos.
- **Soluções:**
  - **Split horizon**: não anunciar uma rota pela interface por onde foi aprendida. Resolve muitos casos, mas não topologias em anel.
  - **Split horizon with poison reverse**: anuncia a rota por essa interface com métrica **16**.
  - **Triggered updates**: propaga as alterações imediatamente (mais tráfego em cascata).
- **Processamento de um update:**
  - destino novo → instala (se a métrica for < 16)
  - métrica melhor → instala com o novo next-hop
  - métrica pior de outro next-hop → ignora
  - métrica pior **do mesmo next-hop** → instala (atualiza a métrica)
  - métrica igual de outro next-hop → o RFC manda ignorar; a Cisco instala uma **rota paralela** (load balancing)
- `show ip route`: `R 172.16.50.0 [120/1]` significa **[distância administrativa / métrica]**; a AD do RIP é **120**.
- **Rotas paralelas**:
  - **process switching**: consulta a tabela por pacote, o que permite balanceamento por pacote
  - **fast switching**: usa cache, e os pacotes seguintes do mesmo destino seguem a mesma rota (por destino)
- **Fine-tuning**: **offset-list** aumenta a métrica das rotas aprendidas/anunciadas numa interface. Serve, por exemplo, para que um link de backup com menos saltos não seja o preferido.
- **Limitações:** só conta saltos, envia tabelas completas (overhead e escalabilidade), converge devagar, diâmetro máximo de 15.

## 5. IGRP / EIGRP (Cisco; só uma referência breve)
- **IGRP**: distance vector proprietário, substituído pelo EIGRP. Introduziu a **métrica composta**:
  - **bandwidth** → a **menor** do caminho
  - **delay** → **soma** dos delays
  - **reliability** → a do **pior** link (1–255)
  - **load** → a do link **mais carregado** (1–255)
  - **MTU** → a menor (**não entra na métrica**)
  - **Métrica por defeito = BW + Delay**, com BW = 10 000 000 / menor largura de banda (kbps) e Delay em dezenas de µs
  - **Fórmula geral:** Metric = [k1·BW + k2·BW/(256−load) + k3·Delay] · [k5/(reliability + k4)], com **k1 = k3 = 1 e k2 = k4 = k5 = 0** por defeito
  - Incluir load e reliability pode causar **instabilidade** nas rotas.
- **EIGRP**: Cisco, **norma aberta desde 2013**.
  - Métrica = **(BW + Delay) × 256**
  - Updates **só quando há alterações** (não periódicos); suporta máscaras (classless)
  - **DUAL (Diffusing Update Algorithm)**:
    - descobre vizinhos e deteta a sua perda; transmite updates de forma fiável
    - a **topology table** guarda **todas as rotas** para cada destino, e a melhor é copiada para a routing table
    - se a melhor falha, usa uma alternativa da topology table; se não houver, **pergunta aos vizinhos** (difusão)
    - resultado: **convergência rápida**

## 6. OSPF (Open Shortest Path First)
- **Link state**: os routers descrevem as suas interfaces em **LSAs**; cada nó tem a visão global e corre o **Dijkstra (SPF)**.
- **Hierárquico com áreas**:
  - cada área tem routing local e o SPF corre dentro dela
  - todas as áreas **sumariam** as suas rotas para a **backbone (área 0)**, que as redistribui pelas outras
  - as áreas reduzem o impacto de alterações e falhas (o SPF é pesado e corre de novo a cada mudança de estado)
- **Custo = 10⁸ / largura de banda (bps)**:
  - Ethernet 10 Mbps = 10
  - FastEthernet = 1
  - T1 = 64
  - Link de 56 kbps = **1785**
  - O custo pode ser definido manualmente ou mudando a referência 10⁸.
- **Tipos de router:**
  - **Backbone router**: tem interface na área 0
  - **Internal router**: todas as interfaces numa só área
  - **ABR (Area Border Router)**: interfaces em várias áreas; sumariam entre áreas
  - **ASBR**: importa rotas externas de outro AS (redistribuição)
- **Tipos de área:**
  - **Stub area**: não recebe rotas externas; usa uma **default route** para o ABR (que tem de gerar a default)
  - **Totally stubby**: o mesmo, mas também usa a default para o tráfego **inter-área**; só tem a base de dados local
- **LSAs:**
  - **Type 1 (Router LSA)**: links do router; enviado a toda a área
  - **Type 2 (Network LSA)**: routers de uma rede; enviado pelo **DR**
  - **Type 3 (Summary LSA)**: redes noutras áreas; gerado pelo **ABR** (não vai para áreas totally stubby)
  - **ASBR summary LSA (type 4)**: rota para o ASBR (não vai para áreas stub)
  - **External LSA (type 5)**: rotas externas ao AS
- **DR / BDR (Designated / Backup Designated Router)**: eleitos para coordenar os LSAs de uma rede multiacesso; reduzem tráfego e mantêm as bases de dados sincronizadas. **Não se escolhe um router fraco para DR.**
- **Tipos de rota na tabela:**
  - `O` = intra-área
  - `O IA` = inter-área
  - `O E1/E2` = externa
  - A AD do OSPF é **110**: `[110/custo]`
- **Configuração:** `router ospf 10` + `network 172.16.0.0 0.0.255.255 area 0` (usa wildcard mask). No ASBR: `redistribute rip metric 100 subnets`.
- **Design:**
  - a backbone precisa de boa capacidade e redundância e deve ser só para tráfego inter-área
  - planear os endereços para permitir **sumarização**
  - cerca de 40–80 routers por área (depende de redes, CPU e memória)
- ✅ Escala bem (áreas), converge mais depressa que DV, hellos pequenos e regulares
- ❌ Mais complexo, exige topologia bem estruturada, **memória** para a base de dados, **CPU** para o Dijkstra

## 7. BGP (Border Gateway Protocol)
- Routing **entre ASs** baseado em **políticas**. É **path vector** (base distance vector), com rotas acompanhadas de **atributos**. A versão atual é a BGP-4.
- **AS**: número único registado num RIR (ex.: RIPE NCC).
  - **Stub AS**: origem ou destino do tráfego
  - **Transit AS**: ISPs que levam tráfego de outros ASs
  - **Single-homed / multi-homed**: um ou vários pontos de ligação
- **Usar BGP** quando: o AS é de trânsito, há várias ligações a outros ASs, ou é preciso aplicar políticas.
- **Não usar** quando: há só uma ligação, não há políticas, faltam recursos (memória, CPU) ou os links têm muito pouca largura de banda.
- **Funcionamento:**
  - o administrador **configura os vizinhos**
  - sessão em **TCP, porta 179**
  - primeiro troca a **tabela completa**, depois **updates incrementais** (anunciar ou retirar prefixos), com um número de versão da tabela
  - a **BGP table** guarda todas as rotas de todos os vizinhos (as alternativas permitem recuperação imediata)
  - **keepalive a cada 60 s**, **hold time de 180 s** (3 keepalives); se expirar, apaga as rotas desse vizinho e fecha a sessão
- **eBGP vs iBGP:**
  - **eBGP**: vizinhos em ASs diferentes
  - **iBGP**: vizinhos no mesmo AS; propaga as rotas externas internamente com uma política consistente
  - O iBGP exige uma **full mesh**. Para a reduzir usa-se **Route Reflectors** (um router reflete as rotas iBGP para os outros) ou **Confederations** (divide o AS em sub-ASs).
- **4 tipos de mensagem:**
  - **OPEN**: capacidades (versão, n.º do AS, hold timer, autenticação)
  - **UPDATE**: anuncia prefixos com atributos ou retira prefixos; quem anuncia tem de ter rota para o prefixo
  - **NOTIFICATION**: erro (hold timer expirado, atributo desconhecido, AS inválido…); depois **a sessão fecha**
  - **KEEPALIVE**: mantém a sessão
- **Anunciar rotas:**
  - `network <prefixo> mask …`
  - `redistribute static`
  - `redistribute ospf` (cuidado: instabilidade interna causa updates BGP sucessivos)
  - reanunciar o que foi aprendido de outros peers
- **Atributos:** obrigatórios ou opcionais; **transitivos** (passam para outros ASs) ou **não transitivos** (só relevantes para o AS que os recebe).
  - **ORIGIN**: como foi injetado (IGP, EGP, incomplete/static)
  - **AS_PATH**: lista de ASs atravessados
    - serve para escolher a rota (a mais curta) e **detetar loops** (se aparecer o meu AS, rejeito)
    - permite políticas com **AS-path access-lists e expressões regulares**
  - **NEXT_HOP**: IP para onde enviar o tráfego. **O eBGP altera-o** para a sua interface externa; **o iBGP não o altera**.
- **Seleção do caminho:** regras aplicadas em sequência até sobrar uma rota. Exemplo Cisco: **weight mais alto → … → AS_PATH mais curto → ORIGIN → …**. Escolhe-se **uma melhor rota**, que vai para a tabela de routing e é anunciada; o load balancing exige configuração extra.
- **Filtragem** (base das políticas):
  - por **prefixo**: access-list, prefix-list, distribute-list
  - por **AS_PATH**: `ip as-path access-list`
- **Exemplos dos slides:**
  - `router bgp 100` + `neighbor X remote-as 192` define peers eBGP
  - `neighbor … distribute-list 1 in` com `access-list 1 deny …` impede aprender certos prefixos
  - **AS-path prepend** com route-map (`set as-path prepend 209 209`): torna o AS_PATH de um prefixo mais longo numa das saídas, para que o **tráfego de entrada** desse prefixo prefira a outra saída. Cada router faz o inverso do outro, e ambos anunciam os dois prefixos para haver redundância.
  - route-map com expressões regulares para aceitar **só rotas originadas no AS vizinho**

## Possíveis perguntas
- LS vs DV (mensagens, convergência, robustez, escalabilidade).
- Count-to-infinity: o que é e como split horizon, poison reverse e triggered updates ajudam.
- Porque é que o RIP só serve redes pequenas?
- Métrica composta do IGRP/EIGRP: como se agrega cada parâmetro ao longo do caminho?
- O que é o DUAL e a topology table?
- Áreas OSPF, tipos de router, stub vs totally stubby, tipos de LSA, papel do DR.
- Calcula custos OSPF (10⁸/BW).
- eBGP vs iBGP; full mesh vs route reflector; NEXT_HOP no eBGP vs iBGP.
- Mensagens BGP; keepalive/hold time; como controlar o tráfego de entrada com AS-path prepend.
- Interpretar `[120/1]`, `[110/74]`, `O IA`, `O E2`.
