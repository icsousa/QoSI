#!/usr/bin/env bash
# TP3 QoSI — gera um cenário de tráfego sobre a topologia em execução.
#
# Uso:  sudo ./trafego/run_cenario.sh <mistura> [etiqueta] [duracao_s]
#
#   mistura   base       VoIP + ping, sem carga                         (E0, custo da cadeia)
#             misto      VoIP + vídeo + dados                           (E1/E2/E5, falhas)
#             ataque     misto + intruso (UDP 20 Mbit/s + scan)         (E4)
#             degradado  misto com netem no núcleo, nos dois sentidos   (E3)
#             carga      VoIP + ping + UDP best effort a CARGA Mbit/s   (latência vs. carga)
#             abuso      misto + fluxo EF abusivo do h_voip, ABUSO Mbit/s (E6: policiamento)
#             pps        só UDP do h_voip na gama VoIP, PPS pacotes/s   (custo do classificador)
#   etiqueta  estado da cadeia, só para nomear resultados (ex.: semqos, comqos, e5-prio)
#   duracao_s duração dos fluxos medidos (omissão: 60)
#
# Variáveis de ambiente:
#   CARGA=6         Mbit/s de UDP best effort (mistura carga)
#   ABUSO=6         Mbit/s do fluxo EF abusivo, pacotes de 160 B (mistura abuso)
#   PPS=1000 PPS_TAMANHO=64   pacotes/s e bytes de payload (mistura pps, precisa do D-ITG)
#   FALHA=marcador|ligacao    injeta uma falha a meio da execução:
#       marcador  mata o marcador.py da vnf_cls (modo scapy) e volta a arrancá-lo
#       ligacao   perde 100 % dos pacotes entre a vnf_cls e a vnf_tc
#   FALHA_INICIO (omissão: duracao/3) e FALHA_DURACAO (omissão: 10), em segundos
#
# Resultados em resultados/<mistura>_<etiqueta>_<data>/ + resumo.csv
# (nas misturas carga e pps a pasta leva o valor: carga6_..., pps1000_...)
set -euo pipefail

MIX=${1:?"mistura: base | misto | ataque | degradado | carga | abuso | pps"}
TAG=${2:-semqos}
DUR=${3:-60}

case "$MIX" in
  base|misto|ataque|degradado|abuso) NOME=$MIX ;;
  carga) CARGA=${CARGA:-6}; NOME="carga${CARGA}" ;;
  pps)   PPS=${PPS:-1000};  NOME="pps${PPS}" ;;
  *) echo "mistura inválida: $MIX"; exit 1 ;;
esac
[[ "$TAG" != *_* ]] || { echo "a etiqueta não pode ter '_' (usar '-')"; exit 1; }
FALHA=${FALHA:-}
case "$FALHA" in ''|marcador|ligacao) ;; *) echo "FALHA inválida: $FALHA (marcador|ligacao)"; exit 1 ;; esac
FALHA_INICIO=${FALHA_INICIO:-$((DUR / 3))}
FALHA_DURACAO=${FALHA_DURACAO:-10}

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# Retomar: uma execução igual já concluída (fim= no meta.txt) é saltada; uma
# interrompida a meio, ou com clientes cortados pelo limite, vai para
# resultados/incompletas/ para não entrar nos agregados e é repetida.
for p in "$ROOT"/resultados/"${NOME}_${TAG}"_*/; do
  [ -d "$p" ] || continue
  if grep -q '^fim=' "$p/meta.txt" 2>/dev/null && ! grep -q '^cortados=' "$p/meta.txt"; then
    if [ "${REFAZER:-0}" != 1 ]; then echo ">> já feita: $(basename "$p") (REFAZER=1 para repetir)"; exit 0; fi
  else
    mkdir -p "$ROOT/resultados/incompletas"; mv "$p" "$ROOT/resultados/incompletas/"
    echo ">> execução incompleta posta de lado: $(basename "$p")"
  fi
done
REL="resultados/${NOME}_${TAG}_$(date +%Y%m%d-%H%M%S)"
OUT="$ROOT/$REL"          # visto do anfitrião
OUT_CT="/tp3/$REL"        # visto dentro dos contentores
mkdir -p "$OUT"

SRV_VOIP=10.0.2.11; SRV_VIDEO=10.0.2.12; SRV_BULK=10.0.2.13

dx()  { docker exec "mn.$1" bash -c "$2"; }        # em primeiro plano
dxd() { docker exec -d "mn.$1" bash -c "$2"; }     # em segundo plano

docker inspect mn.h_voip >/dev/null 2>&1 || { echo "A topologia não está a correr (sudo python3 topologia.py)"; exit 1; }

HAS_DITG=0
dx h_voip 'command -v ITGSend' >/dev/null 2>&1 && HAS_DITG=1
[ "$MIX" != pps ] || [ $HAS_DITG = 1 ] || { echo "a mistura pps precisa do D-ITG"; exit 1; }

# Limite para cada cliente: o iperf3 3.9 às vezes fica pendurado no fim de um
# teste UDP numa ligação saturada, à espera da troca final de resultados (numa
# execução de 10 s ficou 1 h 45 min). SIGINT primeiro (ainda escreve o JSON),
# KILL 10 s depois.
LIMITE="timeout -s INT -k 10 $((DUR + 40))"

COM_DADOS=0; COM_VIDEO=0      # misturas com TCP saturante e vídeo
case "$MIX" in misto|ataque|degradado|abuso) COM_DADOS=1; COM_VIDEO=1 ;; esac

# Parâmetros atuais do netem do núcleo (os do --core-delay/--core-bw do topologia.py),
# para o cenário "degradado" os repor no fim em vez de assumir 10 ms / 100 Mbit/s.
netem_atual() {   # netem_atual <nó> <intf> -> "delay X rate Y"
  dx "$1" "tc qdisc show dev $2" | sed -n 's/.*delay \([^ ]*\).*rate \([^ ]*\).*/delay \1 rate \2/p' | head -1
}
NUCLEO=( "r1 r1-core" "r2 r2-core" )
declare -A NETEM_ORIG=()
for par in "${NUCLEO[@]}"; do set -- $par; NETEM_ORIG[$1]=$(netem_atual "$1" "$2"); done

# CPU: tempo de CPU de cada contentor (cgroup) e da VM inteira (/proc/stat).
# O encaminhamento e o tc correm no kernel (softirq) e quase não entram no
# cgroup do contentor; por isso regista-se também o softirq da VM.
cpu_snap() {
  echo "t $(date +%s.%N)"
  for n in vnf_fw vnf_cls vnf_tc r1 r2; do
    echo "$n $(docker exec "mn.$n" sh -c 'awk "/^usage_usec/{print \$2}" /sys/fs/cgroup/cpu.stat 2>/dev/null \
         || awk "{print int(\$1/1000)}" /sys/fs/cgroup/cpuacct/cpuacct.usage' 2>/dev/null)"
  done
  awk '/^cpu /{print "vm", $2, $3, $4, $5, $6, $7, $8}' /proc/stat
  echo "ncpu $(nproc)"
}

# Falhas
falha_injetar() {
  case "$FALHA" in
    # [v]: sem isto o pgrep/pkill -f encontra a própria "bash -c", cuja linha de
    # comando contém o padrão, e julga o marcador vivo quando está morto.
    marcador) dx vnf_cls "pkill -f '[v]nfs/cls/marcador.py'" || true ;;
    ligacao)  dx vnf_cls 'tc qdisc replace dev cls-out root netem loss 100%' ;;
  esac
}
falha_recuperar() {
  case "$FALHA" in
    marcador) dx vnf_cls "pgrep -f '[v]nfs/cls/marcador.py' >/dev/null" \
                || dxd vnf_cls 'python3 /tp3/vnfs/cls/marcador.py >>/tmp/marcador.log 2>&1' ;;
    ligacao)  dx vnf_cls 'tc qdisc del dev cls-out root 2>/dev/null' || true ;;
  esac
}
if [ "$FALHA" = marcador ]; then
  dx vnf_cls 'nft list table inet cls 2>/dev/null | grep -q "queue"' \
    || { echo "FALHA=marcador precisa da vnf_cls em modo scapy (CLS_MODO=scapy cadeia.sh up cls)"; exit 1; }
fi

limpar() {
  for n in srv_voip srv_video srv_bulk h_voip h_video h_bulk h_intruso; do
    docker exec "mn.$n" pkill -f 'iperf|ITGRecv|ITGSend' 2>/dev/null || true
  done
  if [ "$MIX" = degradado ]; then
    for par in "${NUCLEO[@]}"; do
      set -- $par
      dx "$1" "tc qdisc change dev $2 root netem ${NETEM_ORIG[$1]} limit 10000" || true
    done
  fi
  [ -z "$FALHA" ] || falha_recuperar
}
trap limpar EXIT

# ---------------------------------------------------------------- metadados
{
  echo "mistura=$MIX"; echo "etiqueta=$TAG"; echo "duracao_s=$DUR"
  echo "inicio=$(date -Iseconds)"; echo "ditg=$HAS_DITG"
  [ "$MIX" != carga ] || echo "carga_mbps=$CARGA"
  [ "$MIX" != abuso ] || echo "abuso_mbps=${ABUSO:-6}"
  [ "$MIX" != pps ]   || echo "pps=$PPS tamanho=${PPS_TAMANHO:-64}"
  [ -z "$FALHA" ]     || echo "falha=$FALHA inicio_s=$FALHA_INICIO duracao_s=$FALHA_DURACAO"
  echo "--- vnf_tc tc-out (antes)"; dx vnf_tc 'tc -s qdisc show dev tc-out'
  echo "--- vnf_fw nftables (antes)"; dx vnf_fw 'nft list ruleset 2>/dev/null || true'
  echo "--- vnf_cls nftables (antes)"; dx vnf_cls 'nft list ruleset 2>/dev/null || true'
  echo "--- vnf_tc config"; dx vnf_tc 'cat /tmp/vnf_tc.conf 2>/dev/null || echo sem QoS'
  echo "--- núcleo"; for par in "${NUCLEO[@]}"; do set -- $par; echo "$1: ${NETEM_ORIG[$1]}"; done
} > "$OUT/meta.txt"

# ---------------------------------------------------------------- degradação
if [ "$MIX" = degradado ]; then
  echo ">> netem no núcleo (dois sentidos): perdas 1 %, atraso 50 ± 10 ms"
  for par in "${NUCLEO[@]}"; do
    set -- $par
    rate=$(sed -n 's/.*rate \(.*\)/\1/p' <<< "${NETEM_ORIG[$1]}")
    dx "$1" "tc qdisc change dev $2 root netem delay 50ms 10ms distribution normal loss 1% rate ${rate:-100mbit} limit 10000"
  done
fi

# ---------------------------------------------------------------- servidores
echo ">> a arrancar servidores"
if [ $HAS_DITG = 1 ]; then
  dxd srv_voip "ITGRecv -l $OUT_CT/voip_recv.log"
else
  dxd srv_voip "iperf3 -s -p 10000"
fi
dxd srv_video "iperf3 -s -p 5004"
dxd srv_bulk  "iperf3 -s -p 5201"
if [ "$MIX" = ataque ]; then   # iperf2: recetor do intruso (mede o que passa a firewall)
  dxd srv_bulk "iperf -s -u -p 5202 -i 1 > $OUT_CT/intruso_srv.txt 2>&1"
fi
if [ "$MIX" = abuso ]; then    # iperf2: recetor do fluxo EF abusivo
  dxd srv_voip "iperf -s -u -p 10001 -i 1 > $OUT_CT/abuso_srv.txt 2>&1"
fi
sleep 2

cpu_snap > "$OUT/cpu_inicio.txt"
PIDS=()
# ---------------------------------------------------------------- carga de fundo (arranca primeiro para encher a fila)
if [ $COM_DADOS = 1 ]; then
  echo ">> dados: 4 fluxos TCP"
  docker exec mn.h_bulk $LIMITE iperf3 -c $SRV_BULK -p 5201 -P 4 -t $((DUR + 5)) -J > "$OUT/bulk.json" &
  PIDS+=($!)
  sleep 3
elif [ "$MIX" = carga ]; then
  echo ">> carga: UDP best effort a $CARGA Mbit/s"
  docker exec mn.h_bulk $LIMITE iperf3 -c $SRV_BULK -p 5201 -u -b "${CARGA}M" -l 1400 -t $((DUR + 5)) \
      --get-server-output -J > "$OUT/carga.json" &
  PIDS+=($!)
  sleep 3
fi

# ---------------------------------------------------------------- VoIP
if [ "$MIX" = pps ]; then
  echo ">> UDP na gama VoIP: $PPS pacotes/s de ${PPS_TAMANHO:-64} B (${DUR}s)"
  docker exec mn.h_voip $LIMITE ITGSend -a $SRV_VOIP -rp 10000 -t $((DUR * 1000)) -T UDP \
      -C "$PPS" -c "${PPS_TAMANHO:-64}" -l "$OUT_CT/voip_send.log" > "$OUT/voip_send.txt" 2>&1 &
elif [ $HAS_DITG = 1 ]; then
  echo ">> VoIP (${DUR}s)"
  docker exec mn.h_voip $LIMITE ITGSend -a $SRV_VOIP -rp 10000 -t $((DUR * 1000)) \
      -l "$OUT_CT/voip_send.log" VoIP -x G.711.2 -h RTP > "$OUT/voip_send.txt" 2>&1 &
else
  echo ">> VoIP (${DUR}s, iperf3)"
  docker exec mn.h_voip $LIMITE iperf3 -c $SRV_VOIP -p 10000 -u -b 64k -l 160 -t $DUR -J > "$OUT/voip.json" &
fi
PIDS+=($!)

# ping (ICMP, cai na classe best effort) para RTT
docker exec mn.h_voip $LIMITE ping -i 0.2 -c $((DUR * 5)) $SRV_VOIP > "$OUT/ping.txt" &
PIDS+=($!)

# ---------------------------------------------------------------- vídeo
if [ $COM_VIDEO = 1 ]; then
  echo ">> vídeo: 4 Mbit/s UDP"
  # --get-server-output: débito recebido por segundo (gráficos das falhas)
  docker exec mn.h_video $LIMITE iperf3 -c $SRV_VIDEO -p 5004 -u -b 4M -l 1316 -t $DUR \
      --get-server-output -J > "$OUT/video.json" &
  PIDS+=($!)
fi

# ---------------------------------------------------------------- EF abusivo
if [ "$MIX" = abuso ]; then
  # O h_voip (autorizado na firewall) envia pacotes pequenos na gama VoIP:
  # a vnf_cls marca-os EF. Mede-se se o policiamento protege as outras classes.
  echo ">> EF abusivo: ${ABUSO:-6} Mbit/s em UDP 10001, 160 B"
  docker exec mn.h_voip $LIMITE iperf -c $SRV_VOIP -u -p 10001 -b "${ABUSO:-6}M" -l 160 -t $DUR \
      > "$OUT/abuso_cli.txt" 2>&1 &
  PIDS+=($!)
fi

# ---------------------------------------------------------------- intruso
if [ "$MIX" = ataque ]; then
  # iperf (v2) em UDP não tem ligação de controlo: envia mesmo com a firewall
  # a bloquear, que é o que se quer medir. O nmap distingue "closed" (sem
  # firewall, o servidor responde RST) de "filtered" (descartado na vnf_fw).
  echo ">> intruso: UDP 20 Mbit/s + varrimento de portas"
  docker exec mn.h_intruso $LIMITE iperf -c $SRV_BULK -u -p 5202 -b 20M -t $DUR > "$OUT/intruso_cli.txt" 2>&1 &
  PIDS+=($!)
  dx h_intruso "$LIMITE nmap -Pn -sT -p 20-30 --max-retries 1 $SRV_VOIP" > "$OUT/intruso_scan.txt" 2>&1 || true
fi

# ---------------------------------------------------------------- falha
if [ -n "$FALHA" ]; then
  # Tempos relativos ao arranque do VoIP e do vídeo (os dados arrancaram 3 s antes)
  (
    sleep "$FALHA_INICIO"
    echo "inicio_rel=$FALHA_INICIO"; echo "inicio=$(date +%s.%N)"
    echo ">> FALHA ($FALHA) durante ${FALHA_DURACAO}s" >&2
    falha_injetar
    sleep "$FALHA_DURACAO"
    falha_recuperar
    echo "fim_rel=$((FALHA_INICIO + FALHA_DURACAO))"; echo "fim=$(date +%s.%N)"
    echo ">> recuperado" >&2
  ) > "$OUT/falha.txt" &
  PIDS+=($!)
fi

echo ">> à espera dos fluxos..."
CORTADOS=0   # clientes terminados pelo $LIMITE: o fluxo falta no resumo, tem de se ver no registo
for p in "${PIDS[@]}"; do wait "$p" || { [ $? -lt 124 ] || CORTADOS=$((CORTADOS + 1)); }; done
cpu_snap > "$OUT/cpu_fim.txt"
for n in srv_bulk srv_voip; do   # fecha o relatório do iperf2
  docker exec "mn.$n" pkill -INT -f 'iperf -s' 2>/dev/null || true
done

# ---------------------------------------------------------------- recolha
if [ $HAS_DITG = 1 ]; then
  sleep 2
  dx srv_voip 'pkill ITGRecv' || true
  sleep 1
  dx srv_voip "ITGDec $OUT_CT/voip_recv.log" > "$OUT/voip_itgdec.txt" 2>&1 || true
  # séries de 1 s (tempo, valor por fluxo, agregado) para os gráficos temporais
  for s in "d atraso" "j jitter" "b debito" "p perdas"; do
    set -- $s
    dx srv_voip "cd /tmp && ITGDec $OUT_CT/voip_recv.log -$1 1000 $OUT_CT/voip_$2.dat" >/dev/null 2>&1 || true
  done
fi
{
  echo "--- vnf_tc tc-out (depois)"; dx vnf_tc 'tc -s qdisc show dev tc-out; tc -s class show dev tc-out'
  echo "--- vnf_tc policiamento (depois)"; dx vnf_tc 'tc -s filter show dev tc-in ingress 2>/dev/null'
  echo "--- vnf_fw nftables (depois)"; dx vnf_fw 'nft list ruleset 2>/dev/null || true'
  echo "--- vnf_cls nftables (depois)"; dx vnf_cls 'nft list ruleset 2>/dev/null || true'
  echo "--- vnf_cls marcador (depois)"; dx vnf_cls 'cat /tmp/marcador.json 2>/dev/null; echo'
  echo "fim=$(date -Iseconds)"
} >> "$OUT/meta.txt"

python3 "$ROOT/trafego/resumo.py" "$OUT"
echo ">> resultados em $REL"
if [ $CORTADOS -gt 0 ]; then
  echo "cortados=$CORTADOS" >> "$OUT/meta.txt"
  echo "!! $CORTADOS cliente(s) cortado(s) pelo limite de $((DUR + 40)) s: faltam fluxos nesta execução"
  exit 3
fi
