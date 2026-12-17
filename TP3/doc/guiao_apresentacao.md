# Guião da apresentação (TP3, Grupo 6)

Apresentação: `doc/apresentacao.html` (abrir no browser; setas ou clique para avançar, **N** mostra estas notas, **F** põe em ecrã inteiro). Também em https://claude.ai/artifact/F9ek315uKPSdwkctbSqHFM.

Divisão: **Orador A** = Ivo (1–3 e 14–15), **Orador B** = João Afonso (4–7), **Orador C** = João Neiva (8–13). Troquem os nomes se quiserem. Total ≈ 14 min.


## 1. QoS com funções de rede virtualizadas — ORADOR A (Ivo) · ~30 s

> Bom dia. Somos o grupo 6 e vamos apresentar o TP3: implementação de mecanismos de QoS com funções de rede virtualizadas.
>
> A ideia é simples: em vez de pôr o QoS dentro de um router dedicado, cada mecanismo é um programa num contentor Docker, e o tráfego atravessa-os em cadeia.
>
> Eu faço a introdução e a topologia, o João Afonso explica a cadeia de VNFs, e o João Neiva mostra os resultados. No fim volto para a discussão e a conclusão.
>

## 2. Metas fixadas na proposta, com o acesso de 10 Mbit/s congestionado — ORADOR A (Ivo) · ~45 s

> Antes de implementar, fixámos na proposta o que a cadeia tinha de garantir quando a ligação de acesso de 10 Mbit/s está congestionada.
>
> Para o VoIP, um atraso num sentido abaixo de 150 ms, que é o limite da recomendação G.114, jitter abaixo de 30 ms e perdas abaixo de 1 %.
>
> Para o vídeo, pelo menos 4 Mbit/s sem perdas.
>
> O best effort fica com o que sobra, e o tráfego não autorizado tem de ser todo descartado logo na primeira VNF.
>
> O enunciado pedia pelo menos três aspetos de QoS; cobrimos os cinco.
>

## 3. Um ISP em Containernet: todos os nós são contentores — ORADOR A (Ivo) · ~1 min

> A topologia imita um ISP. À esquerda, a LAN de clientes com quatro máquinas: VoIP, vídeo, dados e um intruso, que está na mesma LAN que os clientes legítimos.
>
> O tráfego passa pela firewall, pelo classificador e pelo controlo de tráfego, e só depois pela ligação de acesso de 10 Mbit/s, que é o estrangulamento.
>
> Dois routers de borda e um núcleo de 100 Mbit/s com 10 ms de atraso levam-no à LAN de servidores.
>
> Todos os nós são contentores Docker criados pelo topologia.py, em Containernet, numa única VM.
>
> A monitorização vive numa rede de gestão à parte, a tracejado, por isso as métricas nunca passam pelo caminho de dados.
>
> A vnf_tc está a destaque porque é aí que se forma a fila quando há congestionamento. O João Afonso explica porquê.
>

## 4. A ordem fw → cls → tc tem uma razão — ORADOR B (João Afonso) · ~1 min

> A cadeia é firewall, classificador e controlo de tráfego, por esta ordem, e a ordem não é arbitrária.
>
> A firewall vem primeiro para que o tráfego não autorizado seja descartado antes de gastar CPU nas outras VNFs. O classificador vem antes do controlo de tráfego porque o policiamento e as filas decidem pela marca DSCP.
>
> Cada VNF é um salto IP, e o encadeamento faz-se com rotas estáticas: cada uma aponta para a seguinte.
>
> O cadeia.sh faz de orquestrador: up liga as funções pela ordem da cadeia, down desliga-as e estado mostra regras, classes e sondas.
>
> A configuração muda por variáveis de ambiente, sem reconstruir imagens. Por exemplo, TC_MODO=prio troca o agendador em menos de um segundo.
>
> Um detalhe importante: com a cadeia em baixo, as VNFs continuam no caminho e só encaminham. É esse o nosso "sem QoS", por isso a comparação tem sempre o mesmo número de saltos.
>

## 5. Quem entra, e com que marca — ORADOR B (João Afonso) · ~1 min 15 s

> A firewall é uma lista branca nftables com estado e política por omissão drop. Cada fluxo legítimo é definido pelo IP de origem, o IP de destino e a porta. O intruso está na mesma LAN que os clientes, por isso filtrar só pela porta não chegava. Tudo o resto é descartado e contado num contador com nome, que a sonda lê. Há também uma cadeia input que protege a própria VNF: o intruso nem chega à sonda.
>
> O classificador marca o DSCP com três classes DiffServ. VoIP pequeno na gama RTP passa a EF, vídeo a AF41, e o resto a best effort, apagando qualquer marca que o cliente tenha posto.
>
> Tem dois modos. Em nftables, no kernel, por porta e tamanho. Em Python com Scapy, que inspeciona os pacotes e reconhece a voz pelo cabeçalho RTP ou pelo perfil do fluxo: pacotes pequenos com intervalo entre 10 e 60 ms. Isto foi preciso porque o D-ITG não escreve um cabeçalho RTP real.
>
> Se o marcador Scapy morrer, a NFQUEUE tem bypass e os pacotes passam sem marca, em vez de se perderem.
>

## 6. Policiar à entrada, agendar à saída — ORADOR B (João Afonso) · ~1 min

> A vnf_tc faz duas coisas.
>
> À entrada, um token bucket de 1 Mbit/s com rajada de 10 kB policia a classe EF. Sem isto, qualquer fluxo marcado EF podia usar a prioridade para esmagar as outras classes.
>
> À saída, um HTB limita o total a 9,5 Mbit/s, um pouco abaixo dos 10 do acesso. É um truque importante: assim a fila forma-se dentro da VNF, onde o agendador decide quem sai primeiro, e não no buffer do enlace, onde seria uma FIFO.
>
> O EF tem prioridade 0, o vídeo 5 Mbit/s garantidos e o best effort 2, com fq_codel para isolar os fluxos TCP entre si.
>
> O teto do EF é 1,5 e não 1 porque o HTB conta o cabeçalho Ethernet e o police não; com o mesmo valor, o VoIP era limitado duas vezes.
>
> Em alternativa ao HTB, há um modo PRIO de prioridade estrita. Tudo isto é configurável por variáveis de ambiente, o que nos permitiu testar nove configurações de forma automática.
>

## 7. Ver a cadeia ao vivo, e testar cada VNF sozinha — ORADOR B (João Afonso) · ~1 min

> A monitorização é a quarta VNF. Em cada VNF e nos dois routers corre uma sonda, um exporter em Python, que publica na rede de gestão o CPU do contentor, os contadores do nftables e as classes e filas do tc. O Prometheus recolhe-as a cada segundo e o Grafana mostra um dashboard que é provisionado automaticamente.
>
> Aqui está uma execução com QoS: o vídeo nos 4 Mbit/s, o best effort com o resto, e a fila na vnf_tc. Como também monitorizamos r1 e r2, conseguimos confirmar que a fila se forma na VNF e não depois dela.
>
> Como pede o enunciado, cada VNF foi testada isoladamente com tráfego controlado. O testar.sh desliga a cadeia, liga só a VNF em teste, gera o tráfego e verifica o resultado. São 27 verificações, e passam todas.
>
> Agora o João Neiva mostra o que medimos com a cadeia completa.
>

## 8. Nove experiências, todas automáticas — ORADOR C (João Neiva) · ~1 min

> Para avaliar a cadeia corremos nove experiências, todas a partir do experiencias.sh, que põe a cadeia no estado certo antes de cada uma.
>
> As E0 a E5 são as da proposta: linha de base, a mistura completa sem e com QoS, um núcleo degradado com perdas e atraso, o ataque do intruso, e a comparação de agendadores e pesos.
>
> Acrescentámos quatro que o enunciado pedia e a proposta não cobria: latência em função da carga, o policiamento perante um fluxo EF abusivo, falhas a meio da execução, e o custo de cada VNF.
>
> O VoIP é gerado com D-ITG, que mede o atraso num sentido; isto é fiável porque todos os contentores partilham o relógio da mesma VM. Vídeo e dados usam iperf3.
>
> As campanhas principais têm 5 repetições de 60 s, e os gráficos mostram a média com intervalo de confiança a 95 %.
>

## 9. 97,6 ms → 10,3 ms — ORADOR C (João Neiva) · ~30 s

> O resultado principal cabe num número. Com a mistura completa e sem QoS, o VoIP partilha uma única fila FIFO com o vídeo e quatro fluxos TCP e o atraso sobe para 97,6 ms.
>
> Ainda cumpre a meta dos 150 ms, mas só à justa: dois terços do orçamento gastos antes de o tráfego sair da rede de acesso.
>
> Com a cadeia ativa, a fila passa para a vnf_tc, o VoIP vai à frente e volta aos 10,3 ms, que é praticamente o atraso do núcleo.
>

## 10. Com QoS, todas as metas se cumprem — ORADOR C (João Neiva) · ~1 min 15 s

> Esta tabela tem os números das metas. Com a mistura misto, mesmo sem QoS as metas cumprem-se à justa. Com QoS, o jitter desce de 5,5 para 0,12 ms e o vídeo tem os 4 Mbit/s sem perdas.
>
> O ataque é onde a diferença é decisiva. O intruso envia 20 Mbit/s de UDP e faz um varrimento de portas. Sem QoS esmaga a ligação: o VoIP perde 14 % e o vídeo 77 %.
>
> Com a cadeia, a firewall descarta-o todo e os resultados ficam iguais aos do misto.
>
> A última coluna é interessante: com o QoS ativo mas sem firewall, o HTB continua a proteger o VoIP e o vídeo, porque o intruso cai na classe best effort. Quem paga é o TCP, que desce de 5,3 para 4,2 Mbit/s, e ainda chegam 1,26 Mbit/s do intruso ao servidor. Só a firewall o corta a zero.
>
> No núcleo degradado, a E3, o QoS não remove as perdas do próprio núcleo: só resolve a parte do problema que acontece no acesso.
>

## 11. Com QoS, o VoIP fica plano em toda a gama — ORADOR C (João Neiva) · ~45 s

> O enunciado pedia gráficos de latência em função da carga. Aqui variamos a carga UDP best effort de 2 a 13 Mbit/s.
>
> Sem QoS, o atraso do VoIP fica nos 10 ms até 9 Mbit/s e salta para 111 ms aos 10 Mbit/s, quando a carga passa a capacidade do acesso. O salto é o tempo de esvaziar o buffer cheio do tbf, e fica igual a 11 e 13 Mbit/s porque a fila já está no máximo.
>
> Com QoS, o VoIP fica plano, entre 10,25 e 10,37 ms, em toda a gama e sem perdas: a carga vai para a classe best effort e nunca atrasa o EF.
>

## 12. O policiamento protege as classes, não os fluxos — ORADOR C (João Neiva) · ~1 min

> Na E6, o h_voip envia, além do VoIP legítimo, 6 Mbit/s marcados EF: um fluxo prioritário mal comportado.
>
> Com prioridade estrita e sem policiamento, o abusivo passa quase todo. O vídeo cai para 1,5 Mbit/s, o TCP para 0,8 e o ping, na banda best effort, chega a 14,5 segundos de RTT.
>
> Com policiamento, o abusivo fica em 0,85 Mbit/s e o vídeo volta aos 4. No HTB, o teto da classe EF já o limita mesmo sem policiamento.
>
> Mas há um preço: o policiamento é por classe, por isso o VoIP legítimo partilha o token bucket com o abusivo e perde 93 % dos pacotes. Protege as classes, não os fluxos dentro da mesma classe. Um policiamento por fluxo resolveria isto, à custa de mais estado na VNF.
>
> Na E5, a comparação de agendadores, o HTB por omissão e o PRIO dão ambos os 4 Mbit/s ao vídeo; o PRIO acrescenta 0,6 ms ao VoIP.
>

## 13. Recupera depressa e custa pouco — ORADOR C (João Neiva) · ~1 min

> Testámos duas falhas a meio da execução. Se o marcador Scapy morre, a NFQUEUE tem bypass: os pacotes passam sem marca e ninguém perde nada. Se a ligação entre o classificador e o controlo de tráfego cai 5 segundos, que é o gráfico da esquerda, o VoIP e o vídeo recuperam logo no segundo seguinte, e o TCP em cerca de 4 segundos, por causa do timeout de retransmissão.
>
> À direita, o custo. Sem carga, a firewall e o classificador em nftables não acrescentam nada mensurável, e a vnf_tc acrescenta meio milissegundo. O classificador em Scapy é outra história: gasta 48 % de CPU a 1000 pacotes por segundo e satura entre 6000 e 7000, com o atraso do VoIP a saltar para 221 ms.
>
> A conclusão prática: a marcação em massa tem de ficar no kernel.
>
> Passo agora ao Ivo para a discussão.
>

## 14. VNFs face a equipamento dedicado — ORADOR A (Ivo) · ~1 min 15 s

> O enunciado pede para discutir as VNFs face às abordagens não virtualizadas.
>
> A maior vantagem que vimos foi a flexibilidade. Trocar o agendador, mudar os pesos, desligar o policiamento ou passar o classificador do kernel para Python foi sempre uma variável de ambiente, aplicada em menos de um segundo. Foi isso que nos deixou correr nove configurações de forma automática. Num router dedicado, cada mudança é configuração de um equipamento, e uma função nova, como a inspeção por perfil de voz, depende do fabricante.
>
> O preço é a sobrecarga: com nftables e tc no kernel é desprezável, mas quando a função sai do kernel, como o Scapy, o custo aparece e satura.
>
> Uma lição que não esperávamos: medir o custo de VNFs em contentores é difícil, porque o trabalho de rede corre em softirq no kernel partilhado e não aparece no CPU do contentor.
>
> Quanto à escalabilidade, tudo corre numa VM e em série. Para débitos maiores seria preciso replicar VNFs e distribuir os fluxos, por exemplo com OpenFlow, mantendo cada fluxo na mesma réplica por causa do estado da firewall.
>

## 15. Os cinco aspetos de QoS, cada um numa VNF, e as metas cumpridas — ORADOR A (Ivo) · ~45 s

> Em resumo: implementámos uma cadeia de VNFs que cobre os cinco aspetos de QoS do enunciado, com orquestração por scripts, testes isolados de cada função e uma bateria de experiências reprodutível.
>
> Com congestionamento, a cadeia cumpre todas as metas: o VoIP fica nos 10,3 ms contra 97,6 sem QoS, o vídeo mantém os 4 Mbit/s sem perdas e o tráfego do intruso é todo descartado na primeira VNF.
>
> Como trabalho futuro ficam a classificação por aprendizagem automática, que o marcador.py já prepara porque calcula o tamanho e o intervalo entre pacotes de cada fluxo, o policiamento por fluxo e o encadeamento por OpenFlow.
>
> O código, os dados e o relatório estão no repositório, e o vídeo de demonstração está no link. Obrigado, ficamos para perguntas.
