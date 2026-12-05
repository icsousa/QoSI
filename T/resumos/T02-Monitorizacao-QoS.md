# T02 — Network QoS Monitoring

## 1. Para que serve monitorizar
- Acompanhar os níveis de QoS e de desempenho
- Verificar o **cumprimento de SLAs**
- Dar **feedback** aos mecanismos de controlo de tráfego
- Desencadear **recuperação** da rede
- Em geral, suportar **Traffic Engineering (TE)**: aplicar tecnologia e princípios científicos à **medição, caracterização, modelação e controlo** do tráfego Internet. A TE está ligada à avaliação de desempenho e à otimização de redes IP operacionais.

## 2. Normalização das métricas
- **IETF IPPM** (IP Performance Metrics WG): RFCs de métricas e **OWAMP** (RFC 4656). O OWAMP é um protocolo de medição ativa *one-way* que garante interoperabilidade entre vendors e implementações.
- **ITU-T SG13**:
  - **Y.1540**: parâmetros de desempenho da transferência de pacotes IP
  - **Y.1541**: objetivos numéricos (NI-NI) para esses parâmetros, organizados em **classes de QoS IP** (os slides dizem 6)

## 3. One-way vs two-way
- Métricas **one-way** são mais **precisas e úteis**: os caminhos são **assimétricos**, a alocação de recursos difere entre sentidos e as filas comportam-se de forma diferente em cada direção.
- Problema do one-way: precisa de **sincronização de relógios**.

## 4. Tipos de métricas
- **Singleton**: uma instância atómica
- **Sample**: conjunto de singletons
- **Statistical**: estatísticas sobre um sample (média, mediana, máx, mín, percentil, percentil inverso)
- Daqui surgem as **séries temporais**

## 5. Métricas principais
**Largura de banda**
- **Capacity**: débito máximo do link/hop/path
- **Available bandwidth**: capacidade disponível tendo em conta a carga atual (varia no tempo)
- **Bulk Transfer Capacity (BTC)**: taxa média de longo prazo de uma conexão TCP (≈ goodput)
- Afetada por: link mais lento do caminho, congestão nos nós, débito dos equipamentos, prioridade no escalonamento

**Atraso — OWD / IPTD**
- Tempo desde o **1.º bit sair da fonte** até ao **último bit chegar ao destino**
- Afetado por propagação (distância, n.º e tipo de equipamentos), carga, débito dos links e tamanho do pacote
- Valor positivo, ou **indefinido** se o pacote não chegar num tempo razoável
- **Problema principal: sincronização de relógios**

**Variação de atraso — IPDV (jitter)**
- Diferença entre OWDs (consecutivos ou não). O IETF e a ITU divergem: o IETF usa pacotes consecutivos, a ITU compara com um valor de referência.
- Serve para dimensionar **playout buffers** (pelo ipdv máximo) e para ver a dinâmica das filas
- Pode ser **positivo, zero, negativo ou indefinido**
- **Não precisa de sincronização** (os offsets dos relógios cancelam-se)

**Perda — OWPL / IPLR**
- IPLR = **pacotes perdidos / pacotes enviados**
- Causas: filas saturadas por congestão; descarte intencional por AQM
- Conta como perdido: (i) chegou depois do limite temporal, (ii) chegou corrompido, (iii) falhou o reassembly
- Também existem **IP Error Ratio** e **IP Spurious Ratio**
- **One-way Loss Pattern (RFC 3357)**:
  - **Loss distance**: diferença de números de sequência entre duas perdas sucessivas. Exemplo: perdas nos pacotes 20 e 50 → distância 30.
  - **Loss period**: começa quando f(Pi)=1 e f(Pi−1)=0, ou seja, em cada "rajada" de perdas. Exemplo: `rrrxrrxxxrxrrxxx` tem **4 períodos de perda** (começam em P3, P6, P10, P13).
  - Exemplo do RFC: perdas em 2, 5, 7, 9, 10
    - Distâncias: 0 (primeira perda), 3, 2, 2, 1
    - Contador de períodos: 1, 2, 3, 4, **4** (o 10 é consecutivo ao 9, logo continua o mesmo período)
  - O padrão de perdas é relevante para voz/vídeo e para o TCP.

**Disponibilidade (Y.1540)**
- Uma porção da rede está **disponível** num intervalo de observação se **IPLR < c1** (ex.: intervalo de 5 min, c1 = 0,75)
- O **IPLR é o único parâmetro de decisão**
- Percentagem de disponibilidade / indisponibilidade

## 6. Características de um sistema de monitorização
**Centralizado vs distribuído**
- **Centralizado**: dados enviados para um servidor central. Dá uma visão integrada e consistente, mas tem **problemas de escalabilidade**.
- **Distribuído**: processamento local em cada ponto de medição (MP) ou no recetor de cada par de MPs. Exige **mais coordenação**.

**Vantage points**: onde se observa o tráfego determina **o que se vê** e com que granularidade.
- Escolher vantage points tem 3 passos: obter o mapa da rede, identificar os vantage points possíveis e escolher a cobertura ótima.
- O objetivo é equilibrar **cobertura completa** com **não afogar em dados redundantes**. Nenhum sensor cobre tudo, e sensores sobrepostos veem o mesmo tráfego duas vezes.
- **SPAN / port mirroring**: o switch copia tráfego de portas/VLANs para uma porta de análise. É barato, mas **pode descartar pacotes com carga alta**.
- **Network TAP**: hardware **inline e passivo** que faz uma cópia **completa e exata** do tráfego.

**Offline vs online**
- **Offline**: decisões de longo prazo, visão geral, accounting, diagnóstico; lida com grandes volumes de dados
- **Online** (tempo real ou quase): feedback de curto/médio prazo ao routing e ao policing; tem de ser **pouco intrusivo**

**Ativa vs passiva**
| | Ativa | Passiva |
|---|---|---|
| Como | injeta **probes** (n.º de sequência, timestamp, IDs dos nós) | observa o **tráfego real** |
| Vantagem | versátil, estimação de QoS fácil (nó ou edge-to-edge) | **não intrusiva** |
| Desvantagem | **overhead** do probing pode perturbar a rede; é preciso escolher padrões de prova eficientes | aplicabilidade limitada e **volume de dados** grande; edge-to-edge exige combinar medidas hop-by-hop (processamento e sincronização difíceis) |
| Exemplos | ping, OWAMP | SNMP, NetFlow, tcpdump, Wireshark, NeTraMet, placas DAG |

Também se distingue monitorização **hop-by-hop** de **edge-to-edge**.

## 7. Desafios atuais
"A QoS melhora, mas a nossa capacidade de medir piora":
- Identificar o protocolo pelo **número de porta** é pouco fiável
- **Encriptação** (TLS) esconde o payload → classificação de tráfego com **AI/ML**
- Links de **alto débito** produzem volumes enormes de dados para analisar e guardar
- Necessidade de **tempo real** com carga de processamento elevada

## 8. Reduzir o overhead da medição
| | Filtragem | Agregação | Amostragem |
|---|---|---|---|
| O que faz | seleciona um subconjunto (ex.: bloco IP, porta 80) | agrupa tráfego relacionado (ex.: por serviço) | sub-seleciona (aleatória, determinística, adaptativa, 1-em-n) |
| Precisão | exata | exata | **aproximada** |
| Generalidade | restrita, critério definido a priori | restrita, definida a priori | **geral** |
| Processamento | filtro aplicado a cada objeto | atualização de tabela para cada objeto | só a decisão de amostrar |
| Memória | nenhuma | um bin por valor de interesse | nenhuma |

- Estas técnicas podem combinar-se. A agregação é a passagem da monitorização ao pacote para a monitorização por **fluxo**.
- IETF **PSAMP**: amostragem de pacotes.

## 9. Pacote vs fluxo
**Packet monitoring** (tcpdump, Tstat)
- Recolhe pacotes passivamente; pode filtrar por IP, protocolo ou porta, e guardar só os primeiros *n* bytes (**snaplen**):
  - IP = 20 B
  - IP+UDP = 28 B
  - IP+TCP = 40 B
- ✅ Granularidade máxima, principal fonte de informação de aplicação
- ❌ Caro, volume enorme, difícil em redes grandes e links rápidos, difícil reconstruir a informação de aplicação

**Flow measurement** (NetFlow, IPFIX)
- **Fluxo**: pacotes com os mesmos IP/portas de origem e destino, protocolo, ToS e interfaces, **próximos no tempo** (espaçamento máximo, ex.: 15 ou 30 s)
- **Flow cache**: calcula-se uma chave por pacote (concatenação dos campos), e cada entrada guarda bytes, pacotes, início e fim
- **Remoção de entradas da cache**:
  - **timeout de inatividade** (ex.: 60 s sem pacotes)
  - **cache cheia** (substituição)
  - **fluxos longos** (ex.: 30 min), senão as estatísticas nunca ficam disponíveis e os contadores fazem overflow
- IETF **IPFIX**: distinção de fluxos, metering (amostragem, timestamps, timeouts), exportação (modelo de informação, fiabilidade, confidencialidade, anonimização)
- ✅ Menos volume que packet traces, overhead controlável com agregação e amostragem
- ❌ CPU e memória da cache, perda do timing fino e da informação por pacote, suporte desigual entre vendors

## Possíveis perguntas
- Porque são preferíveis métricas one-way? Que problema trazem?
- Define OWD, IPDV e IPLR. Qual delas não precisa de sincronização e porquê?
- Calcula loss distance e loss periods para uma sequência de pacotes recebidos (r) e perdidos (x).
- Medição ativa vs passiva; centralizada vs distribuída; online vs offline.
- SPAN vs TAP. O que é um vantage point?
- Filtragem vs agregação vs amostragem (precisão, memória).
- Packet vs flow monitoring. Porque se removem entradas da flow cache?
