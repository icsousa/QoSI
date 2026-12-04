#!/usr/bin/env bash
# TP3 QoSI — corre as experiências da fase 3/4 e gera os gráficos.
# Põe a cadeia de VNFs no estado certo antes de cada experiência.
#
# Uso:  sudo ./trafego/experiencias.sh <passo...>
#
#   campanhas  E0–E4: base/misto/ataque/degradado sem QoS e com QoS, e o ataque
#              sem firewall: REPS × DUR                              (~60 min)
#   e5         agendadores e pesos: HTB com várias taxas/prioridades e PRIO,
#              REPS_C × DUR (a config. por omissão vem do misto com QoS) (~15 min)
#   carga      latência em função da carga, sem e com QoS: REPS_C × DUR_V (~25 min)
#   e6         EF abusivo: HTB/PRIO com e sem policiamento: REPS_C × DUR_C (~10 min)
#   falha      falha do marcador Scapy e da ligação cls->tc a meio: REPS_C × DUR_C
#              (começa a 1/3 da duração; marcador DUR_C/4 s, ligação 5 s) (~5 min)
#   custo      atraso acrescentado por cada VNF e nft vs. Scapy: REPS_C × DUR_V (~30 min)
#   graficos   gera os PNG em resultados/graficos/ (precisa do python3-matplotlib)
#   tudo       todos os passos acima, por esta ordem                 (~2 h 15)
#
# Variáveis (omissões entre parêntesis):
#   REPS (5)     repetições das campanhas E0–E4
#   DUR (60)     duração das campanhas e da E5 (s)
#   REPS_C (3)   repetições da E5, carga, E6, falha e custo
#   DUR_C (30)   duração da E6 e das falhas (s)
#   DUR_V (20)   duração de cada ponto dos varrimentos de carga e de custo (s)
#   CARGAS ("2 5 8 9 10 11 13")   Mbit/s de UDP best effort (joelho perto dos 9,5)
#   PPS_LISTA ("1000 3000 5000 6000 7000 8000")
#   PAUSA (2)    segundos entre execuções
#
# Execuções já concluídas (pasta com fim= no meta.txt) são saltadas, por isso
# um passo interrompido retoma onde ficou; REFAZER=1 obriga a repetir tudo.
#
# Cada passo junta as repetições em resultados/todos_<passo>.csv e
# resultados/agregado_<passo>.csv (média, desvio-padrão e IC a 95 %).
# Para repetir um passo de raiz, mover ou apagar as pastas antigas desse passo
# (sudo rm -rf resultados/*_e5-*) ou usar REFAZER=1.
set -euo pipefail

[ $# -gt 0 ] || { awk 'NR > 1 && /^set -euo/ {exit} NR > 1' "$0"; exit 1; }
DIR=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$DIR/.." && pwd)
RES="$ROOT/resultados"
CADEIA="$ROOT/vnfs/cadeia.sh"
CENARIO="$DIR/run_cenario.sh"

REPS=${REPS:-5};     DUR=${DUR:-60}
REPS_C=${REPS_C:-3}; DUR_C=${DUR_C:-30}; DUR_V=${DUR_V:-20}
CARGAS=${CARGAS:-"2 5 8 9 10 11 13"}
PPS_LISTA=${PPS_LISTA:-"1000 3000 5000 6000 7000 8000"}
export PAUSA=${PAUSA:-2}

docker inspect mn.vnf_fw >/dev/null 2>&1 || { echo "A topologia não está a correr (topologia.py)"; exit 1; }
mkdir -p "$RES"
LOG="$RES/experiencias_$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

titulo() { echo; echo "################ $* ($(date +%H:%M:%S))"; }
FALHADAS=()
cenario() {   # uma execução que falhe fica registada, mas não pára as restantes
  "$CENARIO" "$@" || { echo "!! execução falhou: $*"; FALHADAS+=("$*"); }
}
cadeia() { "$CADEIA" "$@" >/dev/null; }

agregar() {   # agregar <nome> <pastas...>: junta as repetições de um passo
  local nome=$1; shift
  local pastas=()
  for p in "$@"; do [ -d "$p" ] && pastas+=("$p"); done
  [ ${#pastas[@]} -gt 0 ] || { echo "!! sem resultados para $nome"; return 0; }
  python3 "$DIR/resumo.py" --saida "$RES/todos_$nome.csv" "${pastas[@]}" >/dev/null
  python3 "$DIR/agregar.py" --saida "$RES/agregado_$nome.csv" "$RES/todos_$nome.csv" | tail -1
}

# ------------------------------------------------------------------ E0–E4
passo_campanhas() {
  titulo "E0/E1: sem QoS"
  cadeia down
  "$DIR/campanha.sh" semqos "$REPS" "$DUR"

  titulo "E2/E3/E4: com QoS"
  cadeia up
  "$DIR/campanha.sh" comqos "$REPS" "$DUR"

  titulo "E4: sem firewall (resto da cadeia ativo)"
  cadeia up; cadeia down fw
  MISTURAS=ataque "$DIR/campanha.sh" semfw "$REPS" "$DUR"
  cadeia up
}

# ------------------------------------------------------------------ E5
# A configuração por omissão (HTB 5/2, prioridades 1/2) é a do misto com QoS das
# campanhas e não se repete aqui (graficos.py vai buscá-la ao agregado_comqos).
# Com prioridades HTB diferentes (1/2) o vídeo leva o excedente antes do BE e
# as taxas quase não importam; com prioridades iguais o excedente reparte-se
# na proporção das taxas garantidas, e aí os pesos mudam o resultado.
E5_CONFIGS=(
  "e5-htb-v5b2-iguais:TC_MODO=htb VIDEO_PRIO=1 BE_PRIO=1"
  "e5-htb-v3b5-iguais:TC_MODO=htb VIDEO_RATE=3 BE_RATE=5 VIDEO_PRIO=1 BE_PRIO=1"
  "e5-htb-v2b6-iguais:TC_MODO=htb VIDEO_RATE=2 BE_RATE=6 VIDEO_PRIO=1 BE_PRIO=1"
  "e5-prio:TC_MODO=prio"
)
passo_e5() {
  cadeia up
  for cfg in "${E5_CONFIGS[@]}"; do
    local tag=${cfg%%:*} vars=${cfg#*:}
    titulo "E5: $tag ($vars)"
    env $vars "$CADEIA" up tc
    for i in $(seq 1 "$REPS_C"); do
      cenario misto "$tag-r$i" "$DUR"; sleep "$PAUSA"
    done
  done
  cadeia up tc                       # repõe o HTB por omissão
  agregar e5 "$RES"/misto_e5-*
}

# ------------------------------------------------------------------ latência vs. carga
passo_carga() {
  for estado in semqos comqos; do
    titulo "Carga variável: $estado"
    if [ $estado = semqos ]; then cadeia down; else cadeia up; fi
    for i in $(seq 1 "$REPS_C"); do
      for c in $CARGAS; do
        CARGA=$c cenario carga "carga-$estado-r$i" "$DUR_V"; sleep "$PAUSA"
      done
    done
  done
  cadeia up
  agregar carga "$RES"/carga*_carga-*
}

# ------------------------------------------------------------------ E6 policiamento
passo_e6() {
  cadeia up                          # classificação nft: o fluxo abusivo é marcado EF
  for modo in htb prio; do
    for pol in 1 0; do
      local tag="e6-$modo-$([ $pol = 1 ] && echo compol || echo sempol)"
      titulo "E6: $tag"
      env TC_MODO=$modo EF_POLICE=$pol "$CADEIA" up tc
      for i in $(seq 1 "$REPS_C"); do
        ABUSO=6 cenario abuso "$tag-r$i" "$DUR_C"; sleep "$PAUSA"
      done
    done
  done
  cadeia up tc
  agregar e6 "$RES"/abuso_e6-*
}

# ------------------------------------------------------------------ falhas
passo_falha() {
  cadeia up
  titulo "Falha do marcador (vnf_cls em modo scapy)"
  CLS_MODO=scapy "$CADEIA" up cls
  for i in $(seq 1 "$REPS_C"); do
    FALHA=marcador FALHA_INICIO=$((DUR_C / 3)) FALHA_DURACAO=$((DUR_C / 4)) cenario misto "falha-marcador-r$i" "$DUR_C"; sleep "$PAUSA"
  done
  titulo "Falha da ligação vnf_cls -> vnf_tc"
  cadeia up cls
  for i in $(seq 1 "$REPS_C"); do
    FALHA=ligacao FALHA_INICIO=$((DUR_C / 3)) FALHA_DURACAO=5 cenario misto "falha-ligacao-r$i" "$DUR_C"; sleep "$PAUSA"
  done
  agregar falha "$RES"/misto_falha-*
}

# ------------------------------------------------------------------ custo da cadeia
# Sem carga: o que cada VNF acrescenta ao atraso num sentido do VoIP (D-ITG) e ao RTT.
CUSTO_CONFIGS=(
  "custo-nenhuma:"
  "custo-fw:fw"
  "custo-fwcls:fw cls"
  "custo-fwcls-scapy:fw cls"
  "custo-fwclstc:fw cls tc"
)
passo_custo() {
  for cfg in "${CUSTO_CONFIGS[@]}"; do
    local tag=${cfg%%:*} vnfs=${cfg#*:}
    titulo "Custo: $tag (VNFs ativas: ${vnfs:-nenhuma})"
    cadeia down
    if [ -n "$vnfs" ]; then
      if [[ $tag == *scapy ]]; then CLS_MODO=scapy "$CADEIA" up $vnfs >/dev/null; else cadeia up $vnfs; fi
    fi
    for i in $(seq 1 "$REPS_C"); do
      cenario base "$tag-r$i" "$DUR_V"; sleep "$PAUSA"
    done
  done

  # Classificador sozinho (fw e tc desligadas, para não haver policiamento):
  # atraso, perdas e CPU em função dos pacotes/s, nft vs. Scapy.
  for modo in nft scapy; do
    titulo "Custo do classificador: modo $modo"
    cadeia down
    CLS_MODO=$modo "$CADEIA" up cls >/dev/null
    for i in $(seq 1 "$REPS_C"); do
      for p in $PPS_LISTA; do
        PPS=$p cenario pps "custo-$modo-r$i" "$DUR_V"; sleep "$PAUSA"
      done
    done
  done
  cadeia up
  agregar custo "$RES"/base_custo-* "$RES"/pps*_custo-*
}

passo_graficos() {
  titulo "Gráficos"
  python3 "$DIR/graficos.py" "$RES"
}

for p in "$@"; do
  case $p in
    tudo) set -- campanhas e5 carga e6 falha custo graficos; break ;;
    campanhas|e5|carga|e6|falha|custo|graficos) ;;
    *) echo "passo inválido: $p"; exit 1 ;;
  esac
done
INICIO=$(date +%s)
for p in "$@"; do "passo_$p"; done

# Os resultados são criados como root: devolvê-los ao utilizador que chamou o sudo
[ -z "${SUDO_UID:-}" ] || chown -R "$SUDO_UID:$SUDO_GID" "$RES"
titulo "Fim ($(( ($(date +%s) - INICIO) / 60 )) min). Registo em ${LOG#$ROOT/}"
if [ ${#FALHADAS[@]} -gt 0 ]; then
  echo "!! ${#FALHADAS[@]} execuções falharam (ver o registo):"; printf '   %s\n' "${FALHADAS[@]}"
fi
