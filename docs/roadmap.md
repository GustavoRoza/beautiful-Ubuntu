# Roadmap

O objetivo é deixar o Ubuntu cada vez mais bonito, uma melhoria de cada vez. Estes itens são **ideias a avaliar**: antes de implementar, confirme se o pacote ou a extensão existe e funciona no Ubuntu 26.04 / GNOME 50.

Ao implementar um item, marque-o aqui, documente em [etapas.md](etapas.md) e siga o checklist de [arquitetura.md](arquitetura.md#como-adicionar-uma-etapa).

## Visual da área de trabalho

- [ ] **Papel de parede** que combine com a paleta ciano, com versões clara e escura (`org.gnome.desktop.background picture-uri` / `picture-uri-dark`) e o mesmo na tela de bloqueio (`org.gnome.desktop.screensaver`). Exige colocar `/org/gnome/desktop/background/` e `/org/gnome/desktop/screensaver/` em `DCONF_PATHS`.
- [ ] **Barra de cima:** dia da semana no relógio e porcentagem da bateria (`clock-show-weekday`, `show-battery-percentage` em `org.gnome.desktop.interface`, caminho que já está no backup).
- [ ] **Botões da barra de título** (`org.gnome.desktop.wm.preferences button-layout`).
- [ ] **Dock mais limpa:** esconder lixeira e unidades montadas (`show-trash`, `show-mounts`) e escolher a posição do botão de apps (`show-apps-at-top`).
- [ ] **Cantos arredondados** nas janelas, com uma extensão do extensions.gnome.org (verificar compatibilidade com o GNOME 50).
- [ ] **Tema de cursor** que combine com o visual.
- [ ] **Tela de login (GDM)** com o mesmo destaque e papel de parede. Exige root e muda o sistema inteiro, então convém avaliar se cabe no escopo.
- [ ] **Splash de boot (Plymouth).** Mesma ressalva.

## Coerência entre apps

- [ ] **Apps Flatpak GTK3** seguindo o tema Yaru escolhido.
- [ ] **Apps Qt** com aparência próxima à do GNOME no modo escuro.
- [ ] **Modo claro:** hoje só existe o escuro; faltariam uma paleta clara para terminal e Starship e um `ACCENT` que funcione nos dois.

## Terminal

- [ ] **Espaçamento interno e estilo de cursor** no Ghostty (`window-padding-x/y`, `cursor-style`).
- [ ] **Personalizações do usuário que não sejam sobrescritas:** hoje `config.ghostty` e `starship.toml` são gerados por inteiro. O Ghostty aceita incluir um arquivo opcional (`config-file = ?…`), o que abriria espaço para um `user.ghostty`.
- [ ] **Ferramentas de terminal com cores coerentes** com a paleta (ex.: `bat`, `eza`, `fzf`), de forma opcional.
- [ ] **Realce de sintaxe e autosugestões no Bash** com o ble.sh, se um dia ele entrar no APT oficial.

## Dívidas técnicas

- [ ] **ShellCheck** num GitHub Action rodando a cada push.
- [ ] **`TOTAL_STEPS` calculado automaticamente**, em vez de fixo em 12.
- [ ] **Validar as opções que ainda passam sem checagem:** `UI_FONT`/`MONO_FONT` (formato "Família Tamanho"), `TERMINAL_OPACITY` (0–1), `DOCK_ICON_SIZE`, `NIGHT_LIGHT_TEMP`, `TERMINAL_BLUR`, `USE_LOCATION`.
- [ ] **`--dry-run`**, para ver o que mudaria sem aplicar.
- [ ] **`--only` / `--skip ETAPA`**, para iterar numa etapa sem rodar todas.
- [ ] **Limpeza de backups antigos**, sempre preservando o `original`.
- [ ] **dock-peek que sobreviva a upgrades do GNOME** (hoje declara só o `SHELL_MAJOR` atual).
- [ ] **Capturas de tela** no README (`docs/img/`), com antes e depois.
- [ ] Avaliar **dividir o script em módulos** (`lib/`). Hoje ser um arquivo único facilita copiar e rodar.

## Feito

*(mova para cá os itens concluídos, com a data)*

- [x] **2026-11-28:** o script não troca mais o shell de login para o zsh. O Bash continua padrão, com o mesmo prompt Starship em ciano.
