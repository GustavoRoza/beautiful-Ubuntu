#!/usr/bin/env bash
# setup-ubuntu.sh — personaliza o Ubuntu 26.04 LTS (GNOME 50, Wayland) em lote.
#
#   ./setup-ubuntu.sh                  aplica tudo (idempotente: pode rodar de novo)
#   ./setup-ubuntu.sh --restore [DIR]  volta a um backup (padrão: o primeiro já feito)
#   ./setup-ubuntu.sh --help
#
# Ajustes por variável de ambiente, ex.: TERMINAL_APP=ptyxis DOCK_ICON_SIZE=36 ./setup-ubuntu.sh
#
# O que mudou nas versões recentes e foi levado em conta:
#  - GNOME 50 é só Wayland: não dá para reiniciar o Shell (Alt+F2 r), então extensões
#    recém-instaladas só carregam depois de logout/login.
#  - Cor de destaque é nativa desde o GNOME 47 (accent-color). O Ubuntu mapeia 'teal' para a
#    variante Yaru "prussiangreen" e usa Yaru-prussiangreen-dark nos apps GTK3 e nos ícones,
#    exatamente como o app Configurações faz — nenhum tema de terceiros é necessário.
#  - As extensões do próprio Ubuntu (dock, tiling-assistant) vêm em gnome-shell-ubuntu-extensions
#    e são ligadas pelo modo de sessão; para desligar uma delas usa-se disabled-extensions.
#  - Extensões são baixadas do extensions.gnome.org pela mesma API que o gext usa, sem o gext:
#    ele tenta reiniciar o Shell (inócuo no GNOME 50, mas desnecessário) e puxa dependências do PyPI.
#    O Shell só atualiza extensões sozinho se o app Extensões estiver instalado, então ele entra.
#  - Ptyxis é o terminal padrão; Ghostty 1.3 está no universe. Ctrl+Alt+T chama xdg-terminal-exec.
#  - As fontes do macOS (SF Pro/SF Mono) só podem ser usadas em sistemas Apple, pela licença.
#    No lugar: Inter (a alternativa aberta mais próxima da SF Pro) e Hack (mesma base
#    Bitstream Vera/DejaVu da Menlo, a fonte de terminal do Mac antes da SF Mono).
if [ -z "${BASH_VERSION:-}" ]; then echo "Execute com bash: ./setup-ubuntu.sh" >&2; exit 1; fi
set -Eeuo pipefail

# --- Opções ---
: "${TERMINAL_APP:=auto}"          # auto | ghostty | ptyxis
: "${ACCENT:=teal}"                # blue teal green yellow orange red pink purple slate brown
: "${UI_FONT:=Inter 11}"            # interface, documentos e títulos de janela
: "${MONO_FONT:=Hack 11}"           # monoespaçada do sistema e do terminal
: "${CYAN:=#67e8f9}"               # $ do prompt, cursor e ciano do terminal (comandos digitados)
: "${CYAN_USER:=#2563eb}"          # usuário@máquina no prompt (azul)
: "${CYAN_LIGHT:=#a5f3fc}"         # tom mais claro: pasta atual e ciano brilhante do terminal
: "${CYAN_BRANCH:=#39ff14}"        # branch do git no prompt (verde neon)
: "${TERMINAL_OPACITY:=0.88}"
: "${TERMINAL_BLUR:=1}"            # blur atrás do terminal (Blur my Shell › Aplicativos)
: "${DOCK_ICON_SIZE:=40}"
: "${GLASS_BLUR:=10}"               # desfoque do vidro da dock e do painel (0 = transparente, 48 = fosco)
: "${GLASS_TINT:=}"                 # cor opcional no vidro da dock e do painel, ex.: #06b6d4 (vazio = só blur)
: "${DOCK_PEEK_MS:=1500}"          # ao trocar de área de trabalho a dock aparece por X ms (0 = não)
: "${NIGHT_LIGHT_TEMP:=3500}"      # Kelvin; o padrão do GNOME (2700) é bem alaranjado
: "${USE_LOCATION:=1}"             # localização com precisão de cidade, para o pôr/nascer do sol
: "${CLIPBOARD_KEY:=<Super>v}"
: "${SETUP_PYTHON:=/usr/bin/python3}"

readonly CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
readonly DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
readonly EXT_DIR="$DATA_HOME/gnome-shell/extensions"
readonly BACKUP_ROOT="$HOME/setup-ubuntu-backup"
readonly USER_NAME="${USER:-$(id -un)}"
readonly EXT_BLUR=blur-my-shell@aunetx
readonly EXT_CLIP=clipboard-indicator@tudmotu.com
readonly EXT_TILE=tilingshell@ferrarodomenico.com
readonly EXT_UBUNTU_TILING=tiling-assistant@ubuntu.com
readonly EXT_PEEK=dock-peek@setup-ubuntu     # extensão local, gerada pelo script
readonly EXTENSIONS=("$EXT_BLUR" "$EXT_CLIP")
readonly RETIRED_EXTENSIONS=("$EXT_TILE")   # instaladas por versões anteriores do script
readonly PACKAGES=(zsh zsh-autosuggestions zsh-syntax-highlighting starship fonts-inter fonts-hack
                   gnome-shell-extension-prefs python3-gi dconf-cli libglib2.0-bin)
# Caminhos do dconf que o script altera (salvos à parte para a restauração)
readonly DCONF_PATHS=(/org/gnome/desktop/interface/ /org/gnome/desktop/wm/preferences/
                      /org/gnome/desktop/peripherals/touchpad/ /org/gnome/mutter/
                      /org/gnome/settings-daemon/plugins/color/ /org/gnome/system/location/
                      /org/gnome/shell/ /org/gnome/Ptyxis/)
readonly BLOCK_BEGIN="# >>> setup-ubuntu >>>"
readonly BLOCK_END="# <<< setup-ubuntu <<<"
readonly BLUR_PIPELINE=pipeline_setup_glass
readonly BLUR_PIPELINE_DOCK=pipeline_setup_glass_dock
readonly BLUR_PIPELINE_POPUP=pipeline_setup_glass_popup

# Paleta escura em tons de ciano (Ghostty e Ptyxis). Contraste do texto ≈ 14:1.
readonly PAL_BG='#0b1519' PAL_FG='#d3e8ed' PAL_CURSOR="$CYAN" PAL_SEL='#16505c'
readonly PALETTE=('#152229' '#f0717a' '#4fd6a5' '#e8c27c' '#5aa9f2' '#c59ff2' "$CYAN" '#c2d5db'
                  '#5a7884' '#ff8f97' '#7cefc2' '#f6d892' '#86c5ff' '#dbbbff' "$CYAN_LIGHT" '#eef8fa')

# --- Saída ---
if [[ -t 1 ]]; then
  C_B=$'\e[1m' C_C=$'\e[36m' C_G=$'\e[32m' C_Y=$'\e[33m' C_R=$'\e[31m' C_0=$'\e[0m'
else
  C_B='' C_C='' C_G='' C_Y='' C_R='' C_0=''
fi
STEP=0 TOTAL_STEPS=12
WARNINGS=() APPLIED=() INSTALLED_PKGS=() OK_EXTS=() NEED_RELOGIN=()
step() { STEP=$((STEP + 1)); printf '\n%s%s[%d/%d] %s%s\n' "$C_B" "$C_C" "$STEP" "$TOTAL_STEPS" "$*" "$C_0"; }
info() { printf '  • %s\n' "$*"; }
ok()   { printf '  %s✓%s %s\n' "$C_G" "$C_0" "$*"; }
warn() { printf '  %s!%s %s\n' "$C_Y" "$C_0" "$*" >&2; WARNINGS+=("$*"); }
die()  { printf '\n%s✗ %s%s\n' "$C_R" "$*" "$C_0" >&2; exit 1; }
trap 'printf "\n%s✗ Erro na linha %s: %s%s\n" "$C_R" "$LINENO" "$BASH_COMMAND" "$C_0" >&2' ERR
tildify() { printf '%s' "${1/#"$HOME"/\~}"; }

# --- Utilitários ---
pkg_installed() { [[ $(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null) == installed ]]; }
apt_has_candidate() {  # a saída do apt-cache é traduzida ("Candidato:" em pt-BR): força o locale C
  local c
  # o awk lê tudo (sem "exit") para o apt-cache não morrer de SIGPIPE com o pipefail ligado
  c=$(LC_ALL=C LANGUAGE='' apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ && !f {print $2; f = 1}')
  [[ -n $c && $c != "(none)" ]]
}
login_shell() { getent passwd "$USER_NAME" | cut -d: -f7; }

# gset [--schemadir DIR] SCHEMA KEY VALOR — só grava se a chave existir nesta versão
gset() {
  local opts=()
  if [[ $1 == --schemadir ]]; then opts=(--schemadir "$2"); shift 2; fi
  if [[ $(gsettings "${opts[@]}" writable "$1" "$2" 2>/dev/null) != true ]]; then
    warn "Chave ausente ou bloqueada: $1 $2 (ignorada)"
    return 0
  fi
  gsettings "${opts[@]}" set "$1" "$2" "$3" || warn "Falha ao gravar $1 $2 = $3"
}

ext_schemadir() {  # diretório de schemas compilados da extensão
  local d
  for d in "$EXT_DIR/$1/schemas" "/usr/share/gnome-shell/extensions/$1/schemas"; do
    [[ -f $d/gschemas.compiled ]] && { printf '%s\n' "$d"; return 0; }
  done
  return 1
}
xset() {  # xset UUID SCHEMA KEY VALOR
  local dir
  dir=$(ext_schemadir "$1") || { warn "Schemas de $1 não encontrados ($3 ignorada)"; return 0; }
  gset --schemadir "$dir" "$2" "$3" "$4"
}

# strv [--schemadir DIR] SCHEMA KEY add|remove ITEM... — edita listas sem duplicar itens
strv() {
  local dir=""
  if [[ $1 == --schemadir ]]; then dir=$2; shift 2; fi
  "$SETUP_PYTHON" -I - "$dir" "$@" <<'PY' || warn "Falha ao editar a lista $1 $2"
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

# Arquivos: tudo que o script cria/edita é registrado no backup antes da mudança
track_file() {  # track_file MODO CAMINHO  (MODO: file | block)
  local mode=$1 path=$2
  grep -qF -- $'\t'"$path"$'\t' "$BACKUP_DIR/files.tsv" 2>/dev/null && return 0
  if [[ $mode == block ]]; then
    printf 'block\t%s\t%s\n' "$path" "$([[ -e $path ]] && echo 1 || echo 0)" >>"$BACKUP_DIR/files.tsv"
  elif [[ -e $path ]]; then
    mkdir -p "$BACKUP_DIR/files$(dirname "$path")"
    cp -a -- "$path" "$BACKUP_DIR/files$path"
    printf 'saved\t%s\t\n' "$path" >>"$BACKUP_DIR/files.tsv"
  else
    printf 'absent\t%s\t\n' "$path" >>"$BACKUP_DIR/files.tsv"
  fi
}
install_if_changed() {  # install_if_changed TEMP DESTINO MODO
  local tmp=$1 dest=$2
  if [[ -f $dest ]] && cmp -s "$tmp" "$dest"; then
    rm -f "$tmp"; ok "$(tildify "$dest") (sem mudanças)"; return 0
  fi
  track_file "$3" "$dest"
  mkdir -p "$(dirname "$dest")"
  install -m 0644 "$tmp" "$dest"
  rm -f "$tmp"
  ok "$(tildify "$dest")"
}
real_path() { if [[ -L $1 ]]; then readlink -f -- "$1"; else printf '%s\n' "$1"; fi; }  # segue symlinks de dotfiles
write_managed() {  # write_managed DESTINO < conteúdo  (arquivo inteiro gerado pelo script)
  local dest tmp
  dest=$(real_path "$1")
  tmp=$(mktemp)
  cat >"$tmp"
  install_if_changed "$tmp" "$dest" file
}
strip_block() {  # remove o bloco gerenciado e linhas em branco no fim
  awk -v b="$BLOCK_BEGIN" -v e="$BLOCK_END" '
    $0 == b { skip = 1; next }
    $0 == e { skip = 0; next }
    !skip { lines[++n] = $0 }
    END { while (n > 0 && lines[n] ~ /^[[:space:]]*$/) n--; for (i = 1; i <= n; i++) print lines[i] }
  ' "$1"
}
upsert_block() {  # upsert_block ARQUIVO < conteúdo  (o resto do arquivo é preservado)
  local dest tmp
  dest=$(real_path "$1")
  tmp=$(mktemp)
  [[ -f $dest ]] && strip_block "$dest" >"$tmp"
  {
    [[ -s $tmp ]] && printf '\n'
    printf '%s\n' "$BLOCK_BEGIN"
    cat
    printf '%s\n' "$BLOCK_END"
  } >>"$tmp"
  install_if_changed "$tmp" "$dest" block
}

yaru_variant() {  # mesmo mapeamento accent → Yaru usado pelo libadwaita do Ubuntu
  case $1 in
    blue) echo blue ;; teal) echo prussiangreen ;; green) echo olive ;; yellow) echo yellow ;;
    orange) echo "" ;; red) echo red ;; pink) echo magenta ;; purple) echo purple ;;
    slate) echo sage ;; brown) echo wartybrown ;; *) return 1 ;;
  esac
}
terminal_desktop() { [[ $TERM_CHOICE == ghostty ]] && echo com.mitchellh.ghostty.desktop || echo org.gnome.Ptyxis.desktop; }
terminal_wm_class() { [[ $TERM_CHOICE == ghostty ]] && echo com.mitchellh.ghostty || echo org.gnome.Ptyxis; }

# --- 1. Verificações ---
preflight() {
  step "Verificando o ambiente"
  (( EUID != 0 )) || die "Não rode como root/sudo: o script pede sudo só quando precisa."
  [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] || die "Sem sessão D-Bus: rode num terminal dentro da sessão gráfica."
  [[ ${XDG_CURRENT_DESKTOP:-} == *GNOME* ]] || die "Sessão não é GNOME (XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-vazio})."
  local c
  for c in gnome-shell gsettings apt-get apt-cache dpkg-query getent fc-list; do
    command -v "$c" >/dev/null || die "Comando necessário não encontrado: $c"
  done
  case $TERMINAL_APP in auto | ghostty | ptyxis) ;; *) die "TERMINAL_APP deve ser auto, ghostty ou ptyxis";; esac
  yaru_variant "$ACCENT" >/dev/null || die "ACCENT inválido: $ACCENT"
  [[ $DOCK_PEEK_MS =~ ^[0-9]+$ ]] || die "DOCK_PEEK_MS deve ser um número de milissegundos"
  if [[ ! $GLASS_BLUR =~ ^[0-9]+$ ]] || (( GLASS_BLUR > 48 )); then die "GLASS_BLUR deve ser um número de 0 a 48"; fi
  [[ -z $GLASS_TINT || $GLASS_TINT =~ ^#[0-9A-Fa-f]{6}$ ]] || die "GLASS_TINT deve ser vazio ou uma cor #rrggbb (recebi '$GLASS_TINT')"
  for c in CYAN CYAN_USER CYAN_LIGHT CYAN_BRANCH; do
    [[ ${!c} =~ ^#[0-9A-Fa-f]{6}$ ]] || die "$c deve ser uma cor no formato #rrggbb (recebi '${!c}')"
  done

  local os_id="" os_ver=""
  if [[ -r /etc/os-release ]]; then
    # shellcheck source=/dev/null
    os_id=$(. /etc/os-release && printf '%s' "${ID:-}")
    # shellcheck source=/dev/null
    os_ver=$(. /etc/os-release && printf '%s' "${VERSION_ID:-}")
  fi
  [[ $os_id == ubuntu ]] || warn "Distribuição detectada: ${os_id:-?} (o script foi feito para Ubuntu)"
  [[ $os_ver == 26.04 ]] || warn "Feito para o Ubuntu 26.04; detectado ${os_ver:-?}. Seguindo com cautela."

  local shell_out
  shell_out=$(gnome-shell --version)
  SHELL_VERSION=""
  [[ $shell_out =~ ([0-9]+(\.[0-9]+)*) ]] && SHELL_VERSION=${BASH_REMATCH[1]}
  SHELL_MAJOR=${SHELL_VERSION%%.*}
  [[ $SHELL_MAJOR =~ ^[0-9]+$ ]] || die "Não consegui ler a versão do GNOME Shell."
  info "Ubuntu ${os_ver:-?} · GNOME Shell $SHELL_VERSION · sessão ${XDG_SESSION_TYPE:-?}"
  [[ ${XDG_SESSION_TYPE:-} == wayland ]] || warn "Sessão não é Wayland; o script foi testado para Wayland."
  (( SHELL_MAJOR >= 47 )) || warn "GNOME < 47 não tem accent-color nativo: só o tema Yaru será trocado."
  (( SHELL_MAJOR >= 49 )) && info "GNOME $SHELL_MAJOR não tem sessão X11: extensões novas exigem logout/login."

  # Estado anterior, gravado no backup para a restauração
  BEFORE_SHELL=$(login_shell)
  BEFORE_PKGS=() BEFORE_EXTS=()
  local p d
  for p in "${PACKAGES[@]}" ghostty; do pkg_installed "$p" && BEFORE_PKGS+=("$p"); done
  for d in "$EXT_DIR"/*/; do [[ -d $d ]] && BEFORE_EXTS+=("$(basename "$d")"); done
  ok "Ambiente compatível"
}

# --- 2. Pacotes ---
ensure_universe() {
  grep -rqsE '^(Components:.*[[:space:]]universe([[:space:]]|$)|deb .*[[:space:]]universe([[:space:]]|$))' \
    /etc/apt/sources.list /etc/apt/sources.list.d/ && return 0
  info "Habilitando o componente oficial 'universe' (Ghostty, Starship e plugins do zsh)"
  sudo add-apt-repository -y universe
}
install_packages() {
  step "Pacotes do sistema (APT oficial)"
  local want=("${PACKAGES[@]}") missing=() installable=() p
  [[ $TERMINAL_APP == ptyxis ]] || want+=(ghostty)
  for p in "${want[@]}"; do pkg_installed "$p" || missing+=("$p"); done

  if (( ${#missing[@]} == 0 )); then
    ok "Todos os pacotes já estão instalados (sudo não foi necessário)"
  else
    info "Serão instalados: ${missing[*]} (o sudo vai pedir sua senha)"
    ensure_universe
    sudo apt-get update -qq || warn "apt-get update falhou; tentando instalar assim mesmo"
    apt_has_candidate bash || die "Não consegui ler o índice do APT (apt-cache policy bash). Rode 'sudo apt update' e tente de novo."
    for p in "${missing[@]}"; do
      if apt_has_candidate "$p"; then installable+=("$p"); else warn "Pacote indisponível nos repositórios: $p"; fi
    done
    # Se nada além do Ghostty (prévia no universe) foi encontrado, o APT está com problema: melhor parar
    if (( ${#installable[@]} == 0 )) && [[ " ${missing[*]} " != " ghostty " ]]; then
      die "O APT não encontrou nenhum dos pacotes. Verifique a internet e rode 'sudo apt update'."
    fi
    if (( ${#installable[@]} )); then
      sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y "${installable[@]}"
      INSTALLED_PKGS=("${installable[@]}")
      ok "Instalados: ${installable[*]}"
    fi
  fi

  "$SETUP_PYTHON" -I -c 'import gi' 2>/dev/null || die "python3-gi é necessário (sudo apt install python3-gi)."
  command -v dconf >/dev/null || die "dconf não encontrado (sudo apt install dconf-cli)."

  if [[ $TERMINAL_APP != ptyxis ]] && command -v ghostty >/dev/null; then
    TERM_CHOICE=ghostty
  else
    [[ $TERMINAL_APP == ghostty ]] && warn "Ghostty não pôde ser instalado; usando Ptyxis."
    TERM_CHOICE=ptyxis
  fi
  ok "Terminal escolhido: $TERM_CHOICE"
}

# --- 3. Backup ---
make_backup() {
  step "Backup das configurações atuais"
  local ts i=0 p
  ts=$(date +%Y%m%d-%H%M%S)
  [[ -e $BACKUP_ROOT/$ts ]] && ts+="-$$"
  BACKUP_DIR="$BACKUP_ROOT/$ts"
  mkdir -p "$BACKUP_DIR/dconf" "$BACKUP_DIR/files"
  chmod 700 "$BACKUP_ROOT"   # o dump do dconf inclui histórico de comandos e afins
  dconf dump / >"$BACKUP_DIR/backup-dconf-$ts.ini"
  : >"$BACKUP_DIR/dconf/index.tsv"
  for p in "${DCONF_PATHS[@]}"; do
    i=$((i + 1))
    dconf dump "$p" >"$BACKUP_DIR/dconf/$i.ini"
    printf '%s\t%s\n' "$p" "$i.ini" >>"$BACKUP_DIR/dconf/index.tsv"
  done
  printf '%s\n' "$BEFORE_SHELL" >"$BACKUP_DIR/login-shell"
  printf '%s\n' "${BEFORE_EXTS[@]}" | sed '/^$/d' >"$BACKUP_DIR/extensions-before.txt"
  printf '%s\n' "${BEFORE_PKGS[@]}" | sed '/^$/d' >"$BACKUP_DIR/packages-before.txt"
  printf '%s\n' "${INSTALLED_PKGS[@]}" | sed '/^$/d' >"$BACKUP_DIR/packages-installed.txt"
  : >"$BACKUP_DIR/files.tsv"
  cat >"$BACKUP_DIR/LEIA-ME.txt" <<EOF
Backup criado por setup-ubuntu.sh em $(date '+%d/%m/%Y %H:%M').
Restaurar tudo:      ./setup-ubuntu.sh --restore $(tildify "$BACKUP_DIR")
Restaurar só o dconf: dconf load / < backup-dconf-$ts.ini
EOF
  [[ -e $BACKUP_ROOT/original ]] || ln -s "$ts" "$BACKUP_ROOT/original"
  ok "Backup em $(tildify "$BACKUP_DIR") (dconf completo + seções alteradas)"
}

# --- 4. Aparência ---
apply_appearance() {
  step "Aparência: modo escuro, destaque '$ACCENT' e fontes"
  local iface=org.gnome.desktop.interface variant theme icons
  gset $iface color-scheme "'prefer-dark'"
  gset $iface accent-color "'$ACCENT'"
  variant=$(yaru_variant "$ACCENT")
  theme="Yaru${variant:+-$variant}-dark"
  if [[ -d /usr/share/themes/$theme ]]; then
    gset $iface gtk-theme "'$theme'"
  else
    warn "Tema $theme não encontrado; apps GTK3 ficam com o tema atual"
  fi
  icons=$(gsettings get $iface icon-theme | tr -d "'")
  if [[ $icons == Yaru* && -d /usr/share/icons/$theme ]]; then
    gset $iface icon-theme "'$theme'"
  elif [[ $icons != Yaru* ]]; then
    info "Tema de ícones próprio mantido: $icons"
  fi
  ok "GTK4/libadwaita e Shell: accent-color '$ACCENT' · GTK3 e ícones: $theme"

  APPLIED+=("Modo escuro + destaque $ACCENT nativo (GTK3/ícones: $theme)")

  # Fontes. "fc-list -q" em vez de "fc-list | grep -q": com pipefail o grep -q fecha o pipe
  # cedo, o fc-list morre de SIGPIPE e a fonte instalada parece ausente.
  local ui_family=${UI_FONT% *} ui_size=${UI_FONT##* } mono_family=${MONO_FONT% *}
  if fc-list -q "$ui_family"; then
    gset $iface font-name "'$UI_FONT'"
    gset $iface document-font-name "'$UI_FONT'"
    gset org.gnome.desktop.wm.preferences titlebar-font "'$ui_family Bold $ui_size'"
    ok "Fonte da interface: $UI_FONT"
    APPLIED+=("$UI_FONT na interface")
  else
    warn "$ui_family não encontrada pelo fontconfig; fonte da interface não alterada"
  fi
  if fc-list -q "$mono_family"; then
    gset $iface monospace-font-name "'$MONO_FONT'"
    ok "Fonte monoespaçada: $MONO_FONT"
    APPLIED+=("$MONO_FONT como monoespaçada do sistema; $mono_family também no terminal")
  else
    warn "$mono_family não encontrada pelo fontconfig; fonte monoespaçada não alterada"
  fi
}

# --- 5. Luz noturna ---
apply_night_light() {
  step "Luz noturna automática (pôr do sol → nascer do sol)"
  local c=org.gnome.settings-daemon.plugins.color
  gset $c night-light-enabled true
  gset $c night-light-schedule-automatic true
  gset $c night-light-temperature "uint32 $NIGHT_LIGHT_TEMP"
  gset $c night-light-schedule-from 18.5   # só usados se a localização não estiver disponível
  gset $c night-light-schedule-to 6.5
  if [[ $USE_LOCATION == 1 ]]; then
    gset org.gnome.system.location enabled true
    gset org.gnome.system.location max-accuracy-level "'city'"
    ok "Localização ligada com precisão de cidade (necessária para calcular o pôr do sol)"
  else
    info "USE_LOCATION=0: sem localização, a luz noturna usa 18:30–06:30"
  fi
  APPLIED+=("Luz noturna automática (${NIGHT_LIGHT_TEMP}K)")
}

# --- 6. Áreas de trabalho, touchpad e Alt+Tab ---
apply_workspaces() {
  step "Áreas de trabalho, gestos e Alt+Tab por área"
  gset org.gnome.mutter dynamic-workspaces true
  # Gestos de 3 dedos são nativos e não têm chave própria; só exigem o touchpad ligado
  gset org.gnome.desktop.peripherals.touchpad send-events "'enabled'"
  info "Gestos de 3 dedos: nativos no GNOME/Wayland (← → troca de área, ↑ visão geral)"
  # No Ubuntu, Alt+Tab é o alternador de janelas e Super+Tab o de aplicativos; os dois ficam por área
  gset org.gnome.shell.window-switcher current-workspace-only true
  gset org.gnome.shell.app-switcher current-workspace-only true
  local kb=org.gnome.desktop.wm.keybindings
  ok "Janelas $(gsettings get $kb switch-windows) e aplicativos $(gsettings get $kb switch-applications): só a área atual"
  APPLIED+=("Alt+Tab e Super+Tab mostram só a área de trabalho atual; gestos de 3 dedos ativos")
}

# --- 7. Dock ---
apply_dock() {
  step "Ubuntu Dock: embaixo, centralizada e com auto-ocultar inteligente"
  local d=org.gnome.shell.extensions.dash-to-dock
  if ! gsettings list-keys $d >/dev/null 2>&1; then
    warn "Schema da Ubuntu Dock não encontrado; etapa ignorada"
    return 0
  fi
  gset $d dock-position "'BOTTOM'"
  gset $d extend-height false                # sem "modo painel": dock flutuante e centralizada
  gset $d dash-max-icon-size "$DOCK_ICON_SIZE"
  gset $d icon-size-fixed true
  gset $d dock-fixed false                   # libera o auto-ocultar
  gset $d autohide true
  gset $d intellihide true
  gset $d intellihide-mode "'ALL_WINDOWS'"   # esconde quando uma janela encosta (dodge windows)
  gset $d transparency-mode "'DEFAULT'"      # o Blur my Shell cuida do fundo
  gset $d custom-background-color false
  gset $d isolate-workspaces true            # indicadores e apps abertos só da área atual
  ok "Dock embaixo, ícones ${DOCK_ICON_SIZE}px, esconde quando uma janela a sobrepõe"
  ok "Dock mostra só os apps abertos na área de trabalho atual"
  APPLIED+=("Dock embaixo, centralizada, ícones ${DOCK_ICON_SIZE}px, auto-ocultar inteligente")
  APPLIED+=("Dock mostra só os apps abertos na área de trabalho atual")
}

# --- 8. Extensões ---
ego_install() {  # baixa a versão certa para este Shell e imprime o número dela
  "$SETUP_PYTHON" -I - "$1" "$SHELL_VERSION" "$EXT_DIR" <<'PY'
import io, json, os, shutil, sys, time, urllib.error, urllib.parse, urllib.request, zipfile
uuid, shell, root = sys.argv[1:4]
base = "https://extensions.gnome.org"  # mesma API do gext: extension-info → download_url

def fetch(url, timeout):
    req = urllib.request.Request(url, headers={"User-Agent": "setup-ubuntu.sh"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code == 404:
                sys.exit(f"{uuid}: sem versão para o GNOME {shell}")
            if e.code < 500 or attempt == 2:
                sys.exit(f"{uuid}: HTTP {e.code}")
        except (urllib.error.URLError, TimeoutError) as e:
            if attempt == 2:
                sys.exit(f"{uuid}: falha de rede ({e})")
        time.sleep(2 * (attempt + 1))

try:
    info = json.loads(fetch(f"{base}/extension-info/?" + urllib.parse.urlencode({"uuid": uuid, "shell_version": shell}), 30))
except ValueError:
    sys.exit(f"{uuid}: resposta inválida do extensions.gnome.org")
if not info.get("download_url"):
    sys.exit(f"{uuid}: sem versão para o GNOME {shell}")
data = fetch(base + info["download_url"], 120)
dest = os.path.join(root, uuid)
tmp = dest + ".tmp"
shutil.rmtree(tmp, ignore_errors=True)
try:
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        real = os.path.realpath(tmp)
        for n in z.namelist():  # recusa caminhos que saiam da pasta da extensão
            p = os.path.realpath(os.path.join(tmp, n))
            if p != real and not p.startswith(real + os.sep):
                sys.exit(f"{uuid}: zip com caminho inválido")
        z.extractall(tmp)
except zipfile.BadZipFile:
    sys.exit(f"{uuid}: download corrompido")
if not os.path.isfile(os.path.join(tmp, "metadata.json")):
    shutil.rmtree(tmp, ignore_errors=True)
    sys.exit(f"{uuid}: pacote sem metadata.json")
shutil.rmtree(dest, ignore_errors=True)
os.rename(tmp, dest)
print(info.get("version", "?"))
PY
}
compile_schemas() {
  local d="$EXT_DIR/$1/schemas"
  [[ -d $d ]] || return 0
  if [[ ! -f $d/gschemas.compiled || -n $(find "$d" -name '*.gschema.xml' -newer "$d/gschemas.compiled" -print -quit) ]]; then
    glib-compile-schemas "$d" || warn "glib-compile-schemas falhou para $1"
  fi
}
shell_dump_had() {  # shell_dump_had BACKUP PADRÃO: o dump de /org/gnome/shell/ do backup casa com o padrão?
  local f
  f=$(awk -F'\t' '$1 == "/org/gnome/shell/" {print $2}' "$1/dconf/index.tsv" 2>/dev/null)
  [[ -n $f ]] && grep -qE -- "$2" "$1/dconf/$f"
}
remove_retired_extensions() {
  # Só remove o que o script instalou: o que já existia antes do primeiro backup fica
  local orig=$BACKUP_ROOT/original uuid removed=0
  [[ -f $orig/extensions-before.txt ]] || return 0
  for uuid in "${RETIRED_EXTENSIONS[@]}"; do
    if [[ ! -d $EXT_DIR/$uuid ]] || grep -qxF "$uuid" "$orig/extensions-before.txt"; then continue; fi
    strv org.gnome.shell enabled-extensions remove "$uuid"
    rm -rf -- "${EXT_DIR:?}/$uuid"
    dconf reset -f "/org/gnome/shell/extensions/${uuid%%@*}/"
    ok "Removida: $uuid (instalada por uma versão anterior do script)"
    removed=1
  done
  (( removed )) || return 0
  APPLIED+=("Tiling Shell removido")
  # O Tiling Assistant do Ubuntu foi desligado junto com a instalação do Tiling Shell; volta,
  # a menos que já estivesse desligado antes do primeiro backup
  if ! shell_dump_had "$orig" "^disabled-extensions=.*'$EXT_UBUNTU_TILING'"; then
    strv org.gnome.shell disabled-extensions remove "$EXT_UBUNTU_TILING"
    ok "Tiling Assistant do Ubuntu reativado (Super+setas e arrastar para as bordas)"
    APPLIED+=("Tiling Assistant do Ubuntu de volta (encaixe nativo de janelas)")
  fi
  return 0
}
dock_peek_js() {
  cat <<'EOF'
// Gerado por setup-ubuntu.sh: ao trocar de área de trabalho, a Ubuntu Dock aparece por um
// instante (mostrando os apps abertos naquela área) e depois volta ao auto-ocultar.
import GLib from 'gi://GLib';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const DOCK_UUID = 'ubuntu-dock@ubuntu.com';
EOF
  printf 'const PEEK_MS = %d;\n' "$DOCK_PEEK_MS"
  cat <<'EOF'

export default class DockPeekExtension extends Extension {
    enable() {
        this._docking = null;
        this._timeoutId = 0;
        this._peeking = new Set();
        // Mesmo módulo que a Ubuntu Dock já carregou (mesma URI = mesma instância)
        const dock = Main.extensionManager.lookup(DOCK_UUID);
        if (dock) {
            import(dock.dir.get_child('docking.js').get_uri())
                .then(m => { this._docking = m; })
                .catch(e => console.error(`${this.uuid}: ${e}`));
        }
        this._wsId = global.workspace_manager.connect('active-workspace-changed', () => this._peek());
    }

    disable() {
        global.workspace_manager.disconnect(this._wsId);
        this._release();
        this._docking = null;
    }

    _docks() {
        const DockManager = this._docking?.DockManager;
        return DockManager?.getDefault() ? DockManager.allDocks : [];
    }

    _peek() {
        if (Main.overview.visible)
            return;
        // requires-visibility é o pedido que a própria dock usa (ex.: app urgente):
        // ela aparece mesmo com janela por cima e volta ao intellihide quando é solto
        for (const dock of this._docks()) {
            if (!dock.dash.requiresVisibility) {
                dock.dash.requiresVisibility = true;
                this._peeking.add(dock.dash);
            }
        }
        if (this._timeoutId)
            GLib.source_remove(this._timeoutId);
        this._timeoutId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, PEEK_MS, () => {
            this._timeoutId = 0;
            this._release();
            return GLib.SOURCE_REMOVE;
        });
    }

    _release() {
        if (this._timeoutId) {
            GLib.source_remove(this._timeoutId);
            this._timeoutId = 0;
        }
        for (const dash of this._peeking) {
            try {
                // não solta se a própria dock pediu visibilidade nesse meio-tempo
                if (!dash._requiresVisibilityTimeout)
                    dash.requiresVisibility = false;
            } catch {}  // dock recriada (mudou monitor/configuração): a dash antiga já foi destruída
        }
        this._peeking.clear();
    }
}
EOF
}
install_dock_peek() {
  local dir=$EXT_DIR/$EXT_PEEK new=0
  if (( DOCK_PEEK_MS == 0 )); then
    if [[ -d $dir ]]; then
      strv org.gnome.shell enabled-extensions remove "$EXT_PEEK"
      rm -rf -- "${dir:?}"
      ok "Dock ao trocar de área: desligado (DOCK_PEEK_MS=0)"
    fi
    return 0
  fi
  # O Shell só carrega código novo de extensão depois de logout/login
  if [[ ! -f $dir/extension.js ]] || ! cmp -s <(dock_peek_js) "$dir/extension.js"; then new=1; fi
  printf '{\n  "uuid": "%s",\n  "name": "Dock ao trocar de área",\n  "description": "%s",\n  "shell-version": ["%s"],\n  "version": 1\n}\n' \
    "$EXT_PEEK" "Mostra a Ubuntu Dock por um instante ao trocar de área de trabalho (gerada por setup-ubuntu.sh)" \
    "$SHELL_MAJOR" | write_managed "$dir/metadata.json"
  dock_peek_js | write_managed "$dir/extension.js"
  OK_EXTS+=("$EXT_PEEK")
  if (( new )); then
    [[ " ${NEED_RELOGIN[*]} " == *"extensões"* ]] || NEED_RELOGIN+=("as extensões novas (o Wayland não recarrega o Shell)")
  fi
  local secs
  printf -v secs '%d,%d' $((DOCK_PEEK_MS / 1000)) $((DOCK_PEEK_MS % 1000 / 100))
  ok "Dock aparece por ${secs}s ao trocar de área de trabalho ($EXT_PEEK)"
  APPLIED+=("Dock aparece por ${secs}s ao trocar de área de trabalho")
}
install_extensions() {
  step "Extensões: Blur my Shell e Clipboard Indicator"
  remove_retired_extensions
  mkdir -p "$EXT_DIR"
  local uuid ver
  for uuid in "${EXTENSIONS[@]}"; do
    if [[ -f $EXT_DIR/$uuid/metadata.json ]]; then
      ok "$uuid já instalada (o Shell busca atualizações sozinho)"
    elif ver=$(ego_install "$uuid"); then
      ok "$uuid v$ver baixada do extensions.gnome.org"
      [[ " ${NEED_RELOGIN[*]} " == *"extensões"* ]] || NEED_RELOGIN+=("as extensões novas (o Wayland não recarrega o Shell)")
    else
      warn "Não foi possível instalar $uuid (sem rede? rode o script de novo depois)"
      continue
    fi
    compile_schemas "$uuid"
    grep -q "\"$SHELL_MAJOR\"" "$EXT_DIR/$uuid/metadata.json" || warn "$uuid não declara suporte ao GNOME $SHELL_MAJOR"
    OK_EXTS+=("$uuid")
  done
  install_dock_peek
  (( ${#OK_EXTS[@]} )) || { warn "Nenhuma extensão instalada"; return 0; }

  strv org.gnome.shell enabled-extensions add "${OK_EXTS[@]}"
  strv org.gnome.shell disabled-extensions remove "${OK_EXTS[@]}"
  gset org.gnome.shell disable-user-extensions false
  ok "Ativadas: ${OK_EXTS[*]}"
  APPLIED+=("Extensões instaladas e ativadas: ${OK_EXTS[*]}")
}

# --- 9. Configuração das extensões ---
blur_pipeline() {  # cria/atualiza os pipelines "Vidro" sem mexer nos outros pipelines do usuário
  "$SETUP_PYTHON" -I - "$1" "$BLUR_PIPELINE" "$BLUR_PIPELINE_DOCK" "$BLUR_PIPELINE_POPUP" "$GLASS_TINT" "$GLASS_BLUR" "$(blur_has refraction && echo 1)" <<'PY'
import sys
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib
schemadir, pid, pid_dock, pid_popup, tint, glass_blur, has_refraction = sys.argv[1:8]
src = Gio.SettingsSchemaSource.new_from_directory(schemadir, Gio.SettingsSchemaSource.get_default(), False)
schema = src.lookup("org.gnome.shell.extensions.blur-my-shell", False)
if schema is None or not schema.has_key("pipelines"):
    sys.exit("esta versão do Blur my Shell não tem 'pipelines'")
s = Gio.Settings.new_full(schema, None, None)
V = GLib.Variant

def effect(kind, eid, **params):
    def pack(v):
        if isinstance(v, tuple):
            return V("(dddd)", v)
        return V("d", v) if isinstance(v, float) else V("i", v)
    return V("a{sv}", {"type": V("s", kind), "id": V("s", eid),
                       "params": V("a{sv}", {k: pack(v) for k, v in params.items()})})

# Fosco claro para o que ocupa a tela toda (visão geral, bloqueio, captura, terminal)
glass = {
    "name": V("s", "Vidro fosco (setup-ubuntu)"),
    "effects": V("av", [
        effect("dual_kawase_blur", "setup_glass_blur", unscaled_radius=40, brightness=0.85),
        effect("luminosity", "setup_glass_vibrancy", saturation_multiplicator=1.2),
        effect("noise", "setup_glass_grain", noise=0.03, lightness=0.5),
    ]),
}
# Dock e painel: vidro claro no estilo Liquid Glass do iOS (efeito "refraction" do Blur my Shell:
# bordas que curvam o fundo, brilho nas bordas e um véu leitoso), sem escurecer o que está atrás
rgb = tuple(int(tint[i:i + 2], 16) / 255 for i in (1, 3, 5)) if tint else (1.0, 1.0, 1.0)
if has_refraction:
    dock_effects = [
        effect("luminosity", "setup_dock_vibrancy", saturation_multiplicator=1.15),
        effect("refraction", "setup_dock_liquid", blur_radius=float(glass_blur), tint=0.25 if tint else 0.12,
               tint_color=rgb + (1.0,), shadow=0.12),
        effect("noise", "setup_dock_grain", noise=0.03, lightness=0.5),
    ]
else:  # Blur my Shell sem o efeito: blur claro, sem escurecer
    dock_effects = [
        effect("dual_kawase_blur", "setup_dock_blur", unscaled_radius=max(int(glass_blur), 1) * 2, brightness=1.0),
        effect("luminosity", "setup_dock_vibrancy", saturation_multiplicator=1.15),
        effect("color", "setup_dock_tint", color=rgb + (0.25 if tint else 0.12,), blend_mode=0),
        effect("noise", "setup_dock_grain", noise=0.03, lightness=0.5),
    ]
glass_dock = {"name": V("s", "Liquid Glass claro (setup-ubuntu)"), "effects": V("av", dock_effects)}

# Menus, notificações e afins: o mesmo vidro, com véu escuro (como o material escuro do macOS/iOS)
# para o texto branco continuar legível sobre janelas claras
dark = (0.11, 0.11, 0.12)
if has_refraction:
    popup_effects = [
        effect("luminosity", "setup_popup_vibrancy", saturation_multiplicator=1.2),
        effect("refraction", "setup_popup_liquid", blur_radius=18.0, tint=0.38, tint_color=dark + (1.0,), shadow=0.12),
        effect("noise", "setup_popup_grain", noise=0.03, lightness=0.5),
    ]
else:
    popup_effects = [
        effect("dual_kawase_blur", "setup_popup_blur", unscaled_radius=40, brightness=0.6),
        effect("luminosity", "setup_popup_vibrancy", saturation_multiplicator=1.2),
        effect("noise", "setup_popup_grain", noise=0.03, lightness=0.5),
    ]
glass_popup = {"name": V("s", "Liquid Glass escuro (setup-ubuntu)"), "effects": V("av", popup_effects)}
cur = s.get_value("pipelines")
out = {}
for i in range(cur.n_children()):
    entry = cur.get_child_value(i)
    fields = entry.get_child_value(1)
    out[entry.get_child_value(0).get_string()] = {
        f.get_child_value(0).get_string(): f.get_child_value(1).get_variant()
        for f in (fields.get_child_value(j) for j in range(fields.n_children()))
    }
out[pid] = glass
out[pid_dock] = glass_dock
out[pid_popup] = glass_popup
new = V("a{sa{sv}}", out)
if not new.equal(cur):
    s.set_value("pipelines", new)
    Gio.Settings.sync()
PY
}
blur_has() {  # o Blur my Shell instalado registra esses efeitos?
  local e
  for e in "$@"; do
    grep -rqsE --include='*.js' "^[[:space:]]+$e: \{" "$EXT_DIR/$EXT_BLUR" || return 1
  done
}
blur_has_effects() { blur_has dual_kawase_blur luminosity color noise; }  # a partir da v76
bms_set() {  # bms_set COMPONENTE CHAVE VALOR: só grava se a chave existir nesta versão do Blur my Shell
  local dir s=org.gnome.shell.extensions.blur-my-shell.$1
  dir=$(ext_schemadir "$EXT_BLUR")
  grep -qxF -- "$2" <<<"$(gsettings --schemadir "$dir" list-keys "$s" 2>/dev/null)" || return 0
  xset "$EXT_BLUR" "$s" "$2" "$3"
}
configure_blur() {
  local dir s=org.gnome.shell.extensions.blur-my-shell c k
  local p=$BLUR_PIPELINE pd=$BLUR_PIPELINE_DOCK pp=$BLUR_PIPELINE_POPUP
  dir=$(ext_schemadir "$EXT_BLUR")
  if ! blur_has_effects; then
    info "Esta versão do Blur my Shell não tem os efeitos do 'Vidro'; usando o pipeline padrão dela"
    p=pipeline_default pd=pipeline_default pp=pipeline_default
  elif blur_pipeline "$dir"; then
    ok "Pipelines: Liquid Glass claro, Liquid Glass escuro e vidro fosco"
  else
    warn "Pipelines do vidro não criados; usando o pipeline padrão da extensão"
    p=pipeline_default pd=pipeline_default pp=pipeline_default
  fi
  # Onde cada vidro vai, à moda do macOS:
  #   Liquid Glass claro   barra de cima, dock e pastas de apps
  #   Liquid Glass escuro  menus, Configurações rápidas, calendário, notificações, Alt+Tab,
  #                        avisos de volume/brilho e diálogos (texto branco precisa de contraste)
  #   fosco claro          visão geral, tela de bloqueio, captura de tela e terminal
  local -A where=([panel]=$pd [dash-to-dock]=$pd [appfolder]=$pd [popup]=$pp
                  [overview]=$p [lockscreen]=$p [screenshot]=$p)
  for c in panel dash-to-dock appfolder popup overview lockscreen screenshot; do
    if ! gsettings --schemadir "$dir" list-keys "$s.$c" >/dev/null 2>&1; then
      info "Componente '$c' não existe nesta versão do Blur my Shell (ignorado)"
      continue
    fi
    xset "$EXT_BLUR" "$s.$c" blur true
    xset "$EXT_BLUR" "$s.$c" pipeline "'${where[$c]}'"
  done
  # Barra e dock com blur dinâmico: desfocam também as janelas que passam por baixo (o estático
  # só desfoca o papel de parede e vira um bloco opaco sobre uma janela); fundo do tema transparente
  bms_set panel static-blur false
  bms_set panel override-background true
  bms_set dash-to-dock static-blur false
  bms_set dash-to-dock override-background true
  bms_set dash-to-dock style-dash-to-dock 0
  # Tudo que o componente de menus sabe desfocar
  bms_set popup static-blur false
  bms_set popup override-background true
  for k in menus submenus quick-settings calendar notifications switchers osds dialogs behind-dialogs \
           screenshot resize-popups candidates keyboard; do
    bms_set popup "blur-$k" true
  done
  ok "Liquid Glass claro: barra de cima, dock e pastas (desfoque $GLASS_BLUR${GLASS_TINT:+, tom $GLASS_TINT})"
  ok "Liquid Glass escuro: menus, Configurações rápidas, notificações, Alt+Tab, volume/brilho e diálogos"
  ok "Vidro fosco: visão geral, tela de bloqueio e captura de tela"
  if [[ $TERMINAL_BLUR == 1 ]]; then
    # Blur atrás da janela do terminal: o fundo translúcido dele vira vidro fosco
    xset "$EXT_BLUR" "$s.applications" blur true
    xset "$EXT_BLUR" "$s.applications" enable-all false
    strv --schemadir "$dir" "$s.applications" whitelist add "$(terminal_wm_class)"
    xset "$EXT_BLUR" "$s.applications" opacity 255          # texto do terminal 100% opaco
    xset "$EXT_BLUR" "$s.applications" dynamic-opacity false
    xset "$EXT_BLUR" "$s.applications" blur-on-overview false
    xset "$EXT_BLUR" "$s.applications" pipeline "'$p'"
    ok "Blur atrás do terminal ($(terminal_wm_class))"
  fi
  APPLIED+=("Liquid Glass na barra de cima, dock, pastas, menus, notificações, Alt+Tab e volume/brilho")
  APPLIED+=("Vidro fosco na visão geral, tela de bloqueio, captura de tela e atrás do terminal")
}
configure_clipboard() {
  local s=org.gnome.shell.extensions.clipboard-indicator
  xset "$EXT_CLIP" $s enable-keybindings true
  xset "$EXT_CLIP" $s toggle-menu "['$CLIPBOARD_KEY']"
  xset "$EXT_CLIP" $s history-size 50
  xset "$EXT_CLIP" $s move-item-first true
  # Super+V abria a lista de notificações, que segue em Super+M
  strv org.gnome.shell.keybindings toggle-message-tray remove "$CLIPBOARD_KEY"
  ok "Clipboard Indicator: histórico de 50 itens em $CLIPBOARD_KEY"
  APPLIED+=("Histórico da área de transferência em $CLIPBOARD_KEY (notificações em Super+M)")
}
configure_extensions() {
  step "Configurando as extensões"
  if ext_schemadir "$EXT_BLUR" >/dev/null; then configure_blur; fi
  if ext_schemadir "$EXT_CLIP" >/dev/null; then configure_clipboard; fi
  return 0
}

# --- 10. Terminal ---
ghostty_theme() {
  printf '# Escuro em tons de ciano (setup-ubuntu.sh)\n'
  printf 'background = %s\nforeground = %s\n' "$PAL_BG" "$PAL_FG"
  printf 'cursor-color = %s\ncursor-text = %s\n' "$PAL_CURSOR" "$PAL_BG"
  printf 'selection-background = %s\nselection-foreground = %s\n' "$PAL_SEL" "${PALETTE[15]}"
  local i
  for i in "${!PALETTE[@]}"; do printf 'palette = %d=%s\n' "$i" "${PALETTE[$i]}"; done
}
ptyxis_palette() {
  printf '[Palette]\nName=Ciano (setup-ubuntu)\n'
  printf 'Background=%s\nForeground=%s\nCursor=%s\n' "$PAL_BG" "$PAL_FG" "$PAL_CURSOR"
  local i
  for i in "${!PALETTE[@]}"; do printf 'Color%d=%s\n' "$i" "${PALETTE[$i]}"; done
}
configure_ghostty() {
  ghostty_theme | write_managed "$CONFIG_HOME/ghostty/themes/setup-ciano"
  # Só tema ciano, fonte e fundo translúcido; o resto fica no padrão do Ghostty
  write_managed "$CONFIG_HOME/ghostty/config.ghostty" <<EOF
# Gerado por setup-ubuntu.sh (Ghostty 1.3 · Ubuntu 26.04)
theme = setup-ciano
font-family = ${MONO_FONT% *}
background-opacity = $TERMINAL_OPACITY
# background-blur só funciona no KDE/macOS; no GNOME o blur vem do Blur my Shell
# O "colar" do Clipboard Indicator envia Ctrl+Shift+Insert quando o foco é um terminal
keybind = ctrl+shift+insert=paste_from_clipboard
EOF
  [[ -f $CONFIG_HOME/ghostty/config ]] &&
    info "Existe também ~/.config/ghostty/config (legado); o config.ghostty é lido depois e prevalece"
  return 0
}
configure_ptyxis() {
  local p=org.gnome.Ptyxis uuid uuids
  ptyxis_palette | write_managed "$DATA_HOME/org.gnome.Ptyxis/palettes/setup-ciano.palette"
  gset $p use-system-font true          # segue a fonte monoespaçada do sistema
  gset $p interface-style "'dark'"
  uuid=$(gsettings get $p default-profile-uuid | tr -d "'")
  uuids=$(gsettings get $p profile-uuids)
  local created=0
  if [[ -z $uuid || $uuids != *"'$uuid'"* ]]; then
    uuid=""
    [[ $uuids =~ ([0-9a-f]{32}) ]] && uuid=${BASH_REMATCH[1]}
    if [[ -z $uuid ]]; then  # Ptyxis nunca aberto: cria o perfil padrão como ele mesmo faria
      uuid=$(tr -d '-' </proc/sys/kernel/random/uuid)
      gset $p profile-uuids "['$uuid']"
      created=1
    fi
    gset $p default-profile-uuid "'$uuid'"
  fi
  local prof="org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/$uuid/"
  (( created )) && gset "$prof" label "'Padrão'"
  gset "$prof" palette "'setup-ciano'"
  gset "$prof" opacity "$TERMINAL_OPACITY"
  ok "Ptyxis: paleta ciano, opacidade $TERMINAL_OPACITY, perfil $uuid"
}
configure_terminal() {
  step "Terminal: $TERM_CHOICE"
  if [[ $TERM_CHOICE == ghostty ]]; then configure_ghostty; else configure_ptyxis; fi
  # Ctrl+Alt+T e "Abrir no terminal" usam xdg-terminal-exec; este arquivo define a preferência
  {
    printf '# setup-ubuntu.sh: terminal padrão (xdg-terminal-exec), em ordem de preferência\n'
    terminal_desktop
    if [[ $TERM_CHOICE == ghostty ]]; then printf 'org.gnome.Ptyxis.desktop:new-window\n'; fi
  } | write_managed "$CONFIG_HOME/ubuntu-xdg-terminals.list"
  strv org.gnome.shell favorite-apps add "$(terminal_desktop)"
  APPLIED+=("Terminal $TERM_CHOICE: só tema ciano e fundo translúcido (${TERMINAL_OPACITY}) com blur; padrão no Ctrl+Alt+T")
}

# --- 11. Zsh + Starship ---
starship_config() {  # prompt usuário@máquina:pasta (branch)$ com as cores das opções
  cat <<'EOF'
# Gerado por setup-ubuntu.sh — prompt no formato do Ubuntu, em ciano:
#   dev@zucchi:~/pasta$            fora de repositório
#   dev@zucchi:~/projeto (main)$   dentro de um repositório git
# Cores: opções CYAN* do setup-ubuntu.sh, que regenera este arquivo
"$schema" = "https://starship.rs/config-schema.json"
add_newline = false
palette = "ciano"
format = "$username$hostname$directory$git_branch$character"

EOF
  printf '[palettes.ciano]\nsimbolo = "%s"  # CYAN\nusuario = "%s"  # CYAN_USER\npasta   = "%s"  # CYAN_LIGHT\nbranch  = "%s"  # CYAN_BRANCH\n' \
    "$CYAN" "$CYAN_USER" "$CYAN_LIGHT" "$CYAN_BRANCH"
  cat <<'EOF'

[username]
show_always = true
style_user = "bold usuario"
style_root = "bold usuario"
format = "[$user]($style)"

[hostname]
ssh_only = false
ssh_symbol = ""
style = "bold usuario"
format = "[@$hostname]($style):"

[directory]
style = "bold pasta"
format = "[$path]($style)"
truncation_length = 0
truncate_to_repo = false
read_only = ""

[git_branch]
style = "branch"
format = ' [\($branch\)]($style)'

[character]
format = "$symbol "
success_symbol = '[\$](bold simbolo)'
error_symbol = '[\$](bold simbolo)'
vimcmd_symbol = '[\$](bold branch)'
EOF
}
configure_shell() {
  step "Shell: Zsh + Starship + plugins"
  if ! command -v zsh >/dev/null; then
    warn "zsh não está instalado: etapa do shell pulada (instale o pacote e rode o script de novo)"
    return 0
  fi
  command -v starship >/dev/null || warn "starship não está instalado: o zsh funciona, mas sem o prompt personalizado"
  upsert_block "$HOME/.zshenv" <<'EOF'
# O compinit é chamado no ~/.zshrc (evita rodar duas vezes com o /etc/zsh/zshrc do Ubuntu)
skip_global_compinit=1
EOF
  upsert_block "$HOME/.zprofile" <<'EOF'
# O zsh não lê ~/.profile; isso mantém ~/.local/bin e afins no PATH da sessão
[[ -r $HOME/.profile ]] && emulate sh -c '. "$HOME/.profile"'
EOF
  upsert_block "$HOME/.zshrc" <<'EOF'
# Gerado por setup-ubuntu.sh — personalize fora deste bloco. Mantenha-o no fim do arquivo:
# o zsh-syntax-highlighting precisa ser o último a carregar.
typeset -U path PATH
path=("$HOME/.local/bin" $path)

HISTFILE="$HOME/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt EXTENDED_HISTORY HIST_IGNORE_ALL_DUPS HIST_IGNORE_SPACE HIST_REDUCE_BLANKS SHARE_HISTORY
setopt AUTO_CD INTERACTIVE_COMMENTS NO_BEEP

autoload -Uz compinit
compinit -d "${XDG_CACHE_HOME:-$HOME/.cache}/zcompdump-$ZSH_VERSION"
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# ↑/↓ buscam no histórico pelo que já foi digitado; Ctrl+←/→ pulam palavras
bindkey -e
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
for key in "${terminfo[kcuu1]}" '^[[A' '^[OA'; do [[ -n $key ]] && bindkey "$key" up-line-or-beginning-search; done
for key in "${terminfo[kcud1]}" '^[[B' '^[OB'; do [[ -n $key ]] && bindkey "$key" down-line-or-beginning-search; done
unset key
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word

alias ls='ls --color=auto' ll='ls -lah' la='ls -A' grep='grep --color=auto'

ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'
if [[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
  source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
  bindkey '^ ' autosuggest-accept   # Ctrl+Espaço aceita a sugestão
fi

(( $+commands[starship] )) && eval "$(starship init zsh)"

typeset -gA ZSH_HIGHLIGHT_STYLES
ZSH_HIGHLIGHT_STYLES[command]='fg=6'
ZSH_HIGHLIGHT_STYLES[builtin]='fg=14'
ZSH_HIGHLIGHT_STYLES[alias]='fg=6'
ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=1,bold'
ZSH_HIGHLIGHT_STYLES[path]='underline'
[[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] &&
  source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
EOF

  starship_config | write_managed "$CONFIG_HOME/starship.toml"

  local zsh_path
  zsh_path=$(command -v zsh)
  if [[ $(login_shell) == "$zsh_path" ]]; then
    ok "Zsh já é o shell padrão"
  else
    info "Definindo $zsh_path como shell de login (sudo)"
    sudo chsh -s "$zsh_path" "$USER_NAME"
    NEED_RELOGIN+=("o zsh como shell padrão")
    ok "Shell padrão: zsh (vale no próximo login)"
  fi
  if command -v starship >/dev/null; then
    APPLIED+=("Zsh (autosuggestions + syntax highlighting) com prompt usuário@máquina:pasta (branch)\$ em ciano")
  else
    APPLIED+=("Zsh com autosuggestions e syntax highlighting (sem Starship)")
  fi
}

# --- Resumo ---
summary() {
  step "Resumo"
  local line
  for line in "${APPLIED[@]}"; do ok "$line"; done
  printf '\n%sBackup:%s %s\n' "$C_B" "$C_0" "$(tildify "$BACKUP_DIR")"
  printf '  Para desfazer: %s --restore   (volta ao primeiro backup: %s)\n' "$0" "$(tildify "$BACKUP_ROOT/original")"
  printf '\n%sJá valem agora:%s modo escuro, destaque, fontes, luz noturna, dock, Alt+Tab, configurações do terminal.\n' "$C_B" "$C_0"
  if (( ${#NEED_RELOGIN[@]} )); then
    local joined
    joined=$(printf '%s e ' "${NEED_RELOGIN[@]}")
    printf '%sExigem logout/login:%s %s.\n' "$C_B" "$C_0" "${joined% e }"
  fi
  if (( ${#WARNINGS[@]} )); then
    printf '\n%sAvisos (%d):%s\n' "$C_Y" "${#WARNINGS[@]}" "$C_0"
    for line in "${WARNINGS[@]}"; do printf '  - %s\n' "$line"; done
  fi
}

# --- Restauração ---
restore_file() {  # restore_file BACKUP ESTADO CAMINHO EXTRA
  local b=$1 state=$2 path=$3 extra=$4 tmp
  case $state in
    saved)
      mkdir -p "$(dirname "$path")"
      cp -a -- "$b/files$path" "$path"
      ok "Restaurado $(tildify "$path")" ;;
    absent)
      if [[ -e $path ]]; then rm -f -- "$path"; ok "Removido $(tildify "$path")"; fi ;;
    block)
      [[ -f $path ]] || return 0
      tmp=$(mktemp)
      strip_block "$path" >"$tmp"
      if [[ $extra == 0 && ! -s $tmp ]]; then rm -f -- "$path" "$tmp"; else cat "$tmp" >"$path"; rm -f "$tmp"; fi
      ok "Bloco do setup-ubuntu retirado de $(tildify "$path")" ;;
  esac
  return 0
}
restore() {
  local dir=${1:-$BACKUP_ROOT/original} path file state extra p uuid old cur
  [[ -d $dir ]] || die "Backup não encontrado: $dir"
  dir=$(readlink -f "$dir")
  [[ -f $dir/dconf/index.tsv ]] || die "Diretório não parece um backup do setup-ubuntu: $dir"
  [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] || die "Rode a restauração dentro da sessão gráfica."
  (( EUID != 0 )) || die "Não rode como root/sudo."
  printf '%sRestaurando %s%s\n' "$C_B" "$(tildify "$dir")" "$C_0"

  # Backups do escolhido em diante: o que só foi tocado numa execução posterior (uma seção do
  # dconf nova no script, um arquivo de outro terminal) volta ao estado de antes desse primeiro toque
  local chain=() all started=0 b
  local -A seen=() dseen=()
  all=$(for b in "$BACKUP_ROOT"/*/; do [[ -f $b/files.tsv ]] && readlink -f "$b"; done | LC_ALL=C sort -u)
  while IFS= read -r b; do
    [[ $b == "$dir" ]] && started=1
    if (( started )); then chain+=("$b"); fi
  done <<<"$all"
  (( ${#chain[@]} )) || chain=("$dir")

  for b in "${chain[@]}"; do
    while IFS=$'\t' read -r path file; do
      [[ -n $path && -z ${dseen[$path]:-} ]] || continue
      dseen[$path]=1
      dconf reset -f "$path"
      [[ -s $b/dconf/$file ]] && dconf load "$path" <"$b/dconf/$file"
      ok "dconf $path"
    done <"$b/dconf/index.tsv"
  done

  for b in "${chain[@]}"; do
    while IFS=$'\t' read -r state path extra; do
      [[ -n $path && -z ${seen[$path]:-} ]] || continue
      seen[$path]=1
      restore_file "$b" "$state" "$path" "$extra"
    done <"$b/files.tsv"
  done

  for uuid in "${EXTENSIONS[@]}" "${RETIRED_EXTENSIONS[@]}" "$EXT_PEEK"; do
    if [[ -d $EXT_DIR/$uuid ]] && ! grep -qxF "$uuid" "$dir/extensions-before.txt"; then
      rm -rf -- "${EXT_DIR:?}/$uuid"
      ok "Extensão removida: $uuid"
    fi
  done

  old=$(<"$dir/login-shell")
  cur=$(login_shell)
  if [[ -n $old && $old != "$cur" ]]; then
    info "Voltando o shell de login para $old (sudo)"
    sudo chsh -s "$old" "$USER_NAME"
  fi

  local pkgs=()
  while read -r p; do
    case $p in "" | python3-gi | dconf-cli | libglib2.0-bin) continue ;; esac  # base do sistema: não sugerir remoção
    grep -qxF "$p" "$dir/packages-before.txt" || pkgs+=("$p")
  done < <(for b in "${chain[@]}"; do cat "$b/packages-installed.txt"; done | LC_ALL=C sort -u)
  if (( ${#pkgs[@]} )); then
    printf '\n%sOpcional:%s pacotes não são removidos automaticamente. Os que o script instalou:\n' "$C_B" "$C_0"
    printf '  sudo apt remove %s\n' "${pkgs[*]}"
  fi
  printf '\nFaça logout/login para o Shell recarregar as extensões.\n'
}

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; }

main() {
  case ${1:-} in
    -h | --help) usage; return 0 ;;
    --restore) restore "${2:-}"; return 0 ;;
    "") ;;
    *) usage; die "Opção desconhecida: $1" ;;
  esac
  printf '%sPersonalização do Ubuntu 26.04 (GNOME 50)%s\n' "$C_B" "$C_0"
  preflight
  install_packages
  make_backup
  apply_appearance
  apply_night_light
  apply_workspaces
  apply_dock
  install_extensions
  configure_extensions
  configure_terminal
  configure_shell
  summary
}

main "$@"
