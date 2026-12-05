# T01 — QoS em Redes IP: motivação, requisitos, QoS / QoE / QoP

## 1. O que é QoS
- **Qualidade de Serviço** = nível de **desempenho e garantia** que a rede tem de satisfazer face aos requisitos do tráfego/serviço.
- Medida por parâmetros: **atraso, perda, largura de banda, disponibilidade, tempo mínimo entre falhas**, etc.
- Contexto atual: *"everything over IP"* (integração de serviços), *"IP everywhere"* (ubiquidade/convergência), diferenciação de serviços (*context awareness*). Desafios: *keep it simple*, *make it consistent*.

## 2. Porque é que o IP precisa de QoS
- Redes IP: **datagramas, sem conexão, best-effort**, simples, robustas e maduras.
- **Limitação:** a qualidade é boa com pouca carga e má com congestão. Quando há congestão, **todo o tráfego sofre por igual** (degradação indiferenciada).
- Congestão é **tolerável** para e-mail/FTP e **intolerável** para voz, tempo-real e serviços interativos.

## 3. Classificação das aplicações
| Tipo | Exemplos | Requisitos |
|---|---|---|
| **Tempo-real rígido (hard RT)** | VoIP, emulação de circuito | atraso/jitter apertados; não se adaptam |
| **Tempo-real adaptativo (soft RT)** | streaming A/V, videoconferência adaptativa | largura de banda mínima + limites de atraso/jitter |
| **Elásticas / tolerantes** | FTP, SSH, e-mail (TCP) | muita largura de banda, várias tolerâncias a atraso/perda |

- Os processos adaptativos têm **limites**: com a infraestrutura saturada, nem as apps adaptativas funcionam, e há apps hard-RT que nunca se adaptam. Por isso a rede precisa de **novas funcionalidades**.
- Kurose (lembrar a tabela): file transfer/e-mail/web → sem perdas, elástico, não sensível ao tempo; áudio/vídeo em tempo-real → tolera perdas, sensível (dezenas de ms); stored A/V → sensível (poucos s); jogos interativos → dezenas de ms.

## 4. Normas / classes
- **ITU-T Y.1541**: define **classes de QoS de rede** com objetivos numéricos para as métricas do Y.1540 (IPTD, IPDV, IPLR, IPER).
- Atraso num sentido (IPTD/OWD), recomendação ITU:
  - **0–150 ms → boa interatividade**
  - **150–400 ms → tolerável**
  - **> 400 ms → má interatividade**
- **RFC 4594** (F. Baker, 2006): configuração das classes de serviço DiffServ por tipo de aplicação.

## 5. Perspetivas sobre QoS
- **"Basta sobredimensionar?"** **Não chega**, porque:
  - a largura de banda continua limitada para muitos utilizadores/ISPs, e os recursos têm de ser usados de forma racional e eficiente;
  - há outros problemas de desempenho, e é preciso **diferenciar**;
  - continuam a aparecer apps exigentes e heterogéneas (GRID, Big Data, multimédia UHD) e o número de utilizadores continua a crescer (Cisco AIR 2018–23: 66% da população online, dispositivos ≈ 3× a população, M2M ≈ metade das ligações, 5G > 10%).
- **Perspetiva consensual:** são precisos **mecanismos de controlo adicionais** que acomodem a heterogeneidade, satisfaçam requisitos diferentes e **garantam os compromissos de QoS**.
- **Motivação dos ISPs:** utilizadores mais exigentes, competitividade e oportunidades de negócio com diferenciação → contratos **SLA / SLS** e taxação de acordo com a QoS.
- **Como?** Novos modelos de serviço, protocolos e mecanismos em toda a pilha TCP/IP (o problema é **ortogonal** à pilha). Fim-a-fim **não há uma solução única**, e por isso é difícil dar garantias fim-a-fim.

## 6. QoE — Quality of Experience
- É a perspetiva do **utilizador**: qualidade percebida, expectativas.
- Definições:
  - CTA: grau de **"delight or annoyance"** do utilizador.
  - QUALINET: resulta do cumprimento das expectativas, tendo em conta a personalidade e o estado do utilizador.
- **MOS (Mean Opinion Score)**: escala **1 (mau) a 5 (excelente)** normalizada pela ITU-T. Originalmente vinha de inquéritos a peritos; hoje é estimado por **métodos objetivos**.
- Modelos objetivos de voz/vídeo:
  - **PESQ**: ITU-T **P.862**
  - **NPESQ**: melhoria do PESQ, com a melhor consistência e linearidade face aos testes subjetivos
  - **POLQA**: sucessor do PESQ, ITU-T **P.863**, com o melhor desempenho
  - **PEVQ**: para vídeo
  - Tendência atual: **modelos de ML que inferem QoE a partir de métricas QoS**
- QoS que afeta a QoE em VoIP: **largura de banda, perda, jitter, latência**.
- **Métricas QoE dos fornecedores de vídeo:**
  - **Startup delay**
  - **Rebuffering ratio** = tempo parado / duração do vídeo. Exemplo: 2 s parado num vídeo de 60 s → **3,3%**
  - **Bitrate** (mais alto = melhor qualidade)
  - **Video playback failure** (token expirado, DRM…)

## 7. QoP
- **QoS** = métricas **operacionais**, transacionais, usadas em decisões em tempo-real.
- **QoE** = métricas de **negócio**, medidas no dispositivo cliente (ferramentas RUM e sintéticas: Conviva, Mux, Bitmovin, Akamai…).
- **QoP** (Akamai: *Quality of Performance*) dá uma **visão unificada** da qualidade de cada componente da cadeia de entrega, relacionada com a QoE.
- Nos slides, QoP é um conceito integrado em 3 eixos:
  1. **Performance**: latência, throughput, jitter, perda
  2. **Perception**: QoE, MOS, fatores de contexto (dispositivo, ambiente, expectativas)
  3. **Protection**: segurança (cifra, integridade, autenticação), disponibilidade/resiliência, privacidade

## Possíveis perguntas
- Porque é que o best-effort não chega? Porque não basta sobredimensionar?
- Distingue aplicações hard-RT, soft-RT e elásticas, e os seus requisitos.
- Diferença entre QoS, QoE e QoP. O que é o MOS e como se obtém hoje?
- Calcula um rebuffering ratio.
- Que limiares de atraso define a ITU para a interatividade?
