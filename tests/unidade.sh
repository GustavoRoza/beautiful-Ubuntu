# Testes de unidade: funções do setup-ubuntu.sh carregadas sem o main, num HOME falso. Nenhum
# grava no dconf; os que rodam o script de verdade param antes do preflight (erro de linha de comando).
# shellcheck shell=bash
# Desligados de propósito: SC2016 (código entre aspas simples vai literal para outro bash),
# SC2034 (PALETA, MODO… são lidas pelas funções do script carregado) e SC2317/SC2329 (funções
# que substituem as do script são chamadas por ele; o SC2329 é o nome novo, do shellcheck do 26.04)
# shellcheck disable=SC2016,SC2034,SC2317,SC2329

# --- Prompt do Bash ---

bloco_com_paleta() {  # bloco_com_paleta ARQUIVO [PALETA] [MODO]: grava o bloco do ~/.bashrc gerado pelo script
  PALETA=${2-azul} PALETA_ORIGEM=pedida MODO=${3:-escuro}
  resolve_colors
  bashrc_block >"$1"
}
no_prompt() {  # no_prompt BLOCO DIR CÓDIGO: roda CÓDIGO num Bash interativo com o bloco, dentro de DIR
  # -s KILL: um Bash interativo ignora o SIGTERM, que é o sinal padrão do timeout
  (cd -- "$2" && timeout -s KILL 10 bash --norc --noprofile -i -c 'source "$1" 2>/dev/null; '"$3" _ "$1" 2>/dev/null)
}
branch_em() { no_prompt "$1" "$2" '__setup_ubuntu_branch; printf "%s" "$__setup_ubuntu_git"'; }

teste_prompt_bloco_do_bashrc_valido_com_e_sem_paleta() {
  novo_home; carregar
  local com=$HOME/com sem=$HOME/sem
  bloco_com_paleta "$com" azul escuro
  bash -n "$com" || falha "o bloco com paleta não é Bash válido"
  contem "$(<"$com")" "PS1='" "com paleta, o bloco devia definir o PS1"
  contem "$(<"$com")" "__setup_ubuntu_branch" "com paleta, o bloco devia ter a função do branch"
  nao_contem "$(<"$com")" "starship" "o prompt não usa mais o Starship"
  nao_contem "$(<"$com")" "eval" "o bloco não devia ter eval"
  # As cores do PS1 são as da paleta (azul escuro: secundária #e88d26 = 232;141;38)
  contem "$(<"$com")" '38;2;232;141;38m' "usuário@máquina devia ter a cor secundária da paleta"
  bloco_com_paleta "$sem" ""
  bash -n "$sem" || falha "o bloco sem paleta não é Bash válido"
  nao_contem "$(<"$sem")" "PS1" "sem paleta, o Bash devia ficar com o prompt do Ubuntu"
  contem "$(<"$sem")" "colored-stats" "as completions coloridas valem com ou sem paleta"
}

teste_prompt_mostra_o_branch() {
  novo_home; carregar
  local b=$HOME/bloco r=$HOME/repos
  bloco_com_paleta "$b"
  mkdir -p "$r/fora" "$r/normal/.git/worktrees/wt" "$r/normal/a/b" "$r/solto/.git" "$r/wt"
  printf 'ref: refs/heads/feature/x\n' >"$r/normal/.git/HEAD"
  printf '0123456789abcdef0123456789abcdef01234567\n' >"$r/solto/.git/HEAD"
  printf 'ref: refs/heads/na-worktree\n' >"$r/normal/.git/worktrees/wt/HEAD"
  printf 'gitdir: ../normal/.git/worktrees/wt\n' >"$r/wt/.git"   # caminho relativo, como o git grava
  igual "" "$(branch_em "$b" "$r/fora")" "fora de repositório, sem branch"
  igual " (feature/x)" "$(branch_em "$b" "$r/normal")" "na raiz do repositório"
  igual " (feature/x)" "$(branch_em "$b" "$r/normal/a/b")" "numa subpasta do repositório"
  igual " (0123456)" "$(branch_em "$b" "$r/solto")" "HEAD solto: o começo do hash"
  igual " (na-worktree)" "$(branch_em "$b" "$r/wt")" "numa worktree (.git é um arquivo gitdir)"
  contem "$(no_prompt "$b" "$r/normal" '__setup_ubuntu_branch; printf "%s" "${PS1@P}"')" "(feature/x)" "o branch devia aparecer no prompt"
}

teste_prompt_nao_executa_nada_de_um_repositorio_hostil() {
  novo_home; carregar
  local b=$HOME/bloco r=$HOME/hostil marca=$HOME/EXECUTOU git ps1
  bloco_com_paleta "$b"
  mkdir -p "$r/.git"
  # OSC de título, limpar a tela, \u do PS1, marcadores do readline, um CSI de 8 bits, $(…) e
  # crases, tudo nos primeiros bytes (o prompt só lê 256 e mostra 64)
  printf 'ref: refs/heads/a\e]0;falso\a\e[2J\\u\001\002\x9b31mb$(touch %s)`touch %s`\n' "$marca" "$marca" >"$r/.git/HEAD"
  git=$(branch_em "$b" "$r")
  ps1=$(no_prompt "$b" "$r" '__setup_ubuntu_branch; printf "%s" "${PS1@P}"')
  nao_existe "$marca" "um comando gravado no .git/HEAD foi executado"
  [[ $git != *[[:cntrl:]]* ]] || falha "caracteres de controle do .git/HEAD chegaram ao prompt: $(printf '%q' "$git")"
  contem "$git" '$(touch' "o nome devia aparecer como texto"
  contem "$ps1" '$(touch' "o PS1 devia mostrar o nome como texto, sem expandi-lo"
}

teste_prompt_nao_trava_com_head_estranho() {
  novo_home; carregar
  local b=$HOME/bloco r=$HOME/repos inicio
  bloco_com_paleta "$b"
  mkdir -p "$r/fifo/.git" "$r/grande/.git" "$r/vazio/.git" "$r/esparso/.git" "$r/wt-esparso" \
           "$r/gitdir-fifo" "$r/wt-fifo"
  mkfifo "$r/fifo/.git/HEAD" "$r/gitdir-fifo/HEAD"
  printf 'gitdir: %s\n' "$r/gitdir-fifo" >"$r/wt-fifo/.git"   # worktree cujo HEAD é um FIFO
  head -c 5000000 /dev/zero | tr '\0' a >"$r/grande/.git/HEAD"
  : >"$r/vazio/.git/HEAD"
  # Arquivos esparsos de 64 GB (ocupam 4 KB): só bytes nulos, que o read -n do Bash não conta.
  # Lidos sem limite, levariam quase um minuto; o timeout de no_prompt mata em 10 s
  printf 'ref: refs/heads/x' >"$r/esparso/.git/HEAD"; truncate -s 64G "$r/esparso/.git/HEAD"
  printf 'gitdir: ../normal' >"$r/wt-esparso/.git"; truncate -s 64G "$r/wt-esparso/.git"
  inicio=$SECONDS
  igual "" "$(branch_em "$b" "$r/fifo")" "um HEAD que é FIFO não devia ser lido"
  igual "" "$(branch_em "$b" "$r/wt-fifo")" "o HEAD de uma worktree que é FIFO não devia ser lido"
  igual " (aaaaaaa)" "$(branch_em "$b" "$r/grande")" "HEAD de 5 MB numa linha só"
  igual "" "$(branch_em "$b" "$r/vazio")" "HEAD vazio"
  igual " (x)" "$(branch_em "$b" "$r/esparso")" "HEAD esparso de 64 GB (só os primeiros bytes contam)"
  igual "" "$(branch_em "$b" "$r/wt-esparso")" ".git esparso de 64 GB numa worktree"
  (( SECONDS - inicio < 5 )) || falha "o prompt demorou $((SECONDS - inicio)) s com HEADs estranhos"
}

teste_prompt_preserva_o_prompt_command() {
  novo_home; carregar
  local b=$HOME/bloco saida
  bloco_com_paleta "$b"
  saida=$(cd "$HOME" && timeout -s KILL 10 bash --norc --noprofile -i -c '
    __vte_prompt_command() { :; }; PROMPT_COMMAND=__vte_prompt_command
    source "$1"; source "$1"
    printf "%s|" "${PROMPT_COMMAND[@]}"' _ "$b" 2>/dev/null)
  igual "__vte_prompt_command|__setup_ubuntu_branch|" "$saida" "o PROMPT_COMMAND de antes (vte.sh) devia ficar, sem duplicar o do script"
}

# --- Arquivos ---

prepara_backup() { BACKUP_DIR=$HOME/backup-teste; mkdir -p "$BACKUP_DIR"; : >"$BACKUP_DIR/files.tsv"; }

teste_arquivo_regravado_mantem_a_permissao() {
  novo_home; carregar; prepara_backup
  printf 'alias ll="ls -l"\n' >"$HOME/.bashrc"; chmod 600 "$HOME/.bashrc"
  printf 'x\n' | upsert_block "$HOME/.bashrc" >/dev/null
  igual 600 "$(stat -c %a "$HOME/.bashrc")" "um ~/.bashrc 0600 não pode virar legível por todos"
  printf 'y\n' | write_managed "$HOME/.config/novo.txt" >/dev/null
  igual 644 "$(stat -c %a "$HOME/.config/novo.txt")" "um arquivo novo sai com 0644"
}

teste_bloco_no_bashrc_preserva_o_resto_e_e_idempotente() {
  novo_home; carregar; prepara_backup
  printf '# meu bashrc\nalias ll="ls -l"\n' >"$HOME/.bashrc"
  local saida
  printf 'linha do bloco\n' | upsert_block "$HOME/.bashrc" >/dev/null
  saida=$(printf 'linha do bloco\n' | upsert_block "$HOME/.bashrc")
  contem "$saida" "(sem mudanças)" "a segunda gravação igual não devia mudar o arquivo"
  igual 1 "$(grep -cxF "$BLOCK_BEGIN" "$HOME/.bashrc")" "o bloco não pode se repetir"
  igual "$(printf '# meu bashrc\nalias ll="ls -l"')" "$(strip_block "$HOME/.bashrc")" "fora do bloco, o arquivo devia ficar como estava"
  contem "$(<"$BACKUP_DIR/files.tsv")" "block	$HOME/.bashrc	1" "o arquivo devia ser registrado no backup"
}

teste_dotfile_com_symlink_edita_o_alvo() {
  novo_home; carregar; prepara_backup
  mkdir -p "$HOME/dotfiles"
  printf 'alias x=y\n' >"$HOME/dotfiles/bashrc"
  ln -s dotfiles/bashrc "$HOME/.bashrc"
  printf 'bloco\n' | upsert_block "$HOME/.bashrc" >/dev/null
  [[ -L $HOME/.bashrc ]] || falha "o link do dotfile devia continuar sendo um link"
  contem "$(<"$HOME/dotfiles/bashrc")" "$BLOCK_BEGIN" "o bloco devia ir para o arquivo real"
}

# --- Validação e utilitários ---

valida() {  # valida VAR=valor...: roda validate_options com esses valores; sai 0 se aceitos
  (
    local a
    for a in "$@"; do declare -g "${a%%=*}=${a#*=}"; done
    validate_options
  ) >/dev/null 2>&1
}

teste_validacao_das_opcoes() {
  novo_home; carregar
  valida || falha "os valores padrão deviam passar"
  local bons=('UI_FONT=Inter Display 12.5' 'TERMINAL_OPACITY=1' 'TERMINAL_OPACITY=0.5' 'TERMINAL_OPACITY=0'
              'DOCK_ICON_SIZE=16' 'DOCK_ICON_SIZE=128' 'NIGHT_LIGHT_TEMP=2700' 'USE_LOCATION=0' 'TERMINAL_BLUR=0'
              'GLASS_BLUR=48' 'GLASS_TINT=#06b6d4' 'GLASS_TINT=' 'DOCK_PEEK_MS=0')
  local ruins=("UI_FONT=Inter' 11" 'UI_FONT=Inter" 11' 'UI_FONT=Inter\ 11' 'MONO_FONT=Hack' 'TERMINAL_OPACITY=1.5'
               'TERMINAL_OPACITY=abc' 'DOCK_ICON_SIZE=8' 'DOCK_ICON_SIZE=200' 'NIGHT_LIGHT_TEMP=abc'
               'NIGHT_LIGHT_TEMP=9000' 'TERMINAL_BLUR=sim' 'USE_LOCATION=2' 'GLASS_BLUR=49' 'GLASS_TINT=azul'
               'DOCK_PEEK_MS=-1' 'SETUP_PYTHON=python3' 'SETUP_PYTHON=/nao/existe')
  local v
  for v in "${bons[@]}"; do valida "$v" || falha "devia aceitar: $v"; done
  for v in "${ruins[@]}"; do
    if valida "$v"; then falha "devia recusar: $v"; fi
  done
}

teste_valid_shell_so_aceita_shell_de_etc_shells() {
  novo_home; carregar
  local sh
  sh=$(grep -m 1 -E '^/' /etc/shells) || pula "/etc/shells vazio"
  valid_shell "$sh" || falha "devia aceitar $sh, que está em /etc/shells"
  printf '#!/bin/sh\n' >"$HOME/falso"; chmod +x "$HOME/falso"
  if valid_shell "$HOME/falso"; then falha "aceitou um executável fora de /etc/shells"; fi
  if valid_shell bash; then falha "aceitou um caminho relativo"; fi
  if valid_shell /nao/existe; then falha "aceitou um caminho que não existe"; fi
}

teste_apps_que_atualizam_extensoes_sao_detectados() {
  novo_home; carregar
  local sistema=$HOME/sistema
  mkdir -p "$sistema/applications" "$DATA_HOME/flatpak/exports/share/applications"
  export XDG_DATA_DIRS=$sistema
  if [[ ! -e /var/lib/flatpak/exports/share/applications/com.mattjakeman.ExtensionManager.desktop ]]; then
    igual "" "$(updater_apps)" "sem nenhum dos apps, nada devia ser detectado"
  fi
  : >"$sistema/applications/org.gnome.Extensions.desktop"
  contem "$(updater_apps)" org.gnome.Extensions.desktop "o app Extensões (APT) devia ser detectado"
  : >"$DATA_HOME/flatpak/exports/share/applications/com.mattjakeman.ExtensionManager.desktop"
  contem "$(updater_apps)" com.mattjakeman.ExtensionManager.desktop "o Extension Manager (Flatpak) devia ser detectado"
}

teste_restos_de_versoes_antigas_geram_aviso() {
  novo_home; carregar
  local orig=$BACKUP_ROOT/20261101-100000
  mkdir -p "$orig" "$EXT_DIR/clipboard-indicator@tudmotu.com"
  ln -s 20261101-100000 "$BACKUP_ROOT/original"
  : >"$orig/extensions-before.txt"
  printf 'fonts-inter\nstarship\n' >"$orig/packages-installed.txt"
  pkg_installed() { [[ $1 == starship || $1 == ghostty ]]; }   # ghostty instalado, mas não pelo script
  WARNINGS=(); legacy_leftovers 2>/dev/null
  igual 1 "${#WARNINGS[@]}" "devia haver um aviso"
  contem "${WARNINGS[0]}" "clipboard-indicator@tudmotu.com" "a extensão instalada pelo script devia ser citada"
  contem "${WARNINGS[0]}" "starship" "o pacote instalado pelo script devia ser citado"
  nao_contem "${WARNINGS[0]}" "ghostty" "um pacote que o script não instalou não é resto dele"
  contem "${WARNINGS[0]}" "remover-dependencias.sh" "o aviso devia apontar o script de remoção"
  # Já existia antes da primeira execução: é do usuário, não é resto
  printf 'clipboard-indicator@tudmotu.com\n' >"$orig/extensions-before.txt"
  : >"$orig/packages-installed.txt"
  WARNINGS=(); legacy_leftovers 2>/dev/null
  igual 0 "${#WARNINGS[@]}" "o que já existia antes do script não devia gerar aviso"
}

# --- Linha de comando: erros param antes de qualquer mudança ---

teste_linha_de_comando_invalida_para_antes_de_mudar_algo() {
  novo_home
  local args saida rc
  for args in "--paleta nao-existe" "--escuro --claro" "--paleta azul --sem-paleta" "--opcao-que-nao-existe" "--paleta"; do
    # env -i: sem D-Bus de sessão, nem por engano o script alcançaria a sessão de quem testa
    # shellcheck disable=SC2086  # os argumentos são separados de propósito
    saida=$(env -i HOME="$HOME" PATH=/usr/bin:/bin LANG=C.UTF-8 "$RAIZ/setup-ubuntu.sh" $args 2>&1) && rc=0 || rc=$?
    igual 1 "$rc" "$args devia sair com erro"
    contem "$saida" "✗" "$args devia explicar o erro"
    igual "" "$(ls -A "$HOME")" "$args não devia criar nada no HOME"
  done
}

# --- Restauração ---

teste_restore_ignora_as_pastas_remocao() {
  novo_home
  local bk=$HOME/setup-ubuntu-backup b paleta=$HOME/.config/setup-ubuntu/paleta args saida rc
  b=$bk/20261128-132343
  # Um backup mínimo: nenhuma seção do dconf (o restore não chama o dconf) e um arquivo criado pelo script
  mkdir -p "$b/dconf" "$b/files" "$bk/remocao-20261201-100000" "${paleta%/*}"
  : >"$b/dconf/index.tsv"
  printf 'absent\t%s\t\n' "$paleta" >"$b/files.tsv"
  getent passwd "$(id -un)" | cut -d: -f7 >"$b/login-shell"   # o shell de agora: nada de chsh
  : >"$b/extensions-before.txt"; : >"$b/packages-before.txt"; : >"$b/packages-installed.txt"
  ln -s 20261128-132343 "$bk/original"
  # A pasta do remover-dependencias.sh não tem files.tsv e vem depois de "original" na ordem do glob
  printf '[/]\n' >"$bk/remocao-20261201-100000/shell.ini"
  for args in "--restore" "--restore $b"; do
    printf 'azul\n' >"$paleta"
    # Um processo à parte: dentro de $(…) ou de um teste com &&, o Bash desligaria o set -e do script.
    # O D-Bus é de mentira, mas sem seções no index.tsv o restore não o usa
    # shellcheck disable=SC2086  # os argumentos são separados de propósito
    saida=$(env -i HOME="$HOME" USER="$(id -un)" PATH=/usr/bin:/bin LANG=C.UTF-8 \
      DBUS_SESSION_BUS_ADDRESS=unix:path=/nao-existe "$RAIZ/setup-ubuntu.sh" $args 2>&1) && rc=0 || rc=$?
    igual 0 "$rc" "$args não devia falhar com uma pasta remocao-* nos backups:\n$saida"
    nao_contem "$saida" "Erro na linha" "$args não devia parar no meio"
    nao_existe "$paleta" "$args devia apagar o arquivo que o script criou"
  done
  existe "$bk/remocao-20261201-100000/shell.ini" "o restore não devia mexer na pasta remocao-*"
}
