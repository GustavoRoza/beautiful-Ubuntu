#!/usr/bin/env bash
# tests/executar.sh — testes do setup-ubuntu.sh e do remover-dependencias.sh.
#
#   tests/executar.sh                        todos os grupos
#   tests/executar.sh estatico unidade       só esses grupos: estatico paletas unidade integracao
#   TESTES_MANTER=1 tests/executar.sh ...    não apaga os HOMEs falsos (para investigar uma falha)
#
# Cada teste é uma função teste_* de tests/<grupo>.sh e roda num subshell próprio, com HOME falso
# e, quando grava no dconf, um D-Bus só dele: nada toca a sessão de quem roda. O grupo integracao
# roda o setup-ubuntu.sh inteiro, baixa o Blur my Shell do extensions.gnome.org e precisa do
# GNOME instalado; no CI, tudo roda num container do Ubuntu 26.04 (.github/workflows/testes.yml).
set -uo pipefail
cd -- "$(dirname -- "$0")/.." || exit 2

grupos=("$@")
(( ${#grupos[@]} )) || grupos=(estatico paletas unidade integracao)
if (( EUID == 0 )); then echo "Rode os testes como usuário comum: o setup-ubuntu.sh se recusa a rodar como root." >&2; exit 2; fi

# Trava de segurança: sem o D-Bus nem o XDG_RUNTIME_DIR da sessão de quem roda (a GLib acharia o
# barramento em $XDG_RUNTIME_DIR/bus mesmo sem a variável), nenhum teste alcança o dconf real.
# Quem precisa de dconf usa o D-Bus próprio de com_dbus (tests/lib.sh)
unset DBUS_SESSION_BUS_ADDRESS DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP
XDG_RUNTIME_DIR=$(mktemp -d "${TMPDIR:-/tmp}/testes-run.XXXXXX") || exit 2
export XDG_RUNTIME_DIR
trap 'rm -rf -- "$XDG_RUNTIME_DIR"' EXIT

ok=0 falhou=0 pulou=0 falhas=()
for grupo in "${grupos[@]}"; do
  arquivo=tests/$grupo.sh
  [[ -f $arquivo ]] || { echo "Grupo desconhecido: $grupo (use estatico, paletas, unidade ou integracao)" >&2; exit 2; }
  printf '\n== %s\n' "$grupo"
  mapfile -t testes < <(grep -oE '^teste_[a-z0-9_]+' "$arquivo")   # na ordem do arquivo
  for teste in "${testes[@]}"; do
    nome=${teste#teste_}; nome=${nome//_/ }
    inicio=$SECONDS
    saida=$(bash -c 'set -Eeuo pipefail; source tests/lib.sh; source "$1"; "$2"' _ "$arquivo" "$teste" 2>&1)
    rc=$?
    tempo=$((SECONDS - inicio))
    case $rc in
      0) ok=$((ok + 1)); printf '  ✓ %s (%ds)\n' "$nome" "$tempo" ;;
      77) pulou=$((pulou + 1)); printf '  ↷ %s: %s\n' "$nome" "$(grep '↷' <<<"$saida" | tail -n 1 | sed 's/^ *↷ //')" ;;
      *)
        falhou=$((falhou + 1)); falhas+=("$grupo: $nome")
        printf '  ✗ %s (%ds)\n' "$nome" "$tempo"
        tail -n 60 <<<"$saida" | sed 's/^/      /'
        if [[ ${GITHUB_ACTIONS:-} == true ]]; then
          motivo=$(grep '✗' <<<"$saida" | tail -n 1 | sed 's/^ *✗ //')
          printf '::error title=%s::%s\n' "$grupo: $nome" "${motivo:-saiu com código $rc}"
        fi ;;
    esac
  done
done

printf '\n%d ok, %d falharam, %d pulados\n' "$ok" "$falhou" "$pulou"
if (( falhou )); then
  printf 'Falharam:\n'; printf '  - %s\n' "${falhas[@]}"
  exit 1
fi
