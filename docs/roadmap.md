# Roadmap

O objetivo é deixar o Ubuntu cada vez mais bonito, uma melhoria de cada vez. Estes itens são **ideias a avaliar**: antes de implementar, confirme se o pacote ou a extensão existe e funciona no Ubuntu 26.04 / GNOME 50.

Ao implementar um item, marque-o aqui, documente em [etapas.md](etapas.md) e siga o checklist de [arquitetura.md](arquitetura.md#como-adicionar-uma-etapa).

## Visual da área de trabalho

- [ ] **Papel de parede na tela de bloqueio** separado do da área de trabalho (`org.gnome.desktop.screensaver`). Hoje o bloqueio usa o mesmo da paleta. Exige `/org/gnome/desktop/screensaver/` em `DCONF_PATHS`.
- [ ] **Terminal que acompanha a troca de modo feita pelo GNOME** (Ptyxis com `[Light]`/`[Dark]` na paleta). Hoje, com paleta, o terminal fica no modo do script porque o prompt tem cores fixas no `~/.bashrc`; seria preciso um prompt que passe no contraste nos dois fundos. Com a `neutro` o descompasso fica mais visível: o papel de parede troca sozinho junto com o modo, e o terminal não.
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

## Terminal

- [ ] **Mais cores da paleta no Ptyxis:** `CursorForeground` (o fundo, como o `cursor-text` que o Ghostty tinha) e `TitlebarBackground`/`TitlebarForeground` (a superfície, hoje sem uso desde que a seleção do Ghostty saiu). O Ptyxis não tem cor de seleção na paleta.
- [ ] **Ferramentas de terminal com cores coerentes** com a paleta (ex.: `bat`, `eza`, `fzf`), de forma opcional.
- [ ] **Realce de sintaxe e autosugestões no Bash** com o ble.sh, se um dia ele entrar no APT oficial.

## Dívidas técnicas

- [ ] **Teste visual automatizado:** um GNOME sem tela (`mutter --headless`) com captura de tela, para conferir o vidro e a dock sem uma VM.
- [ ] **Ferramenta para atualizar o pin do Blur my Shell** (`tools/`): baixar a versão nova e a fixada, mostrar o diff, os padrões de risco e o SHA-256, e trocar as três constantes juntas. Hoje é o procedimento manual de [seguranca.md](seguranca.md#como-atualizar-a-versão-fixada).
- [ ] **Revisão linha a linha do Blur my Shell v78.** A verificação de 2026-11-30 foi uma varredura dirigida (subprocessos, rede, injeção de entrada, tela de bloqueio).
- [ ] **`TOTAL_STEPS` calculado automaticamente**, em vez de fixo em 12.
- [ ] **`--dry-run`**, para ver o que mudaria sem aplicar.
- [ ] **`--only` / `--skip ETAPA`**, para iterar numa etapa sem rodar todas.
- [ ] **Limpeza de backups antigos**, sempre preservando o `original`.
- [ ] **dock-peek que sobreviva a upgrades do GNOME** (hoje declara só o `SHELL_MAJOR` atual).
- [ ] **Wallpapers mais leves:** os PNGs 8K de `wlppr/` têm uns 21 MB cada, e os dois da `neutro` uns 9 MB (cerca de 126 MB no total, todos no histórico do git). Um formato com compressão (WebP ou JPEG de alta qualidade) ou o Git LFS deixariam o clone menor; as paletas precisariam ser conferidas de novo depois da conversão.
- [ ] **Capturas de tela** no README (`docs/img/`), com antes e depois.
- [ ] Avaliar **dividir o script em módulos** (`lib/`). Hoje ser um arquivo único facilita copiar e rodar.

## Feito

*(mova para cá os itens concluídos, com a data)*

- [x] **2026-11-28:** o script não troca mais o shell de login para o zsh. O Bash continua padrão, com o mesmo prompt Starship (na época, sempre ciano).
- [x] **2026-11-28:** paletas tiradas dos wallpapers de `wlppr/` (`--paleta`, `--listar-paletas`, `tools/extrair-paletas.py`), com o papel de parede aplicado em `picture-uri` e `picture-uri-dark`. Sem `--paleta` o script não mexe mais em cores.
- [x] **2026-11-28:** modo claro: `--escuro` e `--claro`, com variante clara de cada paleta para terminal e Starship e o véu dos menus seguindo o modo.
- [x] **2026-11-29:** a paleta fica lembrada (`~/.config/setup-ubuntu/paleta`): rodar sem `--paleta` mantém as cores no terminal, no prompt e no vidro, sem regravar destaque nem papel de parede, e `--sem-paleta` as tira. As cores do prompt passaram a se chamar `PROMPT_*` (os nomes `CYAN*` ainda valem).
- [x] **2026-11-29:** rolar o mouse sobre a dock troca de área de trabalho (`scroll-action 'switch-workspace'`), também sobre os ícones na dock pequena (`icon-size-fixed false`).
- [x] **2026-11-30:** wallpapers com versão clara e escura: a paleta `neutro` (preto e branco) grava um em `picture-uri` e o outro em `picture-uri-dark`, e o GNOME troca junto com o modo. O extrator junta pares `NOME_escuro`/`NOME_claro` e monta em cinza a paleta de uma imagem sem cor.
- [x] **2026-11-30:** análise de segurança das dependências ([seguranca.md](seguranca.md)). Saíram o Clipboard Indicator, o app Extensões (que fazia o Shell atualizar extensões sozinho), o Starship (o prompt agora é só do Bash, sem rodar nada dentro de repositórios) e o Ghostty (o terminal é o Ptyxis). O Blur my Shell ficou numa versão fixa, conferida por SHA-256 e fora da tela de bloqueio. O `remover-dependencias.sh` tira o que sobrou em computadores que rodaram uma versão antiga.
- [x] **2026-11-30:** endurecimento do script: `PATH` fixo, `chsh` só com shell de `/etc/shells`, backup criado com `umask 077`, permissão dos dotfiles preservada, `--no-install-recommends`, `universe` só quando falta uma fonte. A prévia das paletas não carrega mais fontes do Google.
- [x] **2026-11-30:** todas as opções são validadas no `preflight` (`UI_FONT`/`MONO_FONT`, `TERMINAL_OPACITY`, `DOCK_ICON_SIZE`, `NIGHT_LIGHT_TEMP`, `TERMINAL_BLUR`, `USE_LOCATION` e `SETUP_PYTHON` passaram a ser conferidas).
- [x] **2026-11-30:** testes automáticos em `tests/` (estáticos com ShellCheck e as regras de segurança, paletas, unidade e integração com o script inteiro e o `--restore`), rodando no GitHub a cada merge na `deploy` e em todo PR para a `deploy` ou a `main`, num container do Ubuntu 26.04 ([testes.md](testes.md)). Fluxo de contribuição: PR para a `deploy`, depois `deploy` → `main`, com as duas branches protegidas (PR e testes obrigatórios; a `main` só aceita a `deploy`).
