#!/usr/bin/env bash
# remover-dependencias.sh — tira de um computador que já rodou uma versão antiga do setup-ubuntu.sh
# o que o script deixou de usar por segurança (ver docs/seguranca.md).
#
#   ./remover-dependencias.sh                     mostra o que encontrou e pede confirmação
#   ./remover-dependencias.sh --simular           só mostra o que faria, sem mudar nada
#   ./remover-dependencias.sh --sem-perguntar     aplica sem pedir confirmação
#   ./remover-dependencias.sh --apagar-historico  apaga também o histórico da área de transferência
#   ./remover-dependencias.sh --help
#
# Só remove o que o setup-ubuntu.sh instalou, segundo os backups em ~/setup-ubuntu-backup;
# o que você já tinha antes da primeira execução fica, com um aviso.
#
# O que sai: a extensão Clipboard Indicator (e, com sua confirmação, o histórico que ela gravou em
# texto puro), os pacotes gnome-shell-extension-prefs (com ele o GNOME Shell atualiza extensões
# sozinho), starship e ghostty, os arquivos que o script gerava para eles e as atualizações de
# extensão que o Shell deixou pendentes. Depois, rode o setup-ubuntu.sh de novo: ele fixa o Blur my
# Shell na versão conferida e põe o prompt só com o Bash.
if [ -z "${BASH_VERSION:-}" ]; then echo "Execute com bash: ./remover-dependencias.sh" >&2; exit 1; fi
set -Eeuo pipefail
# Só programas do sistema: um executável de mesmo nome no PATH do usuário não intercepta o sudo
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

readonly CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
readonly DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
readonly CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
readonly EXT_DIR="$DATA_HOME/gnome-shell/extensions"
readonly UPDATES_DIR="$DATA_HOME/gnome-shell/extension-updates"   # o Shell aplica no próximo login
readonly BACKUP_ROOT="$HOME/setup-ubuntu-backup"
readonly ORIG="$BACKUP_ROOT/original"
readonly PYTHON=/usr/bin/python3
readonly EXT_CLIP=clipboard-indicator@tudmotu.com EXT_BLUR=blur-my-shell@aunetx
readonly EXT_PIN_FILE=.setup-ubuntu-sha256       # marca da versão fixada, gravada pelo setup-ubuntu.sh
readonly CLIP_HISTORY="$CACHE_HOME/$EXT_CLIP"    # registry.txt: o histórico, em texto puro
readonly PACOTES=(gnome-shell-extension-prefs starship ghostty)
readonly UPDATER_APPS=(org.gnome.Extensions.desktop com.mattjakeman.ExtensionManager.desktop)
readonly GHOSTTY_DESKTOP=com.mitchellh.ghostty.desktop GHOSTTY_WM_CLASS=com.mitchellh.ghostty
readonly PTYXIS_DESKTOP=org.gnome.Ptyxis.desktop
readonly BLUR_APPS=org.gnome.shell.extensions.blur-my-shell.applications

SIMULAR=0 SEM_PERGUNTAR=0 APAGAR_HISTORICO=0
BACKUPS=()        # backups do setup-ubuntu.sh, do mais antigo ao mais novo
PLANO=() NOTAS=() # o que vai ser feito; o que fica, e por quê
CLIP=0 HISTORICO=0 SUPER_V=0 FAV_GHOSTTY=0 WHITELIST_GHOSTTY=0 MEXEU_GHOSTTY=0
PKGS=() PENDENTES=() ARQUIVOS=()   # ARQUIVOS: "restaurar|apagar<TAB>caminho<TAB>backup"

# --- Saída ---
if [[ -t 1 ]]; then
  C_B=$'\e[1m' C_G=$'\e[32m' C_Y=$'\e[33m' C_R=$'\e[31m' C_0=$'\e[0m'
else
  C_B='' C_G='' C_Y='' C_R='' C_0=''
fi
info() { printf '  • %s\n' "$*"; }
ok()   { printf '  %s✓%s %s\n' "$C_G" "$C_0" "$*"; }
warn() { printf '  %s!%s %s\n' "$C_Y" "$C_0" "$*" >&2; }
die()  { printf '\n%s✗ %s%s\n' "$C_R" "$*" "$C_0" >&2; exit 1; }
trap 'printf "\n%s✗ Erro na linha %s: %s%s\n" "$C_R" "$LINENO" "$BASH_COMMAND" "$C_0" >&2' ERR
tildify() { printf '%s' "${1/#"$HOME"/\~}"; }
usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; }

# --- Utilitários ---
pkg_installed() { [[ $(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null) == installed ]]; }
real_path() { if [[ -L $1 ]]; then readlink -f -- "$1"; else printf '%s\n' "$1"; fi; }

# strv [--schemadir DIR] SCHEMA KEY add|remove ITEM... — edita listas sem duplicar itens
strv() {
  local dir=""
  if [[ $1 == --schemadir ]]; then dir=$2; shift 2; fi
  "$PYTHON" -I - "$dir" "$@" <<'PY' || warn "Falha ao editar a lista $1 $2"
import sys
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio
schemadir, schema_id, key, op, *items = sys.argv[1:]
if schemadir:
    src = Gio.SettingsSchemaSource.new_from_directory(schemadir, Gio.SettingsSchemaSource.get_default(), False)
else:
    src = Gio.SettingsSchemaSource.get_default()
schema = src.lookup(schema_id, True)
if schema is None or not schema.has_key(key):
    sys.exit(f"{schema_id} {key} não existe")
s = Gio.Settings.new_full(schema, None, None)
cur = list(s.get_strv(key))
new = [x for x in cur if not (op == "remove" and x in items)]
if op == "add":
    new += [x for x in items if x not in new]
if new != cur:
    s.set_strv(key, new)
    Gio.Settings.sync()
PY
}

backups() {  # imprime os backups do setup-ubuntu.sh em ordem (o nome é a data); "original" é um link
  local b
  for b in "$BACKUP_ROOT"/*/; do
    if [[ -f $b/files.tsv ]]; then readlink -f -- "$b"; fi
  done | LC_ALL=C sort -u
}
primeiro_registro() {  # primeiro_registro CAMINHO: "ESTADO<TAB>BACKUP" do backup mais antigo que o registrou
  local b estado
  for b in "${BACKUPS[@]}"; do
    estado=$(P=$1 awk -F'\t' '$2 == ENVIRON["P"] {print $1; exit}' "$b/files.tsv")
    if [[ -n $estado ]]; then printf '%s\t%s\n' "$estado" "$b"; return 0; fi
  done
}
instalado_pelo_script() {  # o pacote aparece no packages-installed.txt de algum backup?
  local b
  for b in "${BACKUPS[@]}"; do
    if grep -qxF -- "$1" "$b/packages-installed.txt" 2>/dev/null; then return 0; fi
  done
  return 1
}
ja_existia() { grep -qxF -- "$1" "$ORIG/$2" 2>/dev/null; }  # ja_existia ITEM extensions-before.txt|packages-before.txt
valor_original() {  # valor_original SEÇÃO CHAVE: o valor no dump de /org/gnome/shell/ do primeiro backup
  local f
  f=$(awk -F'\t' '$1 == "/org/gnome/shell/" {print $2; exit}' "$ORIG/dconf/index.tsv" 2>/dev/null) || f=""
  [[ -n $f && -f $ORIG/dconf/$f ]] || return 0
  S=$1 K=$2 awk '
    /^\[.*\]$/ { sec = substr($0, 2, length($0) - 2); next }
    sec == ENVIRON["S"] && index($0, ENVIRON["K"] "=") == 1 { print substr($0, length(ENVIRON["K"]) + 2); exit }
  ' "$ORIG/dconf/$f"
}
gerado_pelo_script() {  # a 1ª linha dos arquivos gerados pelo setup-ubuntu.sh cita o nome dele
  local l=""
  IFS= read -r l 2>/dev/null <"$1" || :
  [[ $l == *setup-ubuntu.sh* ]]
}
updater_apps() {  # imprime os apps instalados que fazem o Shell atualizar extensões sozinho
  local dirs=() d id
  IFS=: read -ra dirs <<<"${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
  dirs+=("$DATA_HOME" "$DATA_HOME/flatpak/exports/share" /var/lib/flatpak/exports/share)
  for id in "${UPDATER_APPS[@]}"; do
    for d in "${dirs[@]}"; do
      if [[ -f $d/applications/$id ]]; then printf '%s\n' "$id"; break; fi
    done
  done
}

# --- Verificação ---
preflight() {
  (( EUID != 0 )) || die "Não rode como root/sudo: o script pede sudo só para desinstalar pacotes."
  [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] || die "Sem sessão D-Bus: rode num terminal dentro da sessão gráfica."
  local c
  for c in gsettings dconf dpkg-query apt-get; do
    command -v "$c" >/dev/null || die "Comando necessário não encontrado: $c"
  done
  "$PYTHON" -I -c 'import gi' 2>/dev/null || die "python3-gi é necessário (sudo apt install python3-gi)."
}

# --- O que remover ---
planejar_arquivo() {  # um arquivo que o script gerava: volta o seu de antes, ou sai
  local rp reg estado b
  [[ -e $1 ]] || return 0
  rp=$(real_path "$1")
  # Só mexe no que ainda é do script: um arquivo que você reescreveu depois fica
  if [[ ! -f $rp ]] || ! gerado_pelo_script "$rp"; then return 0; fi
  reg=$(primeiro_registro "$rp")
  estado=${reg%%$'\t'*} b=${reg#*$'\t'}
  if [[ $rp == "$CONFIG_HOME"/ghostty/* ]]; then MEXEU_GHOSTTY=1; fi
  if [[ $estado == saved && -f $b/files$rp ]]; then
    ARQUIVOS+=("restaurar"$'\t'"$rp"$'\t'"$b")
    PLANO+=("Devolver o seu $(tildify "$rp") de antes do script (backup $(basename "$b"))")
  else
    ARQUIVOS+=("apagar"$'\t'"$rp"$'\t')
    PLANO+=("Apagar $(tildify "$rp") (gerado pelo script)")
  fi
}
detectar() {
  local p uuid f cur orig fav schemas alvos=("$EXT_BLUR") cands=()

  # Clipboard Indicator: lê toda a área de transferência e grava o histórico em texto puro
  if [[ -d $EXT_DIR/$EXT_CLIP ]]; then
    if ja_existia "$EXT_CLIP" extensions-before.txt; then
      NOTAS+=("Clipboard Indicator: já estava instalado antes do setup-ubuntu.sh, então fica. Ele grava o que você copia, em texto puro, em $(tildify "$CLIP_HISTORY")")
    else
      CLIP=1 alvos+=("$EXT_CLIP")
      PLANO+=("Desativar e apagar a extensão Clipboard Indicator e as configurações dela")
      # O script tirou o Super+V das notificações para dar à extensão; ele volta, se era seu
      cur=$(gsettings get org.gnome.shell.keybindings toggle-message-tray 2>/dev/null) || cur=""
      orig=$(valor_original keybindings toggle-message-tray)
      if [[ -n $cur && $cur != *"'<Super>v'"* && ( -z $orig || $orig == *"'<Super>v'"* ) ]]; then
        SUPER_V=1
        PLANO+=("Devolver o Super+V às notificações, como no GNOME padrão")
      fi
      if [[ -d $CLIP_HISTORY ]]; then
        HISTORICO=1
        if (( APAGAR_HISTORICO )); then f=""; else f=", com uma confirmação à parte"; fi
        PLANO+=("Apagar o histórico da área de transferência em $(tildify "$CLIP_HISTORY") ($(du -sh -- "$CLIP_HISTORY" | cut -f1), texto puro$f)")
      fi
    fi
  fi

  # Pacotes: só os que o script instalou e que não existiam antes da primeira execução
  for p in "${PACOTES[@]}"; do
    pkg_installed "$p" || continue
    if ja_existia "$p" packages-before.txt || ! instalado_pelo_script "$p"; then
      NOTAS+=("$p: instalado por você, não pelo script, então fica")
    else
      PKGS+=("$p")
    fi
  done
  if (( ${#PKGS[@]} )); then
    PLANO+=("Desinstalar ${PKGS[*]} (sudo apt-get remove)")
  fi

  # Atualizações que o Shell baixou e aplicaria no próximo login
  for uuid in "${alvos[@]}"; do
    if [[ -d $UPDATES_DIR/$uuid ]]; then
      PENDENTES+=("$UPDATES_DIR/$uuid")
      PLANO+=("Descartar a atualização pendente de $uuid (o Shell a aplicaria no próximo login)")
    fi
  done

  # Arquivos que o script gerava para o Starship e o Ghostty
  cands=("$CONFIG_HOME/starship.toml" "$CONFIG_HOME/ghostty/config.ghostty" "$CONFIG_HOME/ubuntu-xdg-terminals.list")
  for f in "$CONFIG_HOME"/ghostty/themes/setup-*; do
    if [[ -e $f ]]; then cands+=("$f"); fi
  done
  for f in "${cands[@]}"; do planejar_arquivo "$f"; done

  # O Ghostty na dock e na lista de blur, só se ele for desinstalado
  if [[ " ${PKGS[*]} " == *" ghostty "* ]]; then
    fav=$(gsettings get org.gnome.shell favorite-apps 2>/dev/null) || fav=""
    if [[ $fav == *"'$GHOSTTY_DESKTOP'"* && $(valor_original / favorite-apps) != *"'$GHOSTTY_DESKTOP'"* ]]; then
      FAV_GHOSTTY=1
      PLANO+=("Trocar o Ghostty pelo Ptyxis nos favoritos da dock")
    fi
    schemas=$EXT_DIR/$EXT_BLUR/schemas
    if [[ -f $schemas/gschemas.compiled ]] &&
       [[ $(gsettings --schemadir "$schemas" get "$BLUR_APPS" whitelist 2>/dev/null) == *"'$GHOSTTY_WM_CLASS'"* ]]; then
      WHITELIST_GHOSTTY=1
      PLANO+=("Tirar o Ghostty da lista de janelas com blur do Blur my Shell")
    fi
  fi

  # O que este script não resolve, mas o setup-ubuntu.sh resolve ao rodar de novo
  if grep -qF 'starship init bash' "$(real_path "$HOME/.bashrc")" 2>/dev/null; then
    NOTAS+=("O bloco do setup-ubuntu no ~/.bashrc ainda chama o Starship (sem ele instalado, a linha não faz nada). Rode ./setup-ubuntu.sh para trocá-lo pelo prompt só com o Bash")
  fi
  if [[ -d $EXT_DIR/$EXT_BLUR && ! -f $EXT_DIR/$EXT_BLUR/$EXT_PIN_FILE ]]; then
    NOTAS+=("O Blur my Shell instalado não é a versão fixada e conferida por SHA-256. Rode ./setup-ubuntu.sh para trocá-lo por ela")
  fi
}

mostrar_plano() {
  local l
  printf '%sRemoção do que o setup-ubuntu.sh deixou de usar por segurança%s\n' "$C_B" "$C_0"
  printf 'Backups lidos: %d, desde %s\n' "${#BACKUPS[@]}" "$(basename "$(readlink -f -- "$ORIG")")"
  if (( ${#PLANO[@]} )); then
    printf '\n%sVai ser feito:%s\n' "$C_B" "$C_0"
    for l in "${PLANO[@]}"; do printf '  - %s\n' "$l"; done
  fi
  if (( ${#NOTAS[@]} )); then
    printf '\n%sFica como está:%s\n' "$C_B" "$C_0"
    for l in "${NOTAS[@]}"; do printf '  - %s\n' "$l"; done
  fi
}
confirmar() {
  local r=""
  if (( SEM_PERGUNTAR )); then return 0; fi
  [[ -t 0 ]] || die "Sem terminal para confirmar: rode com --sem-perguntar (ou com --simular, para só ver)."
  read -rp $'\nAplicar? [s/N] ' r
  if [[ $r != [sS]* ]]; then printf 'Nada foi alterado.\n'; exit 0; fi
  if (( HISTORICO && ! APAGAR_HISTORICO )); then
    printf '\nO histórico em %s pode ter senhas e outros dados que você copiou.\n' "$(tildify "$CLIP_HISTORY")"
    read -rp 'Apagar o histórico também? [s/N] ' r
    if [[ $r == [sS]* ]]; then APAGAR_HISTORICO=1; fi
  fi
  return 0
}

# --- Remoção ---
salvar_dconf() {  # cópia de /org/gnome/shell/ antes das mudanças (sem files.tsv: o --restore a ignora)
  local dir
  dir=$BACKUP_ROOT/remocao-$(date +%Y%m%d-%H%M%S)
  (umask 077 && mkdir -p "$dir")
  dconf dump /org/gnome/shell/ >"$dir/shell.ini"
  cat >"$dir/LEIA-ME.txt" <<EOF
Criado por remover-dependencias.sh em $(date '+%d/%m/%Y %H:%M'): o /org/gnome/shell/ do dconf antes
da remoção. Para voltar só essa parte: dconf load /org/gnome/shell/ < $(tildify "$dir")/shell.ini
EOF
  ok "Configurações do Shell salvas em $(tildify "$dir")"
}
aplicar() {
  local linha acao caminho b p y=()
  printf '\n'
  salvar_dconf
  if (( CLIP )); then
    strv org.gnome.shell enabled-extensions remove "$EXT_CLIP"
    sleep 1   # o Shell desativa a extensão ao ver a lista mudar; só depois os arquivos saem
    rm -rf -- "${EXT_DIR:?}/$EXT_CLIP"
    dconf reset -f /org/gnome/shell/extensions/clipboard-indicator/
    ok "Clipboard Indicator desativado e apagado"
    if (( SUPER_V )); then
      strv org.gnome.shell.keybindings toggle-message-tray add '<Super>v'
      ok "Super+V abre de novo as notificações"
    fi
  fi
  if (( HISTORICO )); then
    if (( APAGAR_HISTORICO )); then
      rm -rf -- "${CLIP_HISTORY:?}"
      ok "Histórico da área de transferência apagado"
    else
      warn "O histórico ficou em $(tildify "$CLIP_HISTORY"); para apagar: rm -r $(tildify "$CLIP_HISTORY")"
    fi
  fi
  for p in "${PENDENTES[@]}"; do
    rm -rf -- "${p:?}"
    ok "Atualização pendente descartada: $(basename "$p")"
  done
  for linha in "${ARQUIVOS[@]}"; do
    IFS=$'\t' read -r acao caminho b <<<"$linha"
    if [[ $acao == restaurar ]]; then
      cp -a -- "$b/files$caminho" "$caminho"
      ok "Restaurado $(tildify "$caminho")"
    else
      rm -f -- "$caminho"
      ok "Apagado $(tildify "$caminho")"
    fi
  done
  if (( MEXEU_GHOSTTY )); then  # as pastas do Ghostty saem só se ficaram vazias
    rmdir -- "$CONFIG_HOME/ghostty/themes" 2>/dev/null || :
    rmdir -- "$CONFIG_HOME/ghostty" 2>/dev/null || :
  fi
  if (( FAV_GHOSTTY )); then
    strv org.gnome.shell favorite-apps remove "$GHOSTTY_DESKTOP"
    strv org.gnome.shell favorite-apps add "$PTYXIS_DESKTOP"
    ok "Ptyxis no lugar do Ghostty nos favoritos da dock"
  fi
  if (( WHITELIST_GHOSTTY )); then
    strv --schemadir "$EXT_DIR/$EXT_BLUR/schemas" "$BLUR_APPS" whitelist remove "$GHOSTTY_WM_CLASS"
    ok "Ghostty fora da lista de blur do Blur my Shell"
  fi
  if (( ${#PKGS[@]} )); then
    info "Desinstalando ${PKGS[*]} (o sudo vai pedir sua senha)"
    if (( SEM_PERGUNTAR )); then y=(-y); fi
    if sudo apt-get remove "${y[@]}" "${PKGS[@]}"; then
      ok "Desinstalados: ${PKGS[*]}"
    else
      warn "O apt-get remove não terminou; continuam instalados: ${PKGS[*]}"
    fi
  fi
}
resumo() {
  local apps
  printf '\n%sPronto.%s\n' "$C_B" "$C_0"
  if (( HISTORICO )); then
    printf 'Se você copiou senhas com o Clipboard Indicator ativo, considere trocá-las: apagar um arquivo\n'
    printf 'não garante que o conteúdo suma do disco (SSD, journaling, backups).\n'
  fi
  apps=$(updater_apps | paste -sd ' ')
  if [[ -n $apps ]]; then
    warn "Continua instalado: $apps. Com ele o GNOME Shell atualiza as extensões sozinho e desfaz a versão fixada do Blur my Shell (veja docs/seguranca.md)"
  fi
  printf '\nPróximos passos:\n'
  printf '  1. ./setup-ubuntu.sh (com a sua paleta, se usa uma): fixa o Blur my Shell na versão conferida\n'
  printf '     e põe o prompt só com o Bash e o Ptyxis com blur.\n'
  if [[ " ${PKGS[*]} " == *" ghostty "* ]]; then
    printf '  2. sudo apt autoremove: tira as bibliotecas que só o Ghostty usava (confira a lista antes).\n'
  fi
  printf '  Faça logout/login para o GNOME Shell descarregar de vez o código das extensões removidas.\n'
}

main() {
  while (( $# )); do
    case $1 in
      -h | --help) usage; return 0 ;;
      --simular) SIMULAR=1 ;;
      --sem-perguntar) SEM_PERGUNTAR=1 ;;
      --apagar-historico) APAGAR_HISTORICO=1 ;;
      *) usage; die "Opção desconhecida: $1" ;;
    esac
    shift
  done
  preflight
  mapfile -t BACKUPS < <(backups)
  if (( ${#BACKUPS[@]} == 0 )) || [[ ! -d $ORIG ]]; then
    printf 'Nenhum backup do setup-ubuntu.sh em %s. Sem eles não dá para saber o que o script\n' "$(tildify "$BACKUP_ROOT")"
    printf 'instalou, então nada foi alterado. Veja em docs/seguranca.md como remover à mão.\n'
    return 0
  fi
  detectar
  mostrar_plano
  if (( ${#PLANO[@]} == 0 )); then
    printf '\n'; ok "Nada a remover: este computador não tem o que as versões antigas do script instalavam."
    return 0
  fi
  if (( SIMULAR )); then printf '\n--simular: nada foi alterado.\n'; return 0; fi
  confirmar
  aplicar
  resumo
}

main "$@"
