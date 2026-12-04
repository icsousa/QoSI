# Como pôr tudo a correr para gravar o vídeo

O que se diz em cada parte está no `doc/guiao_video.md`. Este ficheiro diz como pôr tudo a correr: por que ordem, o que deve aparecer e o que fazer se algo correr mal.

Tudo corre a partir do clone limpo na VM, **`~/QoSI_limpo/TP3`**. A pasta antiga `~/QoSI` tem o histórico de commits antigo: não usar, e não fazer `git pull` nela.

---

## 1. Preparar (uns 5 minutos, antes de gravar)

**a) Ligar a VM** no VirtualBox e fazer login.

**b) No Mac, abrir um terminal com SSH e o túnel do Grafana** (fica aberto a gravação toda):
```bash
ssh -L 3000:localhost:3000 qosi
cd ~/QoSI_limpo/TP3
```

**c) Ver se a topologia está a correr:**
```bash
tmux ls                # deve aparecer "topo: 1 windows"
sudo docker ps -q | wc -l    # deve dar 13
```
Se não aparecer o `topo` (por exemplo, depois de reiniciar a VM), arrancá-la:
```bash
source ~/containernet/venv/bin/activate
sudo -E env PATH=$PATH mn -c                  # limpa restos de uma execução anterior
tmux new -d -s topo "bash -c 'source ~/containernet/venv/bin/activate && cd ~/QoSI_limpo/TP3 && sudo -E env PATH=\$PATH python3 topologia.py'"
```
Esperar até `sudo docker ps -q | wc -l` dar 13 (cerca de 30 s). Para ver a consola da topologia: `tmux attach -t topo` (sair sem a parar: `Ctrl+B` e depois `D`).

**d) Pôr a cadeia em baixo**, para a mostrar a subir na Parte 2:
```bash
sudo ./vnfs/cadeia.sh down
```

**e) Ecrã:**
- Letra grande no terminal (`Cmd +`).
- Notificações desligadas.
- Abertos numa janela à parte: os PNG de `resultados/graficos/` e a Figura 1 do `doc/relatorio.pdf`.
- O browser só abre o Grafana (`http://localhost:3000`) depois do `cadeia.sh up` da Parte 2, porque é aí que a `vnf_mon` arranca.

---

## 2. Comandos durante a gravação, por ordem

| Parte | Comando (no terminal do Mac, dentro da VM) | O que deve aparecer | Tempo |
| --- | --- | --- | --- |
| 1 | `sudo docker ps --format '{{.Names}}' \| sort` | 13 nomes `mn.*` (hosts, VNFs, r1, r2) | imediato |
| 2.1 | `cat vnfs/fw/regras.nft` | as regras; descer até `lista_branca` | — |
| 2.2 | `cat vnfs/cls/regras.nft` | as três regras de marcação DSCP | — |
| 2.3 | `sudo ./vnfs/cadeia.sh up` | cada VNF a ativar, por ordem: fw, cls, tc, mon | ~10 s |
| 2.4 | `sudo ./vnfs/cadeia.sh estado` | regras, classes HTB da `vnf_tc` (1:10, 1:20, 1:30) e alvos do Prometheus | ~5 s |
| 2.5 | `sudo TC_MODO=prio ./vnfs/cadeia.sh up tc` | a `vnf_tc` passa a PRIO | ~2 s |
| 2.5 | `sudo ./vnfs/cadeia.sh up tc` | volta ao HTB | ~2 s |
| 3 | `sudo ./vnfs/testar.sh fw` | no fim, "11 passaram, 0 falharam" | ~1 min (acelerar ou cortar na edição) |
| 3 | `sudo ./vnfs/cadeia.sh up` | o teste desliga a cadeia; isto volta a ligá-la | ~10 s |

**Antes da Parte 4, no browser:** abrir `http://localhost:3000`, dashboard "QoSI TP3 — cadeia de VNFs". No canto superior direito, intervalo "Last 5 minutes" e atualização "5s".

| Parte | Comando | O que deve aparecer | Tempo |
| --- | --- | --- | --- |
| 4.1 | `sudo ./vnfs/cadeia.sh down fw cls tc` | fw, cls e tc só a encaminhar (a mon continua) | ~5 s |
| 4.1 | `sudo ./trafego/run_cenario.sh misto demo-semqos 40` | no fim, o resumo: VoIP com `atraso_ms` perto de 100 | ~1 min |
| 4.2 | `sudo ./vnfs/cadeia.sh up` | a cadeia volta | ~10 s |
| 4.2 | `sudo ./trafego/run_cenario.sh misto demo-comqos 40` | no Grafana, o vídeo nos 4 Mb/s e o BE com o resto; no resumo, VoIP com `atraso_ms` perto de 10 | ~1 min |
| 4.3 | `sudo ./trafego/run_cenario.sh ataque demo-ataque 30` | no painel "vnf_fw: pacotes por regra", a série `bloqueado` a subir para ~1800 p/s | ~50 s |

Valores de referência (as médias das experiências): VoIP 97,6 ms sem QoS e 10,3 ms com QoS. Numa execução de 40 s ao vivo, os números podem variar uns milissegundos.

Parte 5: só os PNG de `resultados/graficos/`, sem comandos.

---

## 3. Se algo correr mal

| Problema | O que fazer |
| --- | --- |
| `>> já feita: misto_demo-…` e a execução não corre | Essa etiqueta já foi usada (por exemplo, numa tomada anterior). Usar outra (`demo-comqos2`) ou repetir com `sudo REFAZER=1 ./trafego/run_cenario.sh …` |
| O browser não abre `localhost:3000` | A `vnf_mon` só arranca com `cadeia.sh up`. Confirmar também que o SSH foi aberto com `-L 3000:localhost:3000`. Se o Mac disser que a porta está ocupada, fechar outros SSH abertos para a VM. |
| Painéis do Grafana vazios | Verificar o intervalo ("Last 5 minutes"). O Prometheus demora uns segundos a mostrar dados depois do `cadeia.sh up`. |
| Uma execução fica presa | `Ctrl+C`. A pasta fica incompleta e é posta de lado na execução seguinte com a mesma etiqueta. |
| `sudo docker ps -q \| wc -l` não dá 13 | Parar a topologia (`tmux attach -t topo`, escrever `exit`), correr `sudo -E env PATH=$PATH mn -c` e arrancá-la outra vez (passo 1c). |
| Uma tomada saiu mal | Repetir só essa parte. Para o estado de partida da Parte 4: `sudo ./vnfs/cadeia.sh up`. |

---

## 4. Depois de gravar

```bash
sudo rm -rf resultados/*_demo-*        # as execuções da demonstração não ficam nos resultados
```
- Publicar o vídeo (YouTube "não listado" ou Vimeo).
- Pôr o link no `doc/relatorio.tex`, no lugar de `\pend{link do YouTube/Vimeo}`, e recompilar no Mac: `cd doc && latexmk -pdf relatorio.tex`.
- Para desligar tudo: `tmux attach -t topo`, escrever `exit`, e desligar a VM.
