# tests/lib.sh — utilitários dos testes: asserções, HOME falso, D-Bus privado e os scripts carregados
# sem rodar o main. O tests/executar.sh carrega este arquivo antes de cada teste.
#
# Os testes nunca tocam a sessão de quem os roda: cada um ganha um HOME vazio (novo_home) e, quando
# precisa gravar no dconf, um D-Bus só dele (com_dbus), com o dconf-service gravando nesse HOME.
# shellcheck shell=bash

RAIZ=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
NO_CI=0
if [[ ${GITHUB_ACTIONS:-} == true ]]; then NO_CI=1; fi

# --- Asserções: uma falha encerra o teste (cada teste roda num subshell próprio) ---
falha() { printf '    ✗ %b\n' "$*" >&2; exit 1; }
pula() { printf '    ↷ %s\n' "$*"; exit 77; }   # 77: pulado, como no automake
# No CI falta de requisito é falha; na máquina de quem desenvolve, o teste é pulado
requer() {  # requer DESCRIÇÃO COMANDO...
  local desc=$1; shift
  "$@" >/dev/null 2>&1 && return 0
  if (( NO_CI )); then falha "requisito ausente no CI: $desc"; fi
  pula "requisito ausente: $desc"
}
igual() {  # igual ESPERADO OBTIDO [MENSAGEM]
  [[ $1 == "$2" ]] || falha "${3:-valor diferente}\n      esperado: [$1]\n      obtido:   [$2]"
}
contem() {  # contem TEXTO TRECHO [MENSAGEM]
  [[ $1 == *"$2"* ]] || falha "${3:-trecho não encontrado}: [$2]"
}
nao_contem() {  # nao_contem TEXTO TRECHO [MENSAGEM]
  [[ $1 != *"$2"* ]] || falha "${3:-trecho que não devia aparecer}: [$2]"
}
existe() { [[ -e $1 || -L $1 ]] || falha "${2:-devia existir}: $1"; }
nao_existe() { [[ ! -e $1 && ! -L $1 ]] || falha "${2:-não devia existir}: $1"; }

# --- Ambiente isolado ---
novo_home() {  # cria e exporta um HOME vazio e um XDG_RUNTIME_DIR só do teste; apaga tudo no fim
  TESTE_DIR=$(mktemp -d "${TMPDIR:-/tmp}/teste-setup-ubuntu.XXXXXX")
  export HOME=$TESTE_DIR/home XDG_RUNTIME_DIR=$TESTE_DIR/run
  mkdir -p "$HOME" "$XDG_RUNTIME_DIR"
  chmod 700 "$XDG_RUNTIME_DIR"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME
  if [[ ${TESTES_MANTER:-0} == 1 ]]; then
    printf '    (HOME do teste mantido em %s)\n' "$HOME"
  else
    trap 'rm -rf -- "$TESTE_DIR"' EXIT
  fi
}
com_dbus() {  # com_dbus [VAR=valor...] COMANDO...: roda num D-Bus só do teste, como numa sessão GNOME
  # env -i: nada da sessão de quem roda os testes (DBUS_SESSION_BUS_ADDRESS, DISPLAY…) vaza para cá
  env -i HOME="$HOME" USER="$(id -un)" LANG=C.UTF-8 PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" XDG_CURRENT_DESKTOP=ubuntu:GNOME XDG_SESSION_TYPE=wayland \
    ${XDG_DATA_DIRS:+XDG_DATA_DIRS="$XDG_DATA_DIRS"} \
    dbus-run-session -- env "$@"
}
dconf_le() { com_dbus dconf read "$1" 2>/dev/null; }   # o db fica no HOME do teste: cada leitura vê as gravações anteriores
chave_existe() { com_dbus gsettings writable "$1" "$2" >/dev/null 2>&1; }  # chave_existe SCHEMA KEY

carregar() {  # carregar [SCRIPT]: carrega o script sem rodar o main; chame depois de novo_home
  local f=${1:-$RAIZ/setup-ubuntu.sh} lib
  # Os caminhos do script (~/.config, backups…) são fixados ao carregar: só com o HOME do teste
  [[ -n ${TESTE_DIR:-} && $HOME == "$TESTE_DIR"/* ]] || falha "chame novo_home antes de carregar"
  [[ $(tail -n 1 "$f") == 'main "$@"' ]] || falha "a última linha de $f devia ser: main \"\$@\""
  lib=$(mktemp "${TMPDIR:-/tmp}/lib-teste.XXXXXX")
  head -n -1 "$f" >"$lib"
  # shellcheck source=/dev/null
  source "$lib"
  rm -f -- "$lib"
  trap - ERR   # o trap do script imprimiria "Erro na linha" a cada asserção que testa uma falha
  # shellcheck disable=SC2317,SC2329  # substitui o die do script (sem cores), chamado por ele
  die() { printf '%s\n' "$*" >&2; exit 1; }
}
