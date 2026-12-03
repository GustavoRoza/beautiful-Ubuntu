#!/usr/bin/env bash
# setup-ubuntu.sh — personaliza o Ubuntu 26.04 LTS (GNOME 50, Wayland) em lote.
#
#   ./setup-ubuntu.sh                   aplica tudo (idempotente), com a paleta da última vez, se houver
#   ./setup-ubuntu.sh --paleta NOME     aplica também as cores, o prompt e o papel de parede da paleta
#   ./setup-ubuntu.sh --sem-paleta      esquece a paleta e tira as cores do terminal, do prompt e do vidro
#   ./setup-ubuntu.sh --escuro|--claro  troca o modo do sistema (com ou sem paleta)
#   ./setup-ubuntu.sh --listar-paletas  mostra as paletas disponíveis
#   ./setup-ubuntu.sh --restore [DIR]   volta a um backup (padrão: o primeiro já feito)
#   ./setup-ubuntu.sh --help
#
# Ajustes por variável de ambiente, ex.: GLASS_BLUR=20 ./setup-ubuntu.sh --paleta azul
#
# O que mudou nas versões recentes e foi levado em conta:
#  - GNOME 50 é só Wayland: não dá para reiniciar o Shell (Alt+F2 r), então extensões
#    recém-instaladas só carregam depois de logout/login.
#  - Cor de destaque é nativa desde o GNOME 47 (accent-color). O Ubuntu mapeia 'teal' para a
#    variante Yaru "prussiangreen" e usa Yaru-prussiangreen-dark nos apps GTK3 e nos ícones,
#    exatamente como o app Configurações faz — nenhum tema de terceiros é necessário.
#  - As extensões do próprio Ubuntu (dock, tiling-assistant) vêm em gnome-shell-ubuntu-extensions
#    e são ligadas pelo modo de sessão; para desligar uma delas usa-se disabled-extensions.
#  - Extensão de terceiros roda dentro do compositor, com acesso a teclado, tela e área de
#    transferência. Por isso só entra uma, o Blur my Shell, numa versão fixa conferida por SHA-256
#    e fora da tela de bloqueio. O Shell só a atualizaria sozinho com o app Extensões instalado, e
#    o script não o instala (ver docs/seguranca.md).
#  - Ptyxis é o terminal padrão do Ubuntu (main) e o único que o script configura.
#  - As fontes do macOS (SF Pro/SF Mono) só podem ser usadas em sistemas Apple, pela licença.
#    No lugar: Inter (a alternativa aberta mais próxima da SF Pro) e Hack (mesma base
#    Bitstream Vera/DejaVu da Menlo, a fonte de terminal do Mac antes da SF Mono).
if [ -z "${BASH_VERSION:-}" ]; then echo "Execute com bash: ./setup-ubuntu.sh" >&2; exit 1; fi
set -Eeuo pipefail
# Só programas do sistema: um executável de mesmo nome em ~/.local/bin (ou em outra pasta do PATH
# do usuário) não intercepta o sudo, que recebe a senha, nem os outros comandos do script
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

# --- Opções ---
: "${ACCENT:=}"                 # blue teal green yellow orange red pink purple slate brown (vazio: o da paleta, com --paleta, ou nenhum)
: "${UI_FONT:=Inter 11}"            # interface, documentos e títulos de janela
: "${MONO_FONT:=Hack 11}"           # monoespaçada do sistema e do terminal
# Cores do prompt (#rrggbb): só valem com uma paleta e, vazias, vêm dela.
# Os nomes antigos (CYAN, CYAN_USER, CYAN_LIGHT, CYAN_BRANCH) ainda são aceitos.
: "${PROMPT_COLOR:=${CYAN:-}}"               # $ do prompt e cursor do terminal (primária)
: "${PROMPT_USER_COLOR:=${CYAN_USER:-}}"     # usuário@máquina (secundária)
: "${PROMPT_DIR_COLOR:=${CYAN_LIGHT:-}}"     # pasta atual (a primária mais clara; no modo claro, mais escura)
: "${PROMPT_BRANCH_COLOR:=${CYAN_BRANCH:-}}" # branch do git (acento)
: "${TERMINAL_OPACITY:=0.88}"
: "${TERMINAL_BLUR:=1}"            # blur atrás do terminal (Blur my Shell › Aplicativos)
: "${DOCK_ICON_SIZE:=40}"
: "${GLASS_BLUR:=10}"               # desfoque do vidro da barra de cima, da dock e das pastas (0 = transparente, 48 = fosco)
: "${GLASS_TINT:=}"                 # tom desse vidro, ex.: #06b6d4 (vazio: o da paleta ou um véu branco leve)
: "${DOCK_PEEK_MS:=1500}"          # ao trocar de área de trabalho a dock aparece por X ms (0 = não)
: "${NIGHT_LIGHT_TEMP:=3500}"      # Kelvin; o padrão do GNOME (2700) é bem alaranjado
: "${USE_LOCATION:=1}"             # localização com precisão de cidade, para o pôr/nascer do sol
: "${SETUP_PYTHON:=/usr/bin/python3}"

readonly CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
readonly DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
readonly EXT_DIR="$DATA_HOME/gnome-shell/extensions"
readonly BACKUP_ROOT="$HOME/setup-ubuntu-backup"
readonly USER_NAME="${USER:-$(id -un)}"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
readonly SCRIPT_DIR WALLPAPER_DIR="$DATA_HOME/backgrounds"
readonly PALETA_ESTADO="$CONFIG_HOME/setup-ubuntu/paleta"   # a última paleta aplicada (ver remember_palette)
readonly EXT_BLUR=blur-my-shell@aunetx
# Versão fixa do Blur my Shell: o version_tag do extensions.gnome.org e o SHA-256 do zip dele.
# Para atualizar, leia o diff da versão nova e troque os três valores juntos (docs/seguranca.md)
readonly EXT_BLUR_VERSION=78 EXT_BLUR_TAG=78246
readonly EXT_BLUR_SHA256=065d53b27dff3bbdd867deeab0316c030da7702c8c313c2a734d0eb05cf4f4a7
readonly EXT_PIN_FILE=.setup-ubuntu-sha256   # dentro da pasta da extensão: o SHA-256 instalado
readonly EXT_TILE=tilingshell@ferrarodomenico.com
readonly EXT_UBUNTU_TILING=tiling-assistant@ubuntu.com
readonly EXT_PEEK=dock-peek@setup-ubuntu     # extensão local, gerada pelo script
readonly EXTENSIONS=("$EXT_BLUR")
readonly RETIRED_EXTENSIONS=("$EXT_TILE")   # instaladas por versões anteriores do script
# Instalados por versões anteriores e tirados por segurança. O script só avisa que ficaram:
# quem os remove é o remover-dependencias.sh, que pede confirmação (docs/seguranca.md)
readonly LEGACY_EXTENSIONS=(clipboard-indicator@tudmotu.com)
readonly LEGACY_PACKAGES=(gnome-shell-extension-prefs starship ghostty)
# Apps que fazem o GNOME Shell atualizar extensões sozinho (updatesSupported, em extensionSystem.js)
readonly UPDATER_APPS=(org.gnome.Extensions.desktop com.mattjakeman.ExtensionManager.desktop)
readonly PACKAGES=(fonts-inter fonts-hack python3-gi dconf-cli libglib2.0-bin)
readonly TERM_DESKTOP=org.gnome.Ptyxis.desktop TERM_WM_CLASS=org.gnome.Ptyxis
# Caminhos do dconf que o script altera (salvos à parte para a restauração)
readonly DCONF_PATHS=(/org/gnome/desktop/interface/ /org/gnome/desktop/wm/preferences/
                      /org/gnome/desktop/peripherals/touchpad/ /org/gnome/mutter/
                      /org/gnome/settings-daemon/plugins/color/ /org/gnome/system/location/
                      /org/gnome/shell/ /org/gnome/Ptyxis/ /org/gnome/desktop/background/)
readonly BLOCK_BEGIN="# >>> setup-ubuntu >>>"
readonly BLOCK_END="# <<< setup-ubuntu <<<"
readonly BLUR_PIPELINE=pipeline_setup_glass
readonly BLUR_PIPELINE_DOCK=pipeline_setup_glass_dock
readonly BLUR_PIPELINE_POPUP=pipeline_setup_glass_popup

# Escolhas da linha de comando e cores resolvidas (main, recall_palette e resolve_colors preenchem).
# PALETA_ORIGEM: "pedida" (--paleta), "lembrada" (a da última execução) ou vazia (nenhuma)
PALETA="" PALETA_ORIGEM="" SEM_PALETA=0 MODO_PEDIDO="" MODO=""
GLASS_VEIL="" PAL_BG="" PAL_FG="" PAL_CURSOR="" PALETTE=()

# Uma paleta por wallpaper de wlppr/ (ou por par NOME_escuro/NOME_claro, um para cada modo), com
# variante escura e clara, contraste já conferido. Uma imagem sem cor dá a paleta neutro, em cinzas.
# Para regenerar depois de adicionar wallpapers: tools/extrair-paletas.py --atualizar
# >>> paletas (geradas por tools/extrair-paletas.py; não edite à mão) >>>
readonly PALETAS=(amarelo azul ciano neutro verde vermelho)
paleta_dados() {  # paleta_dados NOME escuro|claro: define P_* com as cores já calculadas
  case $1:$2 in
    amarelo:escuro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_amarelo_violeta.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_amarelo_violeta.png
      P_ACCENT=yellow P_VIDRO='#f2cd25'
      P_FUNDO='#1e0642' P_SUPERFICIE='#6518ad' P_PRIMARIA='#f2cd25' P_SECUNDARIA='#8c23e7'
      P_ACENTO='#ee4eaf' P_TEXTO='#e5e2f1' P_PASTA='#ffe88e'
      P_ANSI=('#2c1753' '#f07079' '#4fd6a5' '#f2cd25' '#5baaf4' '#a46fe9' '#66e6f7' '#d1cfdd'
              '#817c96' '#fe8f94' '#83edc2' '#ffe687' '#86c4ff' '#b68bf4' '#a6f4ff' '#f5f4fc') ;;
    amarelo:claro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_amarelo_violeta.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_amarelo_violeta.png
      P_ACCENT=yellow P_VIDRO='#f2cd25'
      P_FUNDO='#f7f5fe' P_SUPERFICIE='#deceff' P_PRIMARIA='#a78c00' P_SECUNDARIA='#8512de'
      P_ACENTO='#cc2992' P_TEXTO='#272336' P_PASTA='#856f00'
      P_ANSI=('#342f44' '#c04652' '#00815d' '#846f00' '#1f74b9' '#7a43ba' '#007d8a' '#cbc9d4'
              '#726f7f' '#ac3242' '#006d4e' '#715e00' '#0062a5' '#6930a6' '#006a75' '#e8e7ee') ;;
    azul:escuro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_azul_ambar.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_azul_ambar.png
      P_ACCENT=blue P_VIDRO='#364ee8'
      P_FUNDO='#19073b' P_SUPERFICIE='#271d95' P_PRIMARIA='#364ee8' P_SECUNDARIA='#e88d26'
      P_ACENTO='#cb6ed3' P_TEXTO='#e4e2f1' P_PASTA='#a3bbff'
      P_ANSI=('#26174b' '#f07079' '#4fd6a5' '#e88d26' '#6385fc' '#cb6ed3' '#66e6f7' '#d1cfdd'
              '#7f7b95' '#fe8f94' '#83edc2' '#f7a85d' '#809fff' '#db8ce2' '#a6f4ff' '#f5f4fc') ;;
    azul:claro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_azul_ambar.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_azul_ambar.png
      P_ACCENT=blue P_VIDRO='#364ee8'
      P_FUNDO='#f7f5fe' P_SUPERFICIE='#cbd5ff' P_PRIMARIA='#2632ce' P_SECUNDARIA='#cf7800'
      P_ACENTO='#a74caf' P_TEXTO='#272435' P_PASTA='#171e94'
      P_ANSI=('#333042' '#c04652' '#00815d' '#a65f00' '#2c42b2' '#a74caf' '#007d8a' '#cac9d4'
              '#716f7f' '#ac3242' '#006d4e' '#8e5100' '#1f2e9f' '#94399c' '#006a75' '#e8e7ee') ;;
    ciano:escuro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_ciano.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_ciano.png
      P_ACCENT=teal P_VIDRO='#08c2b6'
      P_FUNDO='#100855' P_SUPERFICIE='#055b76' P_PRIMARIA='#08c2b6' P_SECUNDARIA='#b62882'
      P_ACENTO='#5da2d8' P_TEXTO='#e0e4f2' P_PASTA='#79ddd3'
      P_ANSI=('#1b1c68' '#f07079' '#4fd6a5' '#e7c17c' '#5da2d8' '#d959a4' '#08c2b6' '#cdd0df'
              '#7a809a' '#fe8f94' '#83edc2' '#f7d69b' '#7eb8e6' '#e879b7' '#5fd6ca' '#f3f5fd') ;;
    ciano:claro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_ciano.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_ciano.png
      P_ACCENT=teal P_VIDRO='#08c2b6'
      P_FUNDO='#f4f6ff' P_SUPERFICIE='#a6e2fc' P_PRIMARIA='#009f95' P_SECUNDARIA='#a50f73'
      P_ACENTO='#2f76a9' P_TEXTO='#20253a' P_PASTA='#007e76'
      P_ANSI=('#2c3147' '#c24754' '#00815d' '#8e6b23' '#2f76a9' '#a02072' '#007e76' '#c7cad5'
              '#6b6f7f' '#ae3443' '#006d4e' '#7c5a08' '#196496' '#8c0060' '#006b64' '#e6e7ef') ;;
    neutro:escuro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_neutro_escuro.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_neutro_claro.png
      P_ACCENT=slate P_VIDRO='#2e2e2e'
      P_FUNDO='#161616' P_SUPERFICIE='#424242' P_PRIMARIA='#f5f5f5' P_SECUNDARIA='#b1b1b1'
      P_ACENTO='#989898' P_TEXTO='#e4e4e4' P_PASTA='#dedede'
      P_ANSI=('#242424' '#f07079' '#4fd6a5' '#e7c17c' '#5baaf4' '#c6a0f3' '#66e6f7' '#d1d1d1'
              '#7f7f7f' '#fe8f94' '#83edc2' '#f7d69b' '#86c4ff' '#d9bbff' '#a6f4ff' '#f5f5f5') ;;
    neutro:claro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_neutro_escuro.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_neutro_claro.png
      P_ACCENT=slate P_VIDRO='#ffffff'
      P_FUNDO='#efefef' P_SUPERFICIE='#d1d1d1' P_PRIMARIA='#161616' P_SECUNDARIA='#5d5d5d'
      P_ACENTO='#696969' P_TEXTO='#262626' P_PASTA='#333333'
      P_ANSI=('#333333' '#bb414e' '#007c59' '#89671d' '#196fb4' '#815ca9' '#007783' '#cacaca'
              '#6c6c6c' '#a72d3e' '#00694b' '#775600' '#005e9e' '#6f4a96' '#00646e' '#e8e8e8') ;;
    verde:escuro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_verde_magenta.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_verde_magenta.png
      P_ACCENT=green P_VIDRO='#00d270'
      P_FUNDO='#0e104c' P_SUPERFICIE='#056b5c' P_PRIMARIA='#00d270' P_SECUNDARIA='#b72193'
      P_ACENTO='#9b86f5' P_TEXTO='#e0e4f2' P_PASTA='#7deca1'
      P_ANSI=('#1a215e' '#f07079' '#33cf76' '#e7c17c' '#5baaf4' '#d35bb1' '#66e6f7' '#ccd0df'
              '#79819a' '#fe8f94' '#6ee295' '#f7d69b' '#86c4ff' '#e27bc2' '#a6f4ff' '#f2f5fd') ;;
    verde:claro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_verde_magenta.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_verde_magenta.png
      P_ACCENT=green P_VIDRO='#00d270'
      P_FUNDO='#f4f6ff' P_SUPERFICIE='#a5e7d8' P_PRIMARIA='#00a355' P_SECUNDARIA='#ac108a'
      P_ACENTO='#7660cb' P_TEXTO='#202539' P_PASTA='#008042'
      P_ANSI=('#2c3246' '#c24754' '#008142' '#8e6b23' '#2175bb' '#a32c85' '#007d8a' '#c7cad5'
              '#6c7181' '#ae3443' '#006d37' '#7c5a08' '#0163a7' '#8f1473' '#006a75' '#e5e8ef') ;;
    vermelho:escuro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_vermelho_dourado.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_vermelho_dourado.png
      P_ACCENT=red P_VIDRO='#e8081b'
      P_FUNDO='#2c040e' P_SUPERFICIE='#9a0a1b' P_PRIMARIA='#e8081b' P_SECUNDARIA='#d79d1f'
      P_ACENTO='#f87301' P_TEXTO='#f2dfe1' P_PASTA='#ffa196'
      P_ANSI=('#3d131b' '#e8594f' '#4fd6a5' '#d79d1f' '#5baaf4' '#c6a0f3' '#66e6f7' '#deccce'
              '#957579' '#f57a6f' '#83edc2' '#e7b55b' '#86c4ff' '#d9bbff' '#a6f4ff' '#fcf2f3') ;;
    vermelho:claro)
      P_WALLPAPER_ESCURO=wallpaper_ubuntu_8k_vermelho_dourado.png P_WALLPAPER_CLARO=wallpaper_ubuntu_8k_vermelho_dourado.png
      P_ACCENT=red P_VIDRO='#e8081b'
      P_FUNDO='#fdf4f5' P_SUPERFICIE='#ffc8c3' P_PRIMARIA='#e8081b' P_SECUNDARIA='#ba8500'
      P_ACENTO='#b65200' P_TEXTO='#312224' P_PASTA='#b21218'
      P_ANSI=('#3e2e30' '#cc3e37' '#00815d' '#946900' '#1f74b9' '#8560ae' '#007d8a' '#d4c7c8'
              '#7f6c6e' '#b72725' '#006d4e' '#7e5900' '#0062a5' '#734f9b' '#006a75' '#eee5e6') ;;
    *) return 1 ;;
  esac
}
# <<< paletas <<<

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
greset() {  # greset SCHEMA KEY — volta a chave ao padrão; como o gset, pula chaves inexistentes
  [[ $(gsettings writable "$1" "$2" 2>/dev/null) == true ]] || return 0
  gsettings reset "$1" "$2" || warn "Falha ao voltar $1 $2 ao padrão"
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
  local tmp=$1 dest=$2 perm=0644
  if [[ -f $dest ]] && cmp -s "$tmp" "$dest"; then
    rm -f "$tmp"; ok "$(tildify "$dest") (sem mudanças)"; return 0
  fi
  track_file "$3" "$dest"
  mkdir -p "$(dirname "$dest")"
  # Um arquivo que já existe mantém a permissão dele: um ~/.bashrc 0600 não vira 0644
  if [[ -f $dest ]]; then perm=$(stat -c %a -- "$dest"); fi
  install -m "$perm" "$tmp" "$dest"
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
remove_managed() {  # remove_managed CAMINHO: apaga um arquivo do script, registrando-o antes no backup
  [[ -e $1 ]] || return 0
  track_file file "$1"
  rm -f -- "$1"
  ok "Removido $(tildify "$1")"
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
valid_shell() {  # o caminho é um shell de /etc/shells? (como root, o chsh aceitaria qualquer um)
  [[ $1 == /* && -x $1 ]] && grep -qxF -- "$1" /etc/shells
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
legacy_leftovers() {  # avisa do que versões anteriores instalaram e o script deixou de usar
  local found=() uuid p b orig=$BACKUP_ROOT/original/extensions-before.txt
  for uuid in "${LEGACY_EXTENSIONS[@]}"; do
    # Só a que o script instalou: sem backup antigo, ou listada nele, ela já era sua
    if [[ -d $EXT_DIR/$uuid && -f $orig ]] && ! grep -qxF -- "$uuid" "$orig"; then found+=("$uuid"); fi
  done
  for p in "${LEGACY_PACKAGES[@]}"; do
    pkg_installed "$p" || continue
    for b in "$BACKUP_ROOT"/*/packages-installed.txt; do
      if grep -qxF -- "$p" "$b" 2>/dev/null; then found+=("$p"); break; fi
    done
  done
  (( ${#found[@]} )) || return 0
  warn "Instalados por uma versão anterior do script e retirados por segurança: ${found[*]}. Para removê-los: ./remover-dependencias.sh (veja docs/seguranca.md)"
}

# Paletas
current_mode() {  # como o app Configurações: escuro só com prefer-dark
  if [[ $(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null) == "'prefer-dark'" ]]; then
    echo escuro
  else
    echo claro
  fi
}
list_palettes() {
  local nome cor
  printf 'Paletas (--paleta NOME; --escuro ou --claro escolhem a variante):\n'
  for nome in "${PALETAS[@]}"; do
    paleta_dados "$nome" escuro
    printf '  %s%-9s%s ' "$C_B" "$nome" "$C_0"
    for cor in "$P_FUNDO" "$P_SUPERFICIE" "$P_PRIMARIA" "$P_SECUNDARIA" "$P_ACENTO"; do
      if [[ -t 1 ]]; then
        printf '\e[48;2;%d;%d;%dm   \e[0m' "0x${cor:1:2}" "0x${cor:3:2}" "0x${cor:5:2}"
      else
        printf '%s ' "$cor"
      fi
    done
    if [[ $P_WALLPAPER_CLARO == "$P_WALLPAPER_ESCURO" ]]; then
      printf '  %s\n' "$P_WALLPAPER_ESCURO"
    else
      printf '  %s (escuro) e %s (claro)\n' "$P_WALLPAPER_ESCURO" "$P_WALLPAPER_CLARO"
    fi
  done
  if [[ -s $PALETA_ESTADO ]]; then
    printf '\nÚltima paleta aplicada: %s (rodar sem --paleta a mantém; --sem-paleta tira)\n' "$(<"$PALETA_ESTADO")"
  fi
}
# A paleta fica lembrada. --paleta a aplica no sistema todo (destaque, tema GTK, papel de parede,
# terminal, prompt e vidro). Sem --paleta, a última continua só no que o script gera por inteiro
# (terminal, prompt e vidro): o destaque, o tema e o papel de parede ficam como estão.
recall_palette() {
  local nome
  if [[ -n $PALETA ]]; then PALETA_ORIGEM=pedida; return 0; fi
  if (( SEM_PALETA )) || [[ ! -s $PALETA_ESTADO ]]; then return 0; fi
  nome=$(<"$PALETA_ESTADO")
  if paleta_dados "$nome" escuro; then
    PALETA=$nome PALETA_ORIGEM=lembrada
  else
    warn "A paleta da última execução ($nome) não existe mais; seguindo sem paleta"
  fi
}
remember_palette() {  # grava a paleta usada; com --sem-paleta (ou se ela sumiu), apaga o registro
  if [[ -n $PALETA ]]; then
    printf '%s\n' "$PALETA" | write_managed "$PALETA_ESTADO"
    if [[ $PALETA_ORIGEM == lembrada ]]; then
      APPLIED+=("Paleta $PALETA da última execução no terminal, no prompt e no vidro (destaque, tema e papel de parede não foram tocados)")
    else
      APPLIED+=("Paleta $PALETA lembrada: rodar de novo sem --paleta a mantém (--sem-paleta tira)")
    fi
  elif [[ -e $PALETA_ESTADO ]]; then
    remove_managed "$PALETA_ESTADO"
    if (( SEM_PALETA )); then APPLIED+=("Paleta esquecida: terminal, prompt e vidro sem as cores dela"); fi
  fi
}
resolve_colors() {  # a paleta preenche só o que não veio do ambiente
  local c
  if [[ -z $PALETA ]]; then
    for c in PROMPT_COLOR PROMPT_USER_COLOR PROMPT_DIR_COLOR PROMPT_BRANCH_COLOR; do
      [[ -z ${!c} ]] || warn "$c só vale com uma paleta (ignorada)"
    done
    return 0
  fi
  paleta_dados "$PALETA" "$MODO" || die "Paleta inexistente: $PALETA"
  # O destaque é configuração do sistema: a paleta só o preenche quando foi pedida com --paleta
  if [[ $PALETA_ORIGEM == pedida ]]; then : "${ACCENT:=$P_ACCENT}"; fi
  : "${GLASS_TINT:=$P_VIDRO}"
  : "${PROMPT_COLOR:=$P_PRIMARIA}" "${PROMPT_USER_COLOR:=$P_SECUNDARIA}"
  : "${PROMPT_DIR_COLOR:=$P_PASTA}" "${PROMPT_BRANCH_COLOR:=$P_ACENTO}"
  GLASS_VEIL=$P_FUNDO PAL_BG=$P_FUNDO PAL_FG=$P_TEXTO PAL_CURSOR=$PROMPT_COLOR
  PALETTE=("${P_ANSI[@]}")
}

# --- 1. Verificações ---
validate_options() {  # as opções que não dependem da paleta; um valor inválido para tudo antes de qualquer mudança
  local c
  [[ $SETUP_PYTHON == /* && -x $SETUP_PYTHON ]] || die "SETUP_PYTHON deve ser o caminho absoluto de um python3 (recebi '$SETUP_PYTHON')"
  [[ $DOCK_PEEK_MS =~ ^[0-9]+$ ]] || die "DOCK_PEEK_MS deve ser um número de milissegundos"
  if [[ ! $GLASS_BLUR =~ ^[0-9]+$ ]] || (( GLASS_BLUR > 48 )); then die "GLASS_BLUR deve ser um número de 0 a 48"; fi
  [[ -z $GLASS_TINT || $GLASS_TINT =~ ^#[0-9A-Fa-f]{6}$ ]] || die "GLASS_TINT deve ser vazio ou uma cor #rrggbb (recebi '$GLASS_TINT')"
  # Os valores abaixo vão dentro de literais do gsettings ('…'): aspas ou barras quebrariam a gravação
  for c in UI_FONT MONO_FONT; do
    [[ ${!c} =~ ^[^\'\"\\]+\ [0-9]+(\.[0-9]+)?$ ]] || die "$c deve ser \"Família Tamanho\", sem aspas (recebi '${!c}')"
  done
  [[ $TERMINAL_OPACITY =~ ^(0(\.[0-9]+)?|1(\.0+)?)$ ]] || die "TERMINAL_OPACITY deve ser um número de 0 a 1 (recebi '$TERMINAL_OPACITY')"
  if [[ ! $DOCK_ICON_SIZE =~ ^[0-9]+$ ]] || (( DOCK_ICON_SIZE < 16 || DOCK_ICON_SIZE > 128 )); then
    die "DOCK_ICON_SIZE deve ser um número de 16 a 128 (recebi '$DOCK_ICON_SIZE')"
  fi
  if [[ ! $NIGHT_LIGHT_TEMP =~ ^[0-9]+$ ]] || (( NIGHT_LIGHT_TEMP < 1700 || NIGHT_LIGHT_TEMP > 6500 )); then
    die "NIGHT_LIGHT_TEMP deve ser de 1700 a 6500 Kelvin (recebi '$NIGHT_LIGHT_TEMP')"
  fi
  [[ $TERMINAL_BLUR =~ ^[01]$ ]] || die "TERMINAL_BLUR deve ser 0 ou 1 (recebi '$TERMINAL_BLUR')"
  [[ $USE_LOCATION =~ ^[01]$ ]] || die "USE_LOCATION deve ser 0 ou 1 (recebi '$USE_LOCATION')"
}
preflight() {
  step "Verificando o ambiente"
  (( EUID != 0 )) || die "Não rode como root/sudo: o script pede sudo só quando precisa."
  [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] || die "Sem sessão D-Bus: rode num terminal dentro da sessão gráfica."
  [[ ${XDG_CURRENT_DESKTOP:-} == *GNOME* ]] || die "Sessão não é GNOME (XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-vazio})."
  local c
  for c in gnome-shell gsettings apt-get apt-cache dpkg-query getent fc-list; do
    command -v "$c" >/dev/null || die "Comando necessário não encontrado: $c"
  done
  if [[ -n ${TERMINAL_APP:-} ]]; then
    warn "TERMINAL_APP não existe mais: o Ghostty saiu do script por segurança e o terminal é o Ptyxis (ignorada)"
  fi
  if [[ -n ${CLIPBOARD_KEY:-} ]]; then
    warn "CLIPBOARD_KEY não existe mais: o Clipboard Indicator saiu do script por segurança (ignorada)"
  fi
  if [[ -n ${CYAN:-}${CYAN_USER:-}${CYAN_LIGHT:-}${CYAN_BRANCH:-} ]]; then
    warn "CYAN, CYAN_USER, CYAN_LIGHT e CYAN_BRANCH agora se chamam PROMPT_COLOR, PROMPT_USER_COLOR, PROMPT_DIR_COLOR e PROMPT_BRANCH_COLOR (os nomes antigos ainda valem)"
  fi
  recall_palette
  MODO=${MODO_PEDIDO:-$(current_mode)}
  resolve_colors
  [[ -z $ACCENT ]] || yaru_variant "$ACCENT" >/dev/null || die "ACCENT inválido: $ACCENT"
  validate_options
  if [[ -n $PALETA ]]; then
    for c in PROMPT_COLOR PROMPT_USER_COLOR PROMPT_DIR_COLOR PROMPT_BRANCH_COLOR; do
      [[ ${!c} =~ ^#[0-9A-Fa-f]{6}$ ]] || die "$c deve ser uma cor no formato #rrggbb (recebi '${!c}')"
    done
  fi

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
  local pal_info
  if [[ $PALETA_ORIGEM == pedida ]]; then pal_info=$PALETA
  elif [[ -n $PALETA ]]; then pal_info="$PALETA (a da última execução, só no terminal, no prompt e no vidro)"
  elif (( SEM_PALETA )); then pal_info="nenhuma (--sem-paleta: terminal, prompt e vidro sem cores)"
  else pal_info="nenhuma (cores e papel de parede ficam como estão)"
  fi
  info "Paleta: $pal_info · modo $MODO${MODO_PEDIDO:+ (pedido)}"
  [[ ${XDG_SESSION_TYPE:-} == wayland ]] || warn "Sessão não é Wayland; o script foi testado para Wayland."
  if (( SHELL_MAJOR < 47 )) && [[ -n $ACCENT ]]; then
    warn "GNOME < 47 não tem accent-color nativo: só o tema Yaru será trocado."
  fi
  (( SHELL_MAJOR >= 49 )) && info "GNOME $SHELL_MAJOR não tem sessão X11: extensões novas exigem logout/login."

  # Estado anterior, gravado no backup para a restauração
  BEFORE_SHELL=$(login_shell)
  BEFORE_PKGS=() BEFORE_EXTS=()
  local p d
  for p in "${PACKAGES[@]}" "${LEGACY_PACKAGES[@]}"; do pkg_installed "$p" && BEFORE_PKGS+=("$p"); done
  for d in "$EXT_DIR"/*/; do [[ -d $d ]] && BEFORE_EXTS+=("$(basename "$d")"); done
  legacy_leftovers
  ok "Ambiente compatível"
}

# --- 2. Pacotes ---
ensure_universe() {
  grep -rqsE '^(Components:.*[[:space:]]universe([[:space:]]|$)|deb .*[[:space:]]universe([[:space:]]|$))' \
    /etc/apt/sources.list /etc/apt/sources.list.d/ && return 0
  info "Habilitando o componente oficial 'universe' (fontes Inter e Hack)"
  sudo add-apt-repository -y universe
}
install_packages() {
  step "Pacotes do sistema (APT oficial)"
  local missing=() installable=() p
  for p in "${PACKAGES[@]}"; do pkg_installed "$p" || missing+=("$p"); done

  if (( ${#missing[@]} == 0 )); then
    ok "Todos os pacotes já estão instalados (sudo não foi necessário)"
  else
    info "Serão instalados: ${missing[*]} (o sudo vai pedir sua senha)"
    # Só as fontes vêm do universe; o resto é do main, que já vem habilitado
    if [[ " ${missing[*]} " == *" fonts-"* ]]; then ensure_universe; fi
    sudo apt-get update -qq || warn "apt-get update falhou; tentando instalar assim mesmo"
    apt_has_candidate bash || die "Não consegui ler o índice do APT (apt-cache policy bash). Rode 'sudo apt update' e tente de novo."
    for p in "${missing[@]}"; do
      if apt_has_candidate "$p"; then installable+=("$p"); else warn "Pacote indisponível nos repositórios: $p"; fi
    done
    (( ${#installable[@]} )) || die "O APT não encontrou nenhum dos pacotes. Verifique a internet e rode 'sudo apt update'."
    # Sem os "recomendados": entra só o que foi pedido e as dependências obrigatórias dele
    sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${installable[@]}"
    INSTALLED_PKGS=("${installable[@]}")
    ok "Instalados: ${installable[*]}"
  fi

  "$SETUP_PYTHON" -I -c 'import gi' 2>/dev/null || die "python3-gi é necessário (sudo apt install python3-gi)."
  command -v dconf >/dev/null || die "dconf não encontrado (sudo apt install dconf-cli)."
}

# --- 3. Backup ---
make_backup() {
  step "Backup das configurações atuais"
  local ts i=0 p
  ts=$(date +%Y%m%d-%H%M%S)
  [[ -e $BACKUP_ROOT/$ts ]] && ts+="-$$"
  BACKUP_DIR="$BACKUP_ROOT/$ts"
  # O dump do dconf inclui histórico de comandos e afins: as pastas já nascem fechadas (umask 077),
  # sem um intervalo em que outro usuário poderia entrar antes do chmod
  (umask 077 && mkdir -p "$BACKUP_DIR/dconf" "$BACKUP_DIR/files")
  chmod 700 "$BACKUP_ROOT"   # vale também para um ~/setup-ubuntu-backup criado por versões antigas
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
apply_wallpaper() {  # os wallpapers da paleta, copiados para fora do repositório; só com --paleta
  [[ $PALETA_ORIGEM == pedida ]] || return 0
  local claro=$P_WALLPAPER_CLARO escuro=$P_WALLPAPER_ESCURO f uris
  for f in "$claro" "$escuro"; do
    if [[ ! -f $SCRIPT_DIR/wlppr/$f ]]; then
      warn "Wallpaper da paleta não encontrado em $(tildify "$SCRIPT_DIR/wlppr/$f"); papel de parede mantido"
      return 0
    fi
  done
  write_managed "$WALLPAPER_DIR/$claro" <"$SCRIPT_DIR/wlppr/$claro"
  [[ $escuro == "$claro" ]] || write_managed "$WALLPAPER_DIR/$escuro" <"$SCRIPT_DIR/wlppr/$escuro"
  # O GNOME mostra picture-uri no modo claro e picture-uri-dark no escuro, e troca sozinho junto
  # com o modo. Numa paleta de um wallpaper só, as duas chaves recebem o mesmo arquivo
  uris=$("$SETUP_PYTHON" -I -c 'import pathlib, sys; print(*(pathlib.Path(a).as_uri() for a in sys.argv[1:]), sep="\n")' \
         "$WALLPAPER_DIR/$claro" "$WALLPAPER_DIR/$escuro")
  gset org.gnome.desktop.background picture-uri "'${uris%%$'\n'*}'"
  gset org.gnome.desktop.background picture-uri-dark "'${uris#*$'\n'}'"
  if [[ $escuro == "$claro" ]]; then
    ok "Papel de parede: $claro (modos claro e escuro)"
    APPLIED+=("Papel de parede da paleta $PALETA")
  else
    ok "Papel de parede: $claro no modo claro e $escuro no escuro (o GNOME troca junto com o modo)"
    APPLIED+=("Papel de parede da paleta $PALETA, um para cada modo (o GNOME troca sozinho junto com o modo)")
  fi
}
apply_appearance() {
  step "Aparência: modo, destaque, papel de parede e fontes"
  local iface=org.gnome.desktop.interface suffix="" scheme=default variant theme="" cur icons
  remember_palette
  if [[ $MODO == escuro ]]; then suffix=-dark scheme=prefer-dark; fi
  if [[ -n $MODO_PEDIDO ]]; then
    gset $iface color-scheme "'$scheme'"
    ok "Modo $MODO ($scheme)"
    APPLIED+=("Modo $MODO")
  fi
  if [[ -n $ACCENT ]]; then
    gset $iface accent-color "'$ACCENT'"
    variant=$(yaru_variant "$ACCENT")
    theme="Yaru${variant:+-$variant}$suffix"
  elif [[ -n $MODO_PEDIDO ]]; then
    # Sem destaque escolhido, o tema Yaru atual só troca para a variante do modo
    cur=$(gsettings get $iface gtk-theme | tr -d "'")
    if [[ $cur == Yaru* ]]; then theme=${cur%-dark}$suffix; else info "Tema GTK próprio mantido: $cur"; fi
  else
    info "Sem --paleta, ACCENT, --escuro ou --claro: modo, destaque e tema ficam como estão"
  fi
  if [[ -n $theme ]]; then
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
    if [[ -n $ACCENT ]]; then
      ok "GTK4/libadwaita e Shell: accent-color '$ACCENT' · GTK3 e ícones: $theme"
      APPLIED+=("Destaque $ACCENT nativo; GTK3/ícones: $theme")
    else
      ok "GTK3 e ícones: $theme"
      APPLIED+=("GTK3/ícones: $theme")
    fi
  fi
  apply_wallpaper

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
  gset $d dash-max-icon-size "$DOCK_ICON_SIZE"   # máximo: só diminuem se não couberem na tela
  gset $d dock-fixed false                   # libera o auto-ocultar
  gset $d autohide true
  gset $d intellihide true
  gset $d intellihide-mode "'ALL_WINDOWS'"   # esconde quando uma janela encosta (dodge windows)
  gset $d transparency-mode "'DEFAULT'"      # o Blur my Shell cuida do fundo
  gset $d custom-background-color false
  gset $d isolate-workspaces true            # indicadores e apps abertos só da área atual
  # Rolar o mouse em qualquer ponto da dock (ícones inclusive) troca de área. Com icon-size-fixed
  # true, a lista de ícones usa a rolagem para deslizar e não a repassa à dock: a troca só
  # funcionaria no espaço vazio ao lado dos ícones, que só existe no modo estendido. A chave
  # booleana scroll-switch-workspace também existe no schema, mas a Ubuntu Dock não a lê
  gset $d icon-size-fixed false
  gset $d scroll-action "'switch-workspace'"
  ok "Dock embaixo, ícones ${DOCK_ICON_SIZE}px, esconde quando uma janela a sobrepõe"
  ok "Dock mostra só os apps abertos na área de trabalho atual"
  ok "Rolar o mouse sobre a dock troca de área de trabalho"
  APPLIED+=("Dock embaixo, centralizada, ícones ${DOCK_ICON_SIZE}px, auto-ocultar inteligente")
  APPLIED+=("Dock mostra só os apps abertos na área de trabalho atual; rolar o mouse sobre ela troca de área")
}

# --- 8. Extensões ---
ego_install() {  # ego_install UUID VERSION_TAG SHA256: instala a versão fixada e imprime o número dela
  "$SETUP_PYTHON" -I - "$1" "$2" "$3" "$EXT_DIR" "$EXT_PIN_FILE" <<'PY'
import hashlib, io, json, os, shutil, sys, time, urllib.error, urllib.parse, urllib.request, zipfile
uuid, tag, sha256, root, pin_file = sys.argv[1:6]
# A versão vem do version_tag, e não da API "a mais nova para este GNOME": toda execução instala
# os mesmos bytes, e o SHA-256 é conferido antes de o zip ser sequer aberto
url = ("https://extensions.gnome.org/download-extension/" + urllib.parse.quote(uuid, safe="@.")
       + ".shell-extension.zip?" + urllib.parse.urlencode({"version_tag": tag}))
LIMITE = 8 * 1024 * 1024  # o zip da v78 tem 450 KB

def fetch():
    req = urllib.request.Request(url, headers={"User-Agent": "setup-ubuntu.sh"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                data = r.read(LIMITE + 1)
            if len(data) > LIMITE:
                sys.exit(f"{uuid}: download maior que {LIMITE // 2**20} MB (recusado)")
            return data
        except urllib.error.HTTPError as e:
            if e.code == 404:
                sys.exit(f"{uuid}: a versão fixada (version_tag {tag}) não está mais no extensions.gnome.org")
            if e.code < 500 or attempt == 2:
                sys.exit(f"{uuid}: HTTP {e.code}")
        except (urllib.error.URLError, TimeoutError) as e:
            if attempt == 2:
                sys.exit(f"{uuid}: falha de rede ({e})")
        time.sleep(2 * (attempt + 1))

data = fetch()
got = hashlib.sha256(data).hexdigest()
if got != sha256:
    sys.exit(f"{uuid}: SHA-256 {got} diferente do fixado no script; nada foi instalado")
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
meta_path = os.path.join(tmp, "metadata.json")
try:
    with open(meta_path, encoding="utf-8") as f:
        meta = json.load(f)
except (OSError, ValueError):
    meta = {}
if meta.get("uuid") != uuid:
    shutil.rmtree(tmp, ignore_errors=True)
    sys.exit(f"{uuid}: pacote sem metadata.json válido")
# Fora da tela de bloqueio: sem "unlock-dialog", o Shell desliga a extensão ao bloquear a sessão,
# e o código dela não roda (nem troca funções) no diálogo de desbloqueio
meta["session-modes"] = [m for m in meta.get("session-modes", ["user"]) if m != "unlock-dialog"] or ["user"]
with open(meta_path, "w", encoding="utf-8") as f:
    json.dump(meta, f, indent=2, ensure_ascii=False)
    f.write("\n")
with open(os.path.join(tmp, pin_file), "w", encoding="ascii") as f:
    f.write(sha256 + "\n")
shutil.rmtree(dest, ignore_errors=True)
os.rename(tmp, dest)
print(meta.get("version", "?"))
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
install_blur() {  # o Blur my Shell na versão fixada; qualquer outra (atualizada pelo Shell, antiga) é trocada
  local dir=$EXT_DIR/$EXT_BLUR pending=$DATA_HOME/gnome-shell/extension-updates/$EXT_BLUR pin="" cur ver apps
  # Atualização que o Shell baixou e aplicaria no próximo login, por cima da versão fixada
  if [[ -d $pending ]]; then
    rm -rf -- "${pending:?}"
    ok "Atualização pendente do Blur my Shell descartada (não é a versão fixada)"
  fi
  if [[ -f $dir/$EXT_PIN_FILE ]]; then pin=$(<"$dir/$EXT_PIN_FILE"); fi
  if [[ $pin == "$EXT_BLUR_SHA256" ]]; then
    ok "$EXT_BLUR v$EXT_BLUR_VERSION já instalada (versão fixada)"
  else
    if [[ -f $dir/metadata.json ]]; then
      cur=$(grep -oE '"version": *[0-9]+' "$dir/metadata.json" | grep -oE '[0-9]+$') || cur="?"
      info "O Blur my Shell instalado (v$cur) não foi conferido contra o SHA-256 fixado; reinstalando a v$EXT_BLUR_VERSION"
    fi
    if ver=$(ego_install "$EXT_BLUR" "$EXT_BLUR_TAG" "$EXT_BLUR_SHA256"); then
      ok "$EXT_BLUR v$ver baixada do extensions.gnome.org (SHA-256 conferido; fora da tela de bloqueio)"
      [[ " ${NEED_RELOGIN[*]} " == *"extensões"* ]] || NEED_RELOGIN+=("as extensões novas (o Wayland não recarrega o Shell)")
    else
      warn "Não foi possível instalar $EXT_BLUR na versão fixada (sem rede? rode o script de novo depois)"
      return 0
    fi
  fi
  compile_schemas "$EXT_BLUR"
  grep -q "\"$SHELL_MAJOR\"" "$dir/metadata.json" || warn "$EXT_BLUR v$EXT_BLUR_VERSION não declara suporte ao GNOME $SHELL_MAJOR"
  OK_EXTS+=("$EXT_BLUR")
  apps=$(updater_apps | paste -sd ' ')
  if [[ -n $apps ]]; then
    warn "Instalado: $apps. Com ele o GNOME Shell atualiza as extensões sozinho e troca o Blur my Shell fixado pela versão mais nova no próximo login. Para manter a versão auditada, remova o app (docs/seguranca.md); rodar o script de novo volta à fixada"
  fi
}
install_extensions() {
  step "Extensões: Blur my Shell (versão fixa) e dock-peek"
  remove_retired_extensions
  mkdir -p "$EXT_DIR"
  install_blur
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
  "$SETUP_PYTHON" -I - "$1" "$BLUR_PIPELINE" "$BLUR_PIPELINE_DOCK" "$BLUR_PIPELINE_POPUP" "$GLASS_TINT" "$GLASS_BLUR" "$(blur_has refraction && echo 1)" "$GLASS_VEIL" "$MODO" <<'PY'
import sys
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib
schemadir, pid, pid_dock, pid_popup, tint, glass_blur, has_refraction, veil, modo = sys.argv[1:10]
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

def rgb(x):
    return tuple(int(x[i:i + 2], 16) / 255 for i in (1, 3, 5))

# Fosco claro para o que ocupa a tela toda (visão geral, bloqueio, captura, terminal); com uma
# paleta, um véu de 10% do fundo dela puxa tudo para a mesma cor
glass_effects = [effect("dual_kawase_blur", "setup_glass_blur", unscaled_radius=40, brightness=0.85)]
if veil:
    glass_effects.append(effect("color", "setup_glass_veil", color=rgb(veil) + (0.10,), blend_mode=0))
glass_effects += [
    effect("luminosity", "setup_glass_vibrancy", saturation_multiplicator=1.2),
    effect("noise", "setup_glass_grain", noise=0.03, lightness=0.5),
]
glass = {"name": V("s", "Vidro fosco (setup-ubuntu)"), "effects": V("av", glass_effects)}
# Dock e painel: vidro claro no estilo Liquid Glass do iOS (efeito "refraction" do Blur my Shell:
# bordas que curvam o fundo, brilho nas bordas e um véu leitoso), sem escurecer o que está atrás
tint_rgb = rgb(tint) if tint else (1.0, 1.0, 1.0)
if has_refraction:
    dock_effects = [
        effect("luminosity", "setup_dock_vibrancy", saturation_multiplicator=1.15),
        effect("refraction", "setup_dock_liquid", blur_radius=float(glass_blur), tint=0.25 if tint else 0.12,
               tint_color=tint_rgb + (1.0,), shadow=0.12),
        effect("noise", "setup_dock_grain", noise=0.03, lightness=0.5),
    ]
else:  # Blur my Shell sem o efeito: blur claro, sem escurecer
    dock_effects = [
        effect("dual_kawase_blur", "setup_dock_blur", unscaled_radius=max(int(glass_blur), 1) * 2, brightness=1.0),
        effect("luminosity", "setup_dock_vibrancy", saturation_multiplicator=1.15),
        effect("color", "setup_dock_tint", color=tint_rgb + (0.25 if tint else 0.12,), blend_mode=0),
        effect("noise", "setup_dock_grain", noise=0.03, lightness=0.5),
    ]
glass_dock = {"name": V("s", "Liquid Glass claro (setup-ubuntu)"), "effects": V("av", dock_effects)}

# Menus, notificações e afins: o mesmo vidro, com um véu na cor do Shell para o texto continuar
# legível sobre janelas claras. No modo escuro o Shell usa texto branco e o véu é escuro (como o
# material escuro do macOS/iOS); no claro o texto é escuro e o véu, claro. Com paleta, o véu é o
# fundo dela
claro = modo == "claro"
if claro:
    popup_veil, strength = rgb(veil) if veil else (0.96, 0.96, 0.97), 0.55
else:
    popup_veil, strength = rgb(veil) if veil else (0.11, 0.11, 0.12), 0.38
if has_refraction:
    popup_effects = [
        effect("luminosity", "setup_popup_vibrancy", saturation_multiplicator=1.2),
        effect("refraction", "setup_popup_liquid", blur_radius=18.0, tint=strength, tint_color=popup_veil + (1.0,), shadow=0.12),
        effect("noise", "setup_popup_grain", noise=0.03, lightness=0.5),
    ]
else:
    popup_effects = [
        effect("dual_kawase_blur", "setup_popup_blur", unscaled_radius=40, brightness=1.0 if claro else 0.6),
        effect("luminosity", "setup_popup_vibrancy", saturation_multiplicator=1.2),
    ]
    if claro or veil:
        popup_effects.append(effect("color", "setup_popup_veil", color=popup_veil + (strength if claro else 0.25,), blend_mode=0))
    popup_effects.append(effect("noise", "setup_popup_grain", noise=0.03, lightness=0.5))
popup_name = "Vidro claro dos menus (setup-ubuntu)" if claro else "Liquid Glass escuro (setup-ubuntu)"
glass_popup = {"name": V("s", popup_name), "effects": V("av", popup_effects)}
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
  local dir s=org.gnome.shell.extensions.blur-my-shell c k vidro=1
  local p=$BLUR_PIPELINE pd=$BLUR_PIPELINE_DOCK pp=$BLUR_PIPELINE_POPUP
  dir=$(ext_schemadir "$EXT_BLUR")
  if ! blur_has_effects; then
    info "Esta versão do Blur my Shell não tem os efeitos do 'Vidro'; usando o pipeline padrão dela"
    p=pipeline_default pd=pipeline_default pp=pipeline_default vidro=0
  elif blur_pipeline "$dir"; then
    ok "Pipelines: Liquid Glass claro, vidro dos menus e vidro fosco"
  else
    warn "Pipelines do vidro não criados; usando o pipeline padrão da extensão"
    p=pipeline_default pd=pipeline_default pp=pipeline_default vidro=0
  fi
  # Onde cada vidro vai, à moda do macOS:
  #   Liquid Glass claro   barra de cima, dock e pastas de apps
  #   vidro dos menus      menus, Configurações rápidas, calendário, notificações, Alt+Tab,
  #                        avisos de volume/brilho e diálogos (véu escuro ou claro, como o texto do Shell)
  #   fosco claro          visão geral, captura de tela e terminal
  # A tela de bloqueio fica de fora: a extensão é desligada ao bloquear (ver ego_install) e o
  # GNOME já desfoca o papel de parede ali sozinho
  local -A where=([panel]=$pd [dash-to-dock]=$pd [appfolder]=$pd [popup]=$pp
                  [overview]=$p [screenshot]=$p)
  bms_set lockscreen blur false
  for c in panel dash-to-dock appfolder popup overview screenshot; do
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
  if (( vidro )); then
    ok "Liquid Glass claro: barra de cima, dock e pastas (desfoque $GLASS_BLUR${GLASS_TINT:+, tom $GLASS_TINT})"
    ok "Vidro dos menus com véu ${MODO}${GLASS_VEIL:+ ($GLASS_VEIL)}: menus, Configurações rápidas, notificações, Alt+Tab, volume/brilho e diálogos"
    ok "Vidro fosco: visão geral e captura de tela${GLASS_VEIL:+ (véu de 10% de $GLASS_VEIL)}"
  else
    ok "Blur padrão do Blur my Shell na barra de cima, dock, pastas, menus, visão geral e captura de tela"
  fi
  local fosco="visão geral e captura de tela"
  if [[ $TERMINAL_BLUR == 1 ]]; then
    fosco="visão geral, captura de tela e atrás do terminal"
    # Blur atrás da janela do terminal: o fundo translúcido dele vira vidro fosco
    xset "$EXT_BLUR" "$s.applications" blur true
    xset "$EXT_BLUR" "$s.applications" enable-all false
    strv --schemadir "$dir" "$s.applications" whitelist add "$TERM_WM_CLASS"
    xset "$EXT_BLUR" "$s.applications" opacity 255          # texto do terminal 100% opaco
    xset "$EXT_BLUR" "$s.applications" dynamic-opacity false
    xset "$EXT_BLUR" "$s.applications" blur-on-overview false
    xset "$EXT_BLUR" "$s.applications" pipeline "'$p'"
    ok "Blur atrás do terminal ($TERM_WM_CLASS)"
  fi
  if (( vidro )); then
    APPLIED+=("Liquid Glass na barra de cima, dock, pastas, menus, notificações, Alt+Tab e volume/brilho")
    APPLIED+=("Vidro fosco na $fosco")
  else
    APPLIED+=("Blur padrão do Blur my Shell na barra de cima, dock, pastas, menus, $fosco")
  fi
}
configure_extensions() {
  step "Configurando o vidro (Blur my Shell)"
  if ext_schemadir "$EXT_BLUR" >/dev/null; then
    configure_blur
  else
    info "Blur my Shell não instalado; vidro não configurado"
  fi
  return 0
}

# --- 10. Terminal ---
ptyxis_palette() {
  printf '[Palette]\nName=%s (setup-ubuntu)\n' "${PALETA^}"
  printf 'Background=%s\nForeground=%s\nCursor=%s\n' "$PAL_BG" "$PAL_FG" "$PAL_CURSOR"
  local i
  for i in "${!PALETTE[@]}"; do printf 'Color%d=%s\n' "$i" "${PALETTE[$i]}"; done
}
configure_ptyxis() {
  local p=org.gnome.Ptyxis uuid uuids
  if [[ -n $PALETA ]]; then ptyxis_palette | write_managed "$DATA_HOME/org.gnome.Ptyxis/palettes/setup-$PALETA.palette"; fi
  if ! gsettings list-keys $p >/dev/null 2>&1; then
    warn "Schema do Ptyxis não encontrado (ele está instalado?); perfil do terminal não configurado"
    return 0
  fi
  gset $p use-system-font true          # segue a fonte monoespaçada do sistema
  # Com paleta, o Ptyxis fica no modo do script: o prompt tem cores fixas, calculadas para esse fundo.
  # Sem paleta não há motivo para prendê-lo, e o --sem-paleta o devolve ao modo do sistema
  if [[ -n $PALETA ]]; then
    if [[ $MODO == claro ]]; then gset $p interface-style "'light'"; else gset $p interface-style "'dark'"; fi
  elif (( SEM_PALETA )); then
    greset $p interface-style
  fi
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
  if [[ -n $PALETA ]]; then
    gset "$prof" palette "'setup-$PALETA'"
  elif (( SEM_PALETA )) && [[ $(gsettings get "$prof" palette 2>/dev/null) == "'setup-"* ]]; then
    greset "$prof" palette                # tira só uma paleta do script; uma escolhida por você fica
  fi
  gset "$prof" opacity "$TERMINAL_OPACITY"
  ok "Ptyxis: ${PALETA:+paleta $PALETA ($MODO), }opacidade $TERMINAL_OPACITY, perfil $uuid"
}
configure_terminal() {
  step "Terminal: Ptyxis"
  # O Ptyxis já é o terminal do Ctrl+Alt+T no Ubuntu 26.04 (xdg-terminal-exec): nada a mudar ali
  configure_ptyxis
  strv org.gnome.shell favorite-apps add "$TERM_DESKTOP"
  local blur=""
  if [[ $TERMINAL_BLUR == 1 ]]; then blur=" com blur"; fi
  APPLIED+=("Terminal Ptyxis: ${PALETA:+paleta $PALETA ($MODO), }fundo translúcido (${TERMINAL_OPACITY})$blur; na dock")
}

# --- 11. Prompt do Bash ---
prompt_color() {  # prompt_color '#rrggbb' [negrito]: cor de 24 bits entre \[ \], pronta para o PS1
  printf '\\[\\e[%s38;2;%d;%d;%dm\\]' "${2:+1;}" "0x${1:1:2}" "0x${1:3:2}" "0x${1:5:2}"
}
retire_zsh() {
  # Versões anteriores trocavam o shell de login para o zsh e configuravam os dotfiles dele.
  # Desfaz só o que o script fez: o shell volta ao do primeiro backup, se ele não era o zsh
  local orig=$BACKUP_ROOT/original before f existed
  [[ -f $orig/login-shell ]] || return 0
  before=$(<"$orig/login-shell")
  if [[ $(login_shell) == */zsh && -n $before && $before != */zsh ]]; then
    # O caminho vem de um arquivo da sua pasta pessoal e vai para um chsh com sudo: só um shell
    # de /etc/shells passa (como root, o chsh aceitaria qualquer executável)
    if ! valid_shell "$before"; then
      warn "O shell do primeiro backup ($before) não está em /etc/shells; shell de login não alterado"
    else
      info "Voltando o shell de login para $before (o zsh foi definido por uma versão anterior do script; sudo)"
      sudo chsh -s "$before" "$USER_NAME"
      NEED_RELOGIN+=("o $(basename "$before") de volta como shell padrão")
      ok "Shell padrão: $(basename "$before") (vale no próximo login)"
      APPLIED+=("Shell de login de volta para $(basename "$before") (o script não usa mais o zsh)")
    fi
  fi
  # Quem usa o zsh por escolha própria fica com os blocos (o script só não os atualiza mais)
  [[ $(login_shell) != */zsh ]] || return 0
  for f in "$HOME/.zshenv" "$HOME/.zprofile" "$HOME/.zshrc"; do
    f=$(real_path "$f")
    if [[ ! -f $f ]] || ! grep -qxF -- "$BLOCK_BEGIN" "$f"; then continue; fi
    track_file block "$f"
    # O arquivo existia antes do primeiro backup? Se não existia, é apagado quando fica vazio
    existed=$(awk -F'\t' -v p="$f" '$1 == "block" && $2 == p && !d {print $3; d = 1}' "$orig/files.tsv" 2>/dev/null) || existed=""
    restore_file "" block "$f" "${existed:-1}"
  done
}
bashrc_prompt() {  # prompt usuário@máquina:pasta (branch)$ nas cores da paleta, só com o Bash
  local reset='\[\e[0m\]' ps1
  printf '  # Prompt usuário@máquina:pasta (branch)$ da paleta %s (modo %s), sem programa externo.\n' "$PALETA" "$MODO"
  cat <<'EOF'
  # O branch sai do .git/HEAD: nenhum comando roda dentro do repositório (nem o git), e o que
  # vem do arquivo é limpo antes de ir para a tela, porque um repositório de terceiros pode gravar
  # ali qualquer coisa. O PS1 só referencia a variável: o conteúdo dela não passa de novo pela
  # expansão do prompt. A leitura é por head -c: o read -n do Bash não conta bytes nulos, e um
  # HEAD esparso de gigabytes travaria o prompt
  __setup_ubuntu_branch() {
    local d=$PWD head="" ref=""
    __setup_ubuntu_git=""
    while [[ -n $d ]]; do
      if [[ -f $d/.git/HEAD ]]; then head=$d/.git/HEAD; break; fi
      if [[ -f $d/.git ]]; then  # worktree ou submódulo: o .git é um arquivo "gitdir: CAMINHO"
        { ref=$(command head -c 4096 -- "$d/.git"); } 2>/dev/null
        ref=${ref%%$'\n'*}
        ref=${ref#gitdir: }
        [[ $ref == /* ]] || ref=$d/$ref
        head=$ref/HEAD
        break
      fi
      d=${d%/*}
    done
    [[ -n $head && -f $head ]] || return 0
    { ref=$(command head -c 256 -- "$head"); } 2>/dev/null
    ref=${ref%%$'\n'*}
    case $ref in
      'ref: refs/heads/'*) ref=${ref#ref: refs/heads/} ;;
      'ref: '*) ref=${ref#ref: } ;;
      *) ref=${ref:0:7} ;;  # HEAD solto: o começo do hash, como o git mostra
    esac
    ref=${ref//[^[:print:]]/}
    if [[ -n $ref ]]; then __setup_ubuntu_git=" (${ref:0:64})"; fi
  }
  if [[ " ${PROMPT_COMMAND[*]} " != *" __setup_ubuntu_branch "* ]]; then
    PROMPT_COMMAND+=(__setup_ubuntu_branch)  # depois do que já estiver lá (o vte.sh, por exemplo)
  fi
EOF
  # Título da janela como no Ubuntu (usuário@máquina: pasta), depois as cores das opções PROMPT_*
  ps1='\[\e]0;\u@\h: \w\a\]'"$(prompt_color "$PROMPT_USER_COLOR" 1)"'\u@\h'"$reset"':'
  ps1+="$(prompt_color "$PROMPT_DIR_COLOR" 1)"'\w'"$reset"
  # shellcheck disable=SC2016  # o ${…} vai literal para o .bashrc e só se expande no prompt
  ps1+="$(prompt_color "$PROMPT_BRANCH_COLOR")"'${__setup_ubuntu_git}'"$reset"
  ps1+="$(prompt_color "$PROMPT_COLOR" 1)"'\$'"$reset"' '
  printf "  PS1='%s'\n" "$ps1"
}
bashrc_block() {  # o prompt só muda com uma paleta; sem ela o Bash fica com o prompt do Ubuntu
  printf '# Gerado por setup-ubuntu.sh — personalize fora deste bloco.\n'
  if [[ -n $PALETA ]]; then
    printf '# Mantenha-o no fim do arquivo: ele precisa ser o último a definir o prompt.\n'
  fi
  cat <<'EOF'
if [[ $- == *i* ]]; then
  bind 'set colored-stats on'              # lista de completions com as cores do ls
  bind 'set colored-completion-prefix on'  # destaca nas completions o trecho já digitado
EOF
  if [[ -n $PALETA ]]; then bashrc_prompt; fi
  printf 'fi\n'
}
configure_shell() {
  step "Prompt do Bash"
  retire_zsh
  bashrc_block | upsert_block "$HOME/.bashrc"
  if [[ -z $PALETA ]]; then
    info "Sem paleta: o Bash fica com o prompt do Ubuntu"
    APPLIED+=("Bash com completions coloridas (prompt do Ubuntu)")
    return 0
  fi
  ok "Prompt usuário@máquina:pasta (branch)\$ na paleta $PALETA, só com o Bash (vale nos terminais novos)"
  APPLIED+=("Bash com prompt usuário@máquina:pasta (branch)\$ na paleta $PALETA e completions coloridas")
}

# --- Resumo ---
summary() {
  step "Resumo"
  local line
  for line in "${APPLIED[@]}"; do ok "$line"; done
  printf '\n%sBackup:%s %s\n' "$C_B" "$C_0" "$(tildify "$BACKUP_DIR")"
  printf '  Para desfazer: %s --restore   (volta ao primeiro backup: %s)\n' "$0" "$(tildify "$BACKUP_ROOT/original")"
  printf '\n%sJá valem agora:%s aparência, fontes, luz noturna, dock, Alt+Tab, terminal e prompt (nos terminais novos).\n' "$C_B" "$C_0"
  # O que tem cor calculada para um modo não acompanha uma troca feita depois pelo GNOME
  local fixos=""
  if ext_schemadir "$EXT_BLUR" >/dev/null; then
    if [[ -n $PALETA ]]; then fixos="Terminal, prompt e vidro dos menus ficam"; else fixos="O vidro dos menus fica"; fi
  elif [[ -n $PALETA ]]; then
    fixos="Terminal e prompt ficam"
  fi
  if [[ -n $fixos ]]; then
    printf '%s no modo %s. Se trocar o modo depois, rode o script de novo (ou use --claro/--escuro).\n' "$fixos" "$MODO"
  fi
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
  # Só as pastas com files.tsv são backups (as remocao-* do remover-dependencias.sh não têm). O if,
  # e não um &&, porque com o pipefail a última pasta sem files.tsv derrubaria a atribuição inteira
  all=$(for b in "$BACKUP_ROOT"/*/; do
    if [[ -f $b/files.tsv ]]; then readlink -f "$b"; fi
  done | LC_ALL=C sort -u)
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

  for uuid in "${EXTENSIONS[@]}" "${RETIRED_EXTENSIONS[@]}" "${LEGACY_EXTENSIONS[@]}" "$EXT_PEEK"; do
    if [[ -d $EXT_DIR/$uuid ]] && ! grep -qxF "$uuid" "$dir/extensions-before.txt"; then
      rm -rf -- "${EXT_DIR:?}/$uuid"
      ok "Extensão removida: $uuid"
    fi
  done

  old=$(<"$dir/login-shell")
  cur=$(login_shell)
  if [[ -n $old && $old != "$cur" ]]; then
    if valid_shell "$old"; then
      info "Voltando o shell de login para $old (sudo)"
      sudo chsh -s "$old" "$USER_NAME"
    else
      warn "O shell do backup ($old) não está em /etc/shells; shell de login não alterado"
    fi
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

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; }

main() {
  local restore_dir="" restoring=0
  while (( $# )); do
    case $1 in
      -h | --help) usage; return 0 ;;
      --listar-paletas) list_palettes; return 0 ;;
      --restore)
        restoring=1
        if [[ -n ${2:-} && $2 != -* ]]; then restore_dir=$2; shift; fi ;;
      --paleta) [[ -n ${2:-} ]] || die "--paleta precisa de um nome (veja --listar-paletas)"; PALETA=$2; shift ;;
      --paleta=*) PALETA=${1#--paleta=} ;;
      --sem-paleta) SEM_PALETA=1 ;;
      --escuro | --claro)
        [[ -z $MODO_PEDIDO || $MODO_PEDIDO == "${1#--}" ]] || die "Use --escuro ou --claro, não os dois"
        MODO_PEDIDO=${1#--} ;;
      *) usage; die "Opção desconhecida: $1" ;;
    esac
    shift
  done
  if (( restoring )); then restore "$restore_dir"; return 0; fi
  # Paleta inexistente ou pedido contraditório param tudo antes de qualquer mudança
  if [[ -n $PALETA ]] && (( SEM_PALETA )); then die "Use --paleta ou --sem-paleta, não os dois"; fi
  if [[ -n $PALETA ]] && ! paleta_dados "$PALETA" escuro; then
    die "Paleta inexistente: $PALETA. Disponíveis: ${PALETAS[*]} (veja --listar-paletas)"
  fi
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
