# Testes de integração: o setup-ubuntu.sh e o remover-dependencias.sh rodando de verdade, num HOME
# falso e num D-Bus só do teste (o dconf-service grava no HOME do teste, nunca na sessão de quem roda).
# Precisam do GNOME instalado e de rede (o Blur my Shell vem do extensions.gnome.org). No CI, rodam
# num container do Ubuntu 26.04 com o gnome-shell e o Ptyxis do APT, sem sessão gráfica.
# shellcheck shell=bash
# shellcheck disable=SC2016  # código entre aspas simples vai literal para o bash do D-Bus do teste

requer_gnome() {  # cria o HOME do teste, carrega o script e confere o que a integração precisa
  local c p
  for c in gnome-shell dbus-run-session dconf gsettings glib-compile-schemas fc-list; do
    requer "comando $c" command -v "$c"
  done
  novo_home; carregar
  # Com um pacote faltando, o script chamaria sudo apt-get install: os testes nunca chegam a isso
  for p in "${PACKAGES[@]}"; do requer "pacote $p instalado (senão o script pediria sudo)" pkg_installed "$p"; done
  requer "acesso ao extensions.gnome.org" python3 -I -c \
    'import urllib.request; urllib.request.urlopen("https://extensions.gnome.org/", timeout=20)'
}
roda_setup() {  # roda_setup [VAR=valor...] [ARGUMENTOS]: o setup-ubuntu.sh de verdade, no HOME e no D-Bus do teste
  local vars=()
  while [[ ${1:-} =~ ^[A-Z_]+= ]]; do vars+=("$1"); shift; done
  com_dbus "${vars[@]}" "$RAIZ/setup-ubuntu.sh" "$@" 2>&1
}
avisos() { sed -n '/^Avisos (/,$p' <<<"$1" | sed -n 's/^  - //p' | LC_ALL=C sort -u; }
confere_chave() {  # confere_chave SCHEMA KEY ESPERADO: no CI a chave tem de existir; fora dele, pula se não existir
  local caminho
  if ! chave_existe "$1" "$2"; then
    if (( NO_CI )); then falha "a chave $1 $2 devia existir no Ubuntu 26.04"; fi
    printf '    (sem a chave %s %s nesta máquina: não conferida)\n' "$1" "$2"
    return 0
  fi
  caminho=/${1//.//}/$2   # nos schemas conferidos aqui, o caminho no dconf é o id com / no lugar de .
  igual "$3" "$(dconf_le "$caminho")" "$1 $2"
}

teste_setup_com_paleta_repetido_sem_paleta_e_restore() {
  requer_gnome
  local s1 s2 s3 s4 antes ext alterados novos uuid
  printf '# meu bashrc\nalias ll="ls -l"\n' >"$HOME/.bashrc"; chmod 600 "$HOME/.bashrc"
  antes=$(<"$HOME/.bashrc")

  # --- 1ª execução: paleta azul no modo escuro ---
  s1=$(roda_setup --paleta azul --escuro) || falha "a 1ª execução saiu com erro:\n$(tail -n 30 <<<"$s1")"
  nao_contem "$s1" "Erro na linha" "erro inesperado na 1ª execução"
  contem "$s1" "[12/12] Resumo" "a 1ª execução devia chegar ao resumo"
  igual "'prefer-dark'" "$(dconf_le /org/gnome/desktop/interface/color-scheme)" "modo escuro"
  igual "'Inter 11'" "$(dconf_le /org/gnome/desktop/interface/font-name)" "fonte da interface"
  igual "'Hack 11'" "$(dconf_le /org/gnome/desktop/interface/monospace-font-name)" "fonte monoespaçada"
  contem "$(dconf_le /org/gnome/desktop/background/picture-uri)" wallpaper_ubuntu_8k_azul_ambar.png "papel de parede da paleta"
  existe "$WALLPAPER_DIR/wallpaper_ubuntu_8k_azul_ambar.png" "o wallpaper devia ser copiado para fora do repositório"
  igual true "$(dconf_le /org/gnome/settings-daemon/plugins/color/night-light-enabled)" "luz noturna"
  igual true "$(dconf_le /org/gnome/shell/window-switcher/current-workspace-only)" "Alt+Tab só da área atual"
  confere_chave org.gnome.desktop.interface accent-color "'blue'"
  confere_chave org.gnome.shell.extensions.dash-to-dock dock-position "'BOTTOM'"
  confere_chave org.gnome.shell.extensions.dash-to-dock scroll-action "'switch-workspace'"
  existe "$DATA_HOME/org.gnome.Ptyxis/palettes/setup-azul.palette" "paleta do Ptyxis"
  if chave_existe org.gnome.Ptyxis default-profile-uuid; then
    uuid=$(dconf_le /org/gnome/Ptyxis/default-profile-uuid | tr -d "'")
    igual "'setup-azul'" "$(dconf_le "/org/gnome/Ptyxis/Profiles/$uuid/palette")" "o perfil do Ptyxis devia usar a paleta"
  elif (( NO_CI )); then
    falha "o Ptyxis devia estar instalado no container do CI"
  fi
  contem "$(dconf_le /org/gnome/shell/favorite-apps)" "'org.gnome.Ptyxis.desktop'" "o Ptyxis devia ir para a dock"
  # Extensões: o Blur my Shell na versão fixada, fora da tela de bloqueio, e a dock-peek
  ext=$(dconf_le /org/gnome/shell/enabled-extensions)
  contem "$ext" "'$EXT_BLUR'" "o Blur my Shell devia ser ativado"
  contem "$ext" "'$EXT_PEEK'" "a dock-peek devia ser ativada"
  igual "$EXT_BLUR_SHA256" "$(<"$EXT_DIR/$EXT_BLUR/$EXT_PIN_FILE")" "devia ser a versão fixada"
  nao_contem "$(<"$EXT_DIR/$EXT_BLUR/metadata.json")" unlock-dialog "o Blur my Shell não devia rodar na tela de bloqueio"
  existe "$EXT_DIR/$EXT_BLUR/schemas/gschemas.compiled" "schemas do Blur my Shell compilados"
  existe "$EXT_DIR/$EXT_PEEK/extension.js" "a dock-peek devia ser gerada"
  igual "'pipeline_setup_glass_dock'" "$(dconf_le /org/gnome/shell/extensions/blur-my-shell/panel/pipeline)" "vidro na barra de cima"
  igual false "$(dconf_le /org/gnome/shell/extensions/blur-my-shell/lockscreen/blur)" "sem blur do Blur my Shell na tela de bloqueio"
  contem "$(dconf_le /org/gnome/shell/extensions/blur-my-shell/applications/whitelist)" "'org.gnome.Ptyxis'" "blur atrás do Ptyxis"
  # Prompt e dotfiles
  igual 600 "$(stat -c %a "$HOME/.bashrc")" "o ~/.bashrc devia manter a permissão 0600"
  [[ $(<"$HOME/.bashrc") == "$antes"* ]] || falha "o que já estava no ~/.bashrc devia continuar no começo"
  contem "$(<"$HOME/.bashrc")" "PS1='" "com paleta, o prompt é do bloco"
  nao_contem "$(<"$HOME/.bashrc")" starship "o prompt não usa mais o Starship"
  bash -n "$HOME/.bashrc" || falha "o ~/.bashrc gerado não é Bash válido"
  igual azul "$(<"$PALETA_ESTADO")" "a paleta devia ficar lembrada"
  # Nada do que saiu por segurança
  nao_existe "$CONFIG_HOME/starship.toml"; nao_existe "$CONFIG_HOME/ghostty"
  nao_existe "$CONFIG_HOME/ubuntu-xdg-terminals.list"; nao_existe "$EXT_DIR/clipboard-indicator@tudmotu.com"
  # Backup fechado
  existe "$BACKUP_ROOT/original" "o primeiro backup devia ser o original"
  igual 700 "$(stat -c %a "$BACKUP_ROOT")" "a pasta dos backups devia ser só do usuário"
  igual 700 "$(stat -c %a "$(readlink -f "$BACKUP_ROOT/original")")" "o backup devia nascer fechado"

  # --- 2ª execução: sem argumentos (paleta lembrada) e com variáveis que não existem mais ---
  s2=$(roda_setup TERMINAL_APP=ghostty 'CLIPBOARD_KEY=<Super>v') || falha "a 2ª execução saiu com erro:\n$(tail -n 30 <<<"$s2")"
  contem "$s2" "já instalada (versão fixada)" "a extensão fixada não devia ser baixada de novo"
  nao_contem "$s2" "baixada do extensions.gnome.org" "a 2ª execução não devia baixar nada"
  contem "$s2" "Paleta: azul (a da última execução" "a paleta lembrada devia valer"
  alterados=$(grep -E '✓ ~/' <<<"$s2" | grep -v '(sem mudanças)') || true
  [[ -z $alterados ]] || falha "a 2ª execução regravou arquivos (não é idempotente):\n$alterados"
  contem "$s2" "TERMINAL_APP não existe mais" "TERMINAL_APP devia gerar um aviso"
  contem "$s2" "CLIPBOARD_KEY não existe mais" "CLIPBOARD_KEY devia gerar um aviso"
  nao_existe "$CONFIG_HOME/ghostty" "TERMINAL_APP=ghostty não pode trazer o Ghostty de volta"
  novos=$(LC_ALL=C comm -13 <(avisos "$s1") <(avisos "$s2") | grep -vE 'TERMINAL_APP|CLIPBOARD_KEY') || true
  [[ -z $novos ]] || falha "a 2ª execução trouxe avisos novos:\n$novos"

  # --- 3ª execução: --sem-paleta ---
  s3=$(roda_setup --sem-paleta) || falha "--sem-paleta saiu com erro:\n$(tail -n 30 <<<"$s3")"
  nao_existe "$PALETA_ESTADO" "--sem-paleta devia esquecer a paleta"
  nao_contem "$(<"$HOME/.bashrc")" "PS1=" "sem paleta, o prompt volta a ser o do Ubuntu"
  contem "$(<"$HOME/.bashrc")" colored-stats "as completions coloridas continuam"

  # --- 4ª: --restore volta ao estado de antes da 1ª ---
  s4=$(roda_setup --restore) || falha "--restore saiu com erro:\n$(tail -n 30 <<<"$s4")"
  igual "$antes" "$(<"$HOME/.bashrc")" "o --restore devia devolver o ~/.bashrc de antes"
  igual 600 "$(stat -c %a "$HOME/.bashrc")" "e com a mesma permissão"
  nao_existe "$EXT_DIR/$EXT_BLUR" "o --restore devia tirar o Blur my Shell"
  nao_existe "$EXT_DIR/$EXT_PEEK" "o --restore devia tirar a dock-peek"
  igual "" "$(dconf_le /org/gnome/desktop/interface/color-scheme)" "o modo devia voltar ao padrão"
  igual "" "$(dconf_le /org/gnome/shell/enabled-extensions)" "as extensões ativas deviam voltar ao padrão"
  nao_existe "$WALLPAPER_DIR/wallpaper_ubuntu_8k_azul_ambar.png" "a cópia do wallpaper devia sair"
}

teste_paleta_neutro_grava_um_wallpaper_para_cada_modo() {
  requer_gnome
  local s
  s=$(roda_setup --paleta neutro --claro) || falha "--paleta neutro --claro saiu com erro:\n$(tail -n 30 <<<"$s")"
  igual "'default'" "$(dconf_le /org/gnome/desktop/interface/color-scheme)" "modo claro"
  contem "$(dconf_le /org/gnome/desktop/background/picture-uri)" neutro_claro "o modo claro mostra o wallpaper branco"
  contem "$(dconf_le /org/gnome/desktop/background/picture-uri-dark)" neutro_escuro "o modo escuro mostra o preto"
  existe "$WALLPAPER_DIR/wallpaper_ubuntu_8k_neutro_claro.png"
  existe "$WALLPAPER_DIR/wallpaper_ubuntu_8k_neutro_escuro.png"
  confere_chave org.gnome.desktop.interface accent-color "'slate'"
  contem "$(<"$HOME/.bashrc")" "PS1='" "a neutro também tem prompt"
}

teste_opcao_invalida_para_antes_de_qualquer_mudanca() {
  requer_gnome
  local s var
  for var in TERMINAL_OPACITY=2 GLASS_TINT=azul "UI_FONT=Inter' 11" DOCK_ICON_SIZE=8; do
    if s=$(roda_setup "$var"); then falha "$var devia parar o script"; fi
    contem "$s" "${var%%=*} deve" "$var devia ser explicado"
    nao_existe "$BACKUP_ROOT" "$var: nada devia ser alterado (nem o backup criado)"
  done
}

teste_versao_fixada_recusa_hash_errado_e_versao_que_sumiu() {
  requer_gnome
  local s zeros
  mkdir -p "$EXT_DIR"
  ego_install "$EXT_BLUR" "$EXT_BLUR_TAG" "$EXT_BLUR_SHA256" >/dev/null || falha "a versão fixada devia instalar (o pin ainda bate com o extensions.gnome.org?)"
  zeros=$(printf '0%.0s' {1..64})
  if s=$(ego_install "$EXT_BLUR" "$EXT_BLUR_TAG" "$zeros" 2>&1); then falha "aceitou um SHA-256 diferente do fixado"; fi
  contem "$s" "diferente do fixado" "a recusa devia ser explicada"
  igual "$EXT_BLUR_SHA256" "$(<"$EXT_DIR/$EXT_BLUR/$EXT_PIN_FILE")" "a instalação que já existia devia continuar"
  nao_existe "$EXT_DIR/$EXT_BLUR.tmp" "nada devia ficar pela metade"
  if s=$(ego_install "$EXT_BLUR" 1 "$EXT_BLUR_SHA256" 2>&1); then falha "aceitou um version_tag que não existe"; fi
  contem "$s" "não está mais no extensions.gnome.org" "o 404 devia ser explicado"
}

teste_remover_dependencias_num_computador_que_rodou_a_versao_antiga() {
  requer_gnome
  local b1=$BACKUP_ROOT/20261101-100000 b2=$BACKUP_ROOT/20261115-090000 lib=$TESTE_DIR/remover-lib.sh sd s
  # Backups no formato das versões antigas: o starship já existia antes da 1ª execução (é do usuário);
  # a 2ª instalou o ghostty e o app Extensões
  mkdir -p "$b1/dconf" "$b1/files$CONFIG_HOME/ghostty" "$b2/dconf"
  ln -s 20261101-100000 "$BACKUP_ROOT/original"
  printf '/org/gnome/shell/\t1.ini\n' >"$b1/dconf/index.tsv"
  printf "[/]\nfavorite-apps=['firefox.desktop']\n" >"$b1/dconf/1.ini"
  : >"$b2/dconf/index.tsv"; : >"$b1/extensions-before.txt"
  printf 'starship\n' >"$b1/packages-before.txt"
  printf 'fonts-inter\n' >"$b1/packages-installed.txt"
  printf 'ghostty\ngnome-shell-extension-prefs\n' >"$b2/packages-installed.txt"
  printf 'saved\t%s\t\nabsent\t%s\t\n' "$CONFIG_HOME/ghostty/config.ghostty" "$CONFIG_HOME/starship.toml" >"$b1/files.tsv"
  printf 'absent\t%s\t\n' "$CONFIG_HOME/ubuntu-xdg-terminals.list" >"$b2/files.tsv"
  printf '# minha config do ghostty\nfont-size = 13\n' >"$b1/files$CONFIG_HOME/ghostty/config.ghostty"
  # O que as versões antigas deixavam no HOME
  mkdir -p "$CONFIG_HOME/ghostty/themes" "$EXT_DIR/clipboard-indicator@tudmotu.com" "$HOME/.cache/clipboard-indicator@tudmotu.com" \
           "$DATA_HOME/gnome-shell/extension-updates/$EXT_BLUR" "$DATA_HOME/gnome-shell/extension-updates/outra@exemplo"
  printf '# Gerado por setup-ubuntu.sh (Ghostty 1.3 · Ubuntu 26.04)\ntheme = setup-azul\n' >"$CONFIG_HOME/ghostty/config.ghostty"
  printf '# Paleta azul, modo escuro (setup-ubuntu.sh)\n' >"$CONFIG_HOME/ghostty/themes/setup-azul"
  printf '# Gerado por setup-ubuntu.sh — prompt\n' >"$CONFIG_HOME/starship.toml"
  printf '# setup-ubuntu.sh: terminal padrão\ncom.mitchellh.ghostty.desktop\n' >"$CONFIG_HOME/ubuntu-xdg-terminals.list"
  printf '[{"contents":"senha-copiada"}]' >"$HOME/.cache/clipboard-indicator@tudmotu.com/registry.txt"
  # Blur my Shell de uma versão antiga do script: sem a marca da versão fixada
  mkdir -p "$EXT_DIR"
  ego_install "$EXT_BLUR" "$EXT_BLUR_TAG" "$EXT_BLUR_SHA256" >/dev/null || falha "não consegui instalar o Blur my Shell para o teste"
  rm -f "$EXT_DIR/$EXT_BLUR/$EXT_PIN_FILE"
  compile_schemas "$EXT_BLUR"
  sd=$EXT_DIR/$EXT_BLUR/schemas
  com_dbus bash -c '
    gsettings set org.gnome.shell enabled-extensions "[\"clipboard-indicator@tudmotu.com\", \"blur-my-shell@aunetx\"]"
    gsettings set org.gnome.shell.keybindings toggle-message-tray "[\"<Super>m\"]"
    gsettings set org.gnome.shell favorite-apps "[\"firefox.desktop\", \"com.mitchellh.ghostty.desktop\"]"
    gsettings --schemadir "$1" set org.gnome.shell.extensions.blur-my-shell.applications whitelist "[\"com.mitchellh.ghostty\"]"
    dconf write /org/gnome/shell/extensions/clipboard-indicator/history-size 50' _ "$sd" >/dev/null
  # O remover-dependencias.sh carregado sem o main, com o apt e o sudo simulados: nada sai do HOME do teste
  head -n -1 "$RAIZ/remover-dependencias.sh" >"$lib"
  roda_remover() {  # roda_remover PACOTES_INSTALADOS(0|1) ARGUMENTOS...
    com_dbus SIMULA_INSTALADOS="$1" bash -c '
      source "$1"; shift
      pkg_installed() { [[ $SIMULA_INSTALADOS == 1 && $1 =~ ^(ghostty|starship|gnome-shell-extension-prefs)$ ]]; }
      sudo() { echo "[sudo simulado] $*"; }
      sleep() { :; }
      main "$@"' _ "$lib" "${@:2}" 2>&1
  }

  # --simular: mostra o plano e não muda nada
  s=$(roda_remover 1 --simular) || falha "--simular saiu com erro:\n$s"
  contem "$s" "Desativar e apagar a extensão Clipboard Indicator"
  contem "$s" "Desinstalar gnome-shell-extension-prefs ghostty (" "só os pacotes que o script instalou"
  contem "$s" "starship: instalado por você" "o starship já existia antes do script e fica"
  contem "$s" "Devolver o seu ~/.config/ghostty/config.ghostty"
  contem "$s" "O Blur my Shell instalado não é a versão fixada" "devia apontar o setup-ubuntu.sh para fixar a versão"
  contem "$s" "nada foi alterado"
  existe "$EXT_DIR/clipboard-indicator@tudmotu.com" "--simular não pode remover nada"
  existe "$HOME/.cache/clipboard-indicator@tudmotu.com" "--simular não pode apagar o histórico"

  # Aplicando
  s=$(roda_remover 1 --sem-perguntar --apagar-historico) || falha "a remoção saiu com erro:\n$s"
  contem "$s" "[sudo simulado] apt-get remove -y gnome-shell-extension-prefs ghostty" "só os pacotes que o script instalou"
  nao_contem "$s" "remove -y gnome-shell-extension-prefs starship" "o starship do usuário não pode ser removido"
  igual "['blur-my-shell@aunetx']" "$(dconf_le /org/gnome/shell/enabled-extensions)" "o Clipboard Indicator devia sair das extensões ativas"
  contem "$(dconf_le /org/gnome/shell/keybindings/toggle-message-tray)" "'<Super>v'" "o Super+V devia voltar às notificações"
  igual "['firefox.desktop', 'org.gnome.Ptyxis.desktop']" "$(dconf_le /org/gnome/shell/favorite-apps)" "o Ptyxis no lugar do Ghostty na dock"
  nao_contem "$(dconf_le /org/gnome/shell/extensions/blur-my-shell/applications/whitelist)" ghostty "o Ghostty devia sair do blur"
  igual "" "$(com_dbus dconf dump /org/gnome/shell/extensions/clipboard-indicator/ 2>/dev/null)" "o dconf do Clipboard Indicator devia ser zerado"
  nao_existe "$EXT_DIR/clipboard-indicator@tudmotu.com"
  nao_existe "$HOME/.cache/clipboard-indicator@tudmotu.com" "o histórico devia ser apagado (--apagar-historico)"
  nao_existe "$DATA_HOME/gnome-shell/extension-updates/$EXT_BLUR" "a atualização pendente do Blur my Shell devia sair"
  existe "$DATA_HOME/gnome-shell/extension-updates/outra@exemplo" "a atualização de outra extensão não é do script"
  nao_existe "$CONFIG_HOME/starship.toml"; nao_existe "$CONFIG_HOME/ubuntu-xdg-terminals.list"
  nao_existe "$CONFIG_HOME/ghostty/themes"
  igual "$(printf '# minha config do ghostty\nfont-size = 13')" "$(<"$CONFIG_HOME/ghostty/config.ghostty")" "a config do Ghostty de antes do script devia voltar"
  s=$(find "$BACKUP_ROOT" -maxdepth 1 -name 'remocao-*' -type d)
  [[ -n $s && -s $s/shell.ini ]] || falha "a cópia do dconf antes da remoção devia existir"
  igual 700 "$(stat -c %a "$s")" "a cópia do dconf devia ser só do usuário"

  # De novo: nada a fazer
  s=$(roda_remover 0 --simular) || falha "a 2ª execução saiu com erro:\n$s"
  contem "$s" "Nada a remover" "a 2ª execução não devia encontrar nada"
}

teste_remover_sem_confirmacao_nao_apaga_o_historico() {
  requer_gnome
  local b1=$BACKUP_ROOT/20261101-100000 lib=$TESTE_DIR/remover-lib.sh s hist=$HOME/.cache/clipboard-indicator@tudmotu.com
  mkdir -p "$b1/dconf" "$EXT_DIR/clipboard-indicator@tudmotu.com" "$hist"
  ln -s 20261101-100000 "$BACKUP_ROOT/original"
  : >"$b1/dconf/index.tsv"; : >"$b1/files.tsv"; : >"$b1/extensions-before.txt"
  printf '[{"contents":"senha-copiada"}]' >"$hist/registry.txt"
  head -n -1 "$RAIZ/remover-dependencias.sh" >"$lib"
  # --sem-perguntar sem --apagar-historico: a extensão sai, mas o histórico (dado do usuário) fica
  s=$(com_dbus bash -c 'source "$1"; sudo() { echo "[sudo simulado] $*"; }; sleep() { :; }; main --sem-perguntar' _ "$lib" 2>&1) ||
    falha "a remoção saiu com erro:\n$s"
  nao_existe "$EXT_DIR/clipboard-indicator@tudmotu.com" "a extensão devia sair"
  existe "$hist/registry.txt" "o histórico só pode ser apagado com confirmação ou --apagar-historico"
  contem "$s" "O histórico ficou em" "devia avisar onde o histórico ficou"
  # Sem terminal e sem --sem-perguntar, não aplica nada
  mkdir -p "$EXT_DIR/clipboard-indicator@tudmotu.com"
  if s=$(com_dbus bash -c 'source "$1"; main' _ "$lib" </dev/null 2>&1); then falha "sem terminal para confirmar, devia parar"; fi
  contem "$s" "Sem terminal para confirmar"
  existe "$EXT_DIR/clipboard-indicator@tudmotu.com" "sem confirmação, nada devia ser removido"
}
