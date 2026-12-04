#!/usr/bin/env bash
# Corre as misturas N vezes com a mesma etiqueta (estado da cadeia).
# Uso: sudo ./trafego/campanha.sh <etiqueta> [repeticoes] [duracao_s]
#      ex.: sudo ./vnfs/cadeia.sh down && sudo ./trafego/campanha.sh semqos 5
#           sudo ./vnfs/cadeia.sh up   && sudo ./trafego/campanha.sh comqos 5
#           sudo MISTURAS=ataque ./trafego/campanha.sh semfw 5
# MISTURAS: lista de misturas (omissão: base misto ataque degradado)
# Resultado: resultados/todos_<etiqueta>.csv e resultados/agregado_<etiqueta>.csv
# Para todas as experiências de uma vez: trafego/experiencias.sh
set -euo pipefail
TAG=${1:?"etiqueta, ex.: semqos | comqos"}
REPS=${2:-5}
DUR=${3:-60}
MISTURAS=${MISTURAS:-"base misto ataque degradado"}
DIR=$(cd "$(dirname "$0")" && pwd)
RES="$DIR/../resultados"

for i in $(seq 1 "$REPS"); do
  for mix in $MISTURAS; do
    echo "=== $mix ($TAG) repetição $i/$REPS"
    "$DIR/run_cenario.sh" "$mix" "${TAG}-r$i" "$DUR" || echo "!! execução falhou: $mix ${TAG}-r$i"
    sleep "${PAUSA:-2}"
  done
done
python3 "$DIR/resumo.py" --saida "$RES/todos_$TAG.csv" "$RES"/*_"$TAG"-r*
python3 "$DIR/agregar.py" --saida "$RES/agregado_$TAG.csv" "$RES/todos_$TAG.csv"
