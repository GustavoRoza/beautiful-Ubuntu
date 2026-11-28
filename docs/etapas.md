# Etapas do script

Cada etapa é uma função chamada por `main()`, nesta ordem. As escritas no gsettings passam por `gset`/`xset`/`strv` (ver [arquitetura.md](arquitetura.md)): se a chave não existe na versão instalada, o script avisa e segue em frente.

## 1. Verificando o ambiente — `preflight`

**Aborta** se:
- está rodando como root;
- não há sessão D-Bus ou a sessão não é GNOME;
- falta algum destes comandos: `gnome-shell gsettings apt-get apt-cache dpkg-query getent fc-list`;
- alguma opção é inválida (`TERMINAL_APP`, `ACCENT`, `DOCK_PEEK_MS`, `GLASS_BLUR`, `GLASS_TINT`, `CYAN*`).

**Só avisa e continua** se a distro não for Ubuntu, a versão não for 26.04, a sessão não for Wayland ou o GNOME for anterior ao 47 (sem `accent-color` nativo).

Também lê a versão do GNOME Shell (`SHELL_VERSION`, `SHELL_MAJOR`) e guarda o estado anterior para o backup: shell de login, pacotes já instalados e extensões presentes em `~/.local/share/gnome-shell/extensions`.

## 2. Pacotes do sistema — `install_packages`

Instala só o que falta, e só aí chama o `sudo`. Habilita o componente `universe` se ele não estiver ativo.

| Pacote | Para quê |
|---|---|
| `starship` | prompt |
| `fonts-inter`, `fonts-hack` | fontes da interface e monoespaçada |
| `gnome-shell-extension-prefs` | app Extensões; com ele o Shell atualiza as extensões sozinho |
| `python3-gi` | trechos em Python (Gio) embutidos no script |
| `dconf-cli` | backup e restauração |
| `libglib2.0-bin` | `gsettings`, `glib-compile-schemas` |
| `ghostty` | terminal (universe); não é instalado com `TERMINAL_APP=ptyxis` |

Pacotes que não estão disponíveis geram um aviso e ficam de fora. Se nenhum for encontrado (fora o Ghostty), o script para, porque o APT provavelmente está com problema. No fim da etapa ele define `TERM_CHOICE`: `ghostty` se o comando existir e `TERMINAL_APP` não for `ptyxis`; caso contrário, `ptyxis`.

## 3. Backup — `make_backup`

Grava em `~/setup-ubuntu-backup/<data-hora>/` um dump completo do dconf, os caminhos do dconf que o script altera, o shell de login e as listas de pacotes e extensões. Os arquivos são registrados depois, à medida que vão sendo alterados. Detalhes em [backup-e-restauracao.md](backup-e-restauracao.md).

## 4. Aparência — `apply_appearance`

| Chave (`org.gnome.desktop.interface`, salvo indicação) | Valor |
|---|---|
| `color-scheme` | `'prefer-dark'` |
| `accent-color` | `$ACCENT` |
| `gtk-theme` | `Yaru-<variante>-dark` (só se o tema existir) |
| `icon-theme` | o mesmo, **só se** o tema de ícones atual for Yaru* (um tema próprio é mantido) |
| `font-name`, `document-font-name` | `$UI_FONT` (só se o fontconfig achar a família) |
| `org.gnome.desktop.wm.preferences titlebar-font` | `<família> Bold <tamanho>` |
| `monospace-font-name` | `$MONO_FONT` (só se o fontconfig achar a família) |

Mapeamento do destaque para a variante Yaru (o mesmo que o libadwaita do Ubuntu usa):

| `ACCENT` | blue | teal | green | yellow | orange | red | pink | purple | slate | brown |
|---|---|---|---|---|---|---|---|---|---|---|
| Yaru | blue | prussiangreen | olive | yellow | *(padrão)* | red | magenta | purple | sage | wartybrown |

## 5. Luz noturna — `apply_night_light`

`org.gnome.settings-daemon.plugins.color`: ligada, horário automático, temperatura `$NIGHT_LIGHT_TEMP` K, com 18:30–06:30 como reserva para quando não há localização.
Com `USE_LOCATION=1`, liga `org.gnome.system.location` com precisão de cidade, que é o que permite calcular o pôr do sol.

## 6. Áreas de trabalho, gestos e Alt+Tab — `apply_workspaces`

| Chave | Valor |
|---|---|
| `org.gnome.mutter dynamic-workspaces` | `true` |
| `org.gnome.desktop.peripherals.touchpad send-events` | `'enabled'` (os gestos de 3 dedos são nativos) |
| `org.gnome.shell.window-switcher current-workspace-only` | `true` (Alt+Tab) |
| `org.gnome.shell.app-switcher current-workspace-only` | `true` (Super+Tab) |

## 7. Ubuntu Dock — `apply_dock`

Schema `org.gnome.shell.extensions.dash-to-dock`. A etapa é pulada se ele não existir.

| Chave | Valor | Efeito |
|---|---|---|
| `dock-position` | `'BOTTOM'` | embaixo |
| `extend-height` | `false` | flutuante e centralizada, sem "modo painel" |
| `dash-max-icon-size` / `icon-size-fixed` | `$DOCK_ICON_SIZE` / `true` | tamanho fixo dos ícones |
| `dock-fixed` / `autohide` / `intellihide` | `false` / `true` / `true` | auto-ocultar |
| `intellihide-mode` | `'ALL_WINDOWS'` | esconde quando qualquer janela encosta nela |
| `transparency-mode` / `custom-background-color` | `'DEFAULT'` / `false` | o fundo fica por conta do Blur my Shell |
| `isolate-workspaces` | `true` | só os apps da área atual |

## 8. Extensões — `install_extensions`

Remove extensões aposentadas, baixa Blur my Shell e Clipboard Indicator do extensions.gnome.org, gera a extensão local `dock-peek@setup-ubuntu` e ativa todas. Ver [extensoes.md](extensoes.md).

## 9. Configuração das extensões — `configure_extensions`

Configura o Blur my Shell (pipelines de vidro e onde cada um é aplicado) e o Clipboard Indicator, mas só os que tiverem schemas compilados disponíveis. Ver [extensoes.md](extensoes.md).

## 10. Terminal — `configure_terminal`

Paleta escura em tons de ciano para os dois terminais: fundo `#0b1519`, texto `#d3e8ed` (contraste ≈ 14:1), seleção `#16505c` e 16 cores, das quais a 6 e a 14 vêm de `$CYAN` e `$CYAN_LIGHT`.

**Ghostty** (arquivos gerados por inteiro):
- `~/.config/ghostty/themes/setup-ciano`: tema;
- `~/.config/ghostty/config.ghostty`: `theme`, `font-family`, `background-opacity`, e o atalho `ctrl+shift+insert=paste_from_clipboard` (é a tecla que o Clipboard Indicator envia para colar num terminal).

**Ptyxis**:
- `~/.local/share/org.gnome.Ptyxis/palettes/setup-ciano.palette`;
- `org.gnome.Ptyxis`: `use-system-font true`, `interface-style 'dark'`. Se o Ptyxis nunca foi aberto, cria o perfil padrão; nele grava `palette 'setup-ciano'` e `opacity $TERMINAL_OPACITY`.

**Os dois**:
- `~/.config/ubuntu-xdg-terminals.list`: terminal padrão do `xdg-terminal-exec` (Ctrl+Alt+T e "Abrir no terminal"). Com Ghostty, o Ptyxis entra como segunda opção;
- o terminal é adicionado aos favoritos da dock (`org.gnome.shell favorite-apps`).

## 11. Prompt do Bash — `configure_shell`

O shell de login **não é alterado**: continua o Bash de sempre, só que com outro visual.

O `~/.bashrc` recebe um **bloco gerenciado** entre `# >>> setup-ubuntu >>>` e `# <<< setup-ubuntu <<<`, e o resto do arquivo fica como estava. O bloco só age em shells interativos e faz três coisas:
- liga as completions coloridas do readline: `colored-stats` usa as cores do `ls` e `colored-completion-prefix` destaca o trecho já digitado;
- inicia o Starship, se ele estiver instalado;
- mantém o título da janela como no prompt padrão do Ubuntu (`usuário@máquina: pasta`), que o Starship sozinho não define (`starship_precmd_user_func`).

O `~/.config/starship.toml` é gerado por inteiro. O prompt segue o formato do Ubuntu, sem ícones: `usuário@máquina:~/pasta (branch)$`, com as cores `CYAN_USER`, `CYAN_LIGHT`, `CYAN_BRANCH` e `CYAN` (símbolo `$`). Ele vale nos terminais abertos depois da execução, sem precisar de logout.

**Migração de versões anteriores** (`retire_zsh`): as versões antigas trocavam o shell de login para o zsh. Se o shell atual é o zsh e o do primeiro backup não era, o script volta para o shell do backup (`sudo chsh`). Ele também tira os blocos do setup-ubuntu de `~/.zshenv`, `~/.zprofile` e `~/.zshrc`, e apaga os arquivos que não existiam antes e ficaram vazios. Se o zsh já era o shell antes do script, nada disso é feito. Os pacotes do zsh não são desinstalados.

## 12. Resumo — `summary`

Lista o que foi aplicado (`APPLIED`), onde ficou o backup, como desfazer, o que já vale na hora e o que pede logout/login (`NEED_RELOGIN`), e repete todos os avisos (`WARNINGS`).
