# Guião do vídeo de demonstração (TP3, Grupo 6)

Duração alvo: **8 minutos** (o enunciado pede 5 a 10). O enunciado pede: apresentação da configuração, da cadeia de VNFs e das principais experiências. Publicar no YouTube (pode ser "não listado") ou no Vimeo e pôr o link no resumo do relatório (`doc/relatorio.tex`, a seguir a "Vídeo de demonstração").

Cada parte tem um orador (A, B ou C): distribuam como quiserem. Os tempos de espera (testes, execuções) cortam-se na edição ou aceleram-se.

---

## Antes de gravar

1. Na VM, a topologia a correr a partir de `~/QoSI_limpo/TP3` (ver `doc/como_gravar_video.md`, passo 1).
2. No Mac, outro terminal (terminal 2) com SSH para a VM e o túnel para o Grafana:
   ```bash
   ssh -L 3000:localhost:3000 qosi        # ou: ssh -p 2222 -L 3000:localhost:3000 <utilizador>@localhost
   cd ~/QoSI_limpo/TP3
   ```
3. Cadeia em baixo, para a mostrar a subir: `sudo ./vnfs/cadeia.sh down`.
4. Browser em `http://localhost:3000` (só abre depois do passo 3 da Parte 2, quando a `vnf_mon` arranca).
5. Letra grande no terminal (Cmd +), browser em ecrã inteiro, notificações desligadas.
6. Ter abertos os gráficos de `resultados/graficos/` e a Figura 1 do relatório (topologia).
7. Usar etiquetas `demo-*` nas execuções ao vivo, uma diferente por execução (com a mesma etiqueta, a segunda é saltada como "já feita"). As pastas `*_demo-*` não entram nos agregados.

Passo a passo dos comandos, com o que esperar e o que fazer se algo falhar: `doc/como_gravar_video.md`.

---

## Parte 1 — Introdução e topologia (0:00–1:15) · Orador A

**Ecrã:** título (nomes e números), depois a Figura 1 do relatório.

> "Somos o grupo 6. O objetivo do trabalho é implementar QoS com funções de rede virtualizadas: cada mecanismo de QoS é um contentor Docker, e o tráfego atravessa-os em cadeia antes de chegar ao estrangulamento da rede."

> "A topologia imita um ISP. À esquerda, a LAN de clientes com quatro máquinas: VoIP, vídeo, dados e um intruso. O tráfego passa pela firewall, pelo classificador e pelo controlo de tráfego, e depois por uma ligação de acesso de 10 Mbit/s, que é o estrangulamento. Dois routers e um núcleo de 100 Mbit/s com 10 ms levam-no à LAN de servidores. A monitorização está numa rede de gestão à parte e não toca no caminho de dados."

**Terminal 2:** `sudo docker ps --format '{{.Names}}' | sort` — mostrar que todos os nós são contentores.

---

## Parte 2 — A cadeia de VNFs (1:15–3:15) · Orador B

**Terminal 2**, comando a comando, comentando cada um:

1. `cat vnfs/fw/regras.nft` (descer até à `lista_branca`)
   > "A firewall é uma lista branca nftables com estado: cada fluxo legítimo tem IP de origem, IP de destino e porta. O intruso está na mesma LAN, por isso filtrar só pela porta não chegava. Tudo o resto é descartado e contado."
2. `cat vnfs/cls/regras.nft`
   > "O classificador marca o DSCP: VoIP pequeno na gama RTP passa a EF, vídeo a AF41, o resto a best effort. Há um segundo modo, em Python com Scapy, que inspeciona os pacotes e reconhece a voz pelo cabeçalho RTP ou pelo perfil do fluxo."
3. `sudo ./vnfs/cadeia.sh up`
   > "O cadeia.sh é o nosso orquestrador: ativa as VNFs pela ordem da cadeia. Primeiro a firewall, para o tráfego não autorizado não gastar recursos nas seguintes; depois o classificador, porque o controlo de tráfego decide pela marca DSCP."
4. `sudo ./vnfs/cadeia.sh estado` (parar nas classes HTB da `vnf_tc`)
   > "Na vnf_tc, um token bucket de 1 Mbit/s policia o EF à entrada, e à saída um HTB a 9,5 Mbit/s, abaixo dos 10 do acesso, para a fila se formar aqui, onde o agendador decide: o EF tem prioridade, o vídeo 5 Mbit/s garantidos e o best effort 2, com fq_codel."
5. `sudo TC_MODO=prio ./vnfs/cadeia.sh up tc` e logo a seguir `sudo ./vnfs/cadeia.sh up tc`
   > "Trocar o agendador de HTB para prioridade estrita é uma variável de ambiente e demora menos de um segundo. Esta flexibilidade é a grande vantagem das VNFs."

---

## Parte 3 — Testes isolados (3:15–3:45) · Orador B

**Terminal 2:** `sudo ./vnfs/testar.sh fw` (gravar antes ou acelerar; mostrar o fim, "11 passaram, 0 falharam").

> "Cada VNF foi testada isoladamente com tráfego controlado, como pede o enunciado: 27 verificações ao todo. Aqui a firewall: o tráfego legítimo passa, o UDP e o varrimento de portas do intruso são descartados, e o intruso nem chega à própria VNF."

No fim: `sudo ./vnfs/cadeia.sh up` (o teste desliga a cadeia).

---

## Parte 4 — Monitorização ao vivo: sem QoS vs. com QoS (3:45–6:00) · Orador C

**Browser:** Grafana, dashboard "QoSI TP3", intervalo "Last 5 minutes", atualização de 5 s.

1. Sem QoS (a monitorização fica ligada, só as três VNFs do caminho param):
   ```bash
   sudo ./vnfs/cadeia.sh down fw cls tc
   sudo ./trafego/run_cenario.sh misto demo-semqos 40
   ```
   **Ecrã:** Grafana durante a execução (painel "Fila (backlog) na vnf_tc": é a fila única do tbf); no fim, o resumo no terminal, onde aparece o `atraso_ms` do VoIP (o atraso vem do D-ITG, não está no Grafana).
   > "Sem QoS, as VNFs só encaminham. O VoIP, o vídeo e quatro fluxos TCP disputam os 10 Mbit/s numa única fila, que se vê aqui a encher: no resumo, o atraso do VoIP sobe para perto de 100 ms."
2. Com QoS:
   ```bash
   sudo ./vnfs/cadeia.sh up
   sudo ./trafego/run_cenario.sh misto demo-comqos 40
   ```
   **Ecrã:** painéis "Débito à saída da vnf_tc por classe" e "Fila (backlog) na vnf_tc"; no fim, o `atraso_ms` no resumo do terminal.
   > "Com a cadeia ativa, cada classe recebe o que lhe cabe: o vídeo mantém os 4 Mbit/s, o best effort fica com o resto e o VoIP volta aos 10 ms do núcleo. A fila forma-se na vnf_tc, e o Grafana mostra-o em tempo real, porque o Prometheus recolhe as sondas de cada VNF e dos routers a cada segundo."
3. Ataque (opcional se o tempo apertar):
   ```bash
   sudo ./trafego/run_cenario.sh ataque demo-ataque 30
   ```
   **Ecrã:** painel "vnf_fw: pacotes por regra" (a série `bloqueado` a subir).
   > "O intruso envia 20 Mbit/s e faz um varrimento de portas: tudo é descartado na primeira VNF, e as outras classes nem dão por ele."

---

## Parte 5 — Principais resultados (6:00–7:45) · Orador A

**Ecrã:** os PNG de `resultados/graficos/`, um de cada vez (15–20 s cada). Os números dizem-se com os resultados finais do relatório.

1. `comparacao_e0_e4.png` — "Cinco repetições de 60 s por cenário, com intervalo de confiança a 95 %. Com a mistura completa, o atraso do VoIP desce de 98 para 10 ms; no ataque, sem QoS o vídeo perde 77 %, com QoS não perde nada."
2. `carga_latencia.png` — "Latência em função da carga: sem QoS, o atraso do VoIP dispara quando a carga passa a capacidade; com QoS fica plano em toda a gama."
3. `e6_policiamento.png` — "Um fluxo abusivo marcado EF: com prioridade estrita e sem policiamento, esmaga o best effort; o policiamento protege as outras classes, mas é por classe, por isso o VoIP legítimo também perde pacotes."
4. `falha_marcador.png` ou `falha_ligacao.png` — "Falhas a meio da execução: se o marcador Scapy morre, os pacotes passam sem marca e ninguém perde nada; se a ligação cai 5 segundos, o VoIP e o vídeo recuperam no segundo seguinte e o TCP em cerca de 4 segundos."
5. `custo_classificador.png` — "O custo: no kernel, cada VNF acrescenta microssegundos; o classificador em Python satura entre 6000 e 7000 pacotes por segundo. A marcação em massa tem de ficar no kernel."

---

## Parte 6 — Conclusão (7:45–8:15) · Orador C

> "Cobrimos os cinco aspetos de QoS: classificação, controlo de acesso, policiamento, agendamento e monitorização, cada um como VNF, com orquestração por scripts e experiências reprodutíveis. O código, os dados e o relatório estão no repositório. Obrigado."

**Ecrã:** link do repositório e nomes.

---

## Depois de gravar

- Apagar as pastas da demonstração: `sudo rm -rf resultados/*_demo-*`.
- Pôr o link no relatório e recompilar (`cd doc && latexmk -pdf relatorio.tex`).
