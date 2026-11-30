# Decisões de projeto

O porquê de cada escolha, para que uma melhoria futura não desfaça uma delas sem querer. Quando tomar uma decisão nova e não óbvia, acrescente uma entrada aqui.

## Plataforma

- **Ubuntu 26.04 + GNOME 50, só Wayland.** No GNOME 50 não existe sessão X11, então não dá para reiniciar o Shell (Alt+F2 r). Extensões novas só carregam depois de logout/login, e o resumo diz isso.
- **Cor de destaque nativa, sem tema de terceiros.** O `accent-color` existe desde o GNOME 47. Para os apps GTK3 e os ícones, o script usa a variante Yaru correspondente (`teal` → `Yaru-prussiangreen-dark`), exatamente como o app Configurações faz.
- **As extensões do Ubuntu não são reinstaladas.** Dock e Tiling Assistant vêm em `gnome-shell-ubuntu-extensions` e são ligados pelo modo de sessão. Para desligar uma delas, usa-se `disabled-extensions`.
- **Só repositórios oficiais.** Pacotes vêm do APT do Ubuntu (main + universe) e a única extensão de terceiros vem do extensions.gnome.org, numa versão fixa.
- **O mínimo de dependências, e nenhuma que mude sozinha (2026-11-30).** A análise completa está em [seguranca.md](seguranca.md). Uma dependência nova só entra se vier do APT oficial ou, no caso de uma extensão, com `version_tag` e SHA-256 fixos no script.

## Extensões

- **Download direto do extensions.gnome.org, sem o `gext`.** O `gext` tenta reiniciar o Shell (o que não tem efeito no GNOME 50) e puxa dependências do PyPI.
- **Blur my Shell em versão fixa, conferida por SHA-256 (2026-11-30).** Antes, o script baixava "a versão mais nova para este GNOME" e o Shell a atualizava sozinho. Agora ele baixa o `version_tag` fixado (`EXT_BLUR_TAG`), confere o SHA-256 do zip antes de abri-lo e reinstala a versão fixada se a instalada for outra. Atualizar é trocar o pin depois de ler o diff (ver [seguranca.md](seguranca.md#como-atualizar-a-versão-fixada)).
- **O Blur my Shell não roda na tela de bloqueio (2026-11-30).** Ele declara `unlock-dialog` e, nesse modo, troca funções do diálogo de desbloqueio do Shell. O script tira o `unlock-dialog` do `metadata.json` instalado e desliga o componente `lockscreen`. O GNOME já desfoca o papel de parede ali.
- **O app Extensões não é mais instalado (2026-11-30; antes era).** Era ele que fazia o Shell atualizar as extensões sozinho, a cada 24 h e sem revisão. O Ubuntu 26.04 não o instala por padrão. Se ele (ou o Extension Manager) estiver presente, o script avisa. `allow-extension-installation=false` não foi usada como trava porque também impede o Shell de carregar as extensões de `~/.local/share`.
- **O Clipboard Indicator foi removido (2026-11-30).** Ele lia toda a área de transferência e, com as configurações que o script usava, gravava o histórico em texto puro em `~/.cache`, senhas incluídas. O Super+V volta às notificações.
- **Restos de versões anteriores: o script avisa e o `remover-dependencias.sh` remove.** Ao contrário do Tiling Shell, que o `setup-ubuntu.sh` remove sozinho, a remoção aqui envolve `sudo apt-get remove` e apagar um histórico que pode ter dados do usuário. Por isso fica num script à parte, que mostra o plano e pede confirmação.
- **O Tiling Shell foi aposentado** e o Tiling Assistant do próprio Ubuntu voltou a ser usado para encaixar janelas.
- **A "dock que aparece ao trocar de área" é uma extensão local** gerada pelo script, porque a Ubuntu Dock não tem essa opção. Ela usa o mesmo mecanismo (`requiresVisibility`) que a dock usa para apps urgentes.

## Visual

- **Fontes Inter e Hack no lugar de SF Pro e SF Mono.** A licença das fontes da Apple só permite usá-las em sistemas Apple. A Inter é a alternativa aberta mais próxima da SF Pro. A Hack tem a mesma base (Bitstream Vera/DejaVu) da Menlo, a fonte de terminal do Mac antes da SF Mono.
- **Liquid Glass claro na barra e na dock; nos menus, um véu na cor do fundo do Shell.** No modo escuro o texto dos menus e notificações é branco e, sobre janelas claras, precisa de um véu escuro para continuar legível, como no material escuro do macOS/iOS. No modo claro o texto é escuro e o véu é claro (ver "O véu dos menus segue o modo", abaixo).
- **Blur dinâmico na barra e na dock.** O blur estático só desfoca o papel de parede e vira um bloco opaco quando passa sobre uma janela.
- **O blur do terminal vem do Blur my Shell**, que desfoca o que está atrás da janela do Ptyxis.
- **O terminal é o Ptyxis (2026-11-30; antes era o Ghostty, quando disponível).** O Ghostty vem do universe, é um projeto novo e um terminal interpreta dados não confiáveis o tempo todo (ele já teve o CVE-2024-56803). O Ptyxis é do main, já vem instalado e é o terminal padrão do Ubuntu 26.04. `TERMINAL_APP` deixou de existir.
- **Paletas tiradas dos wallpapers (2026-11-28).** A identidade visual deixou de ser um ciano fixo. Cada wallpaper de `wlppr/` dá uma paleta de cinco papéis (fundo, superfície, primária, secundária, acento), extraída por `tools/extrair-paletas.py` com k-means em OKLab. Detalhes que não são óbvios:
  - o peso de cada cor é a **raiz** da frequência, para o fundo liso (mais da metade dos pixels) não engolir as cores pequenas e vivas;
  - a primária e a secundária são o tom **mais saturado** da maior e da segunda maior família de matiz (com pelo menos 2% da imagem), e não o mais frequente, que costuma ser a sombra do degradê;
  - o acento é o tom claro (L ≥ 0,6) mais vivo que se afasta das outras duas na matiz; os tons médios viravam cores barrentas no texto. Com k = 16 a escolha fica estável entre amostragens de 360 a 640 px; com k = 12 o acento do `vermelho` oscilava;
  - o nome vem da matiz da primária. Por isso nenhuma paleta se chama `roxo`: o violeta só aparece como secundária;
  - o script recebe as cores prontas e não depende de Pillow nem de numpy.
- **Contraste mínimo: 4,5:1 para texto e 3:1 para o prompt em negrito**, sobre o fundo do terminal. A cor que não passa é clareada (no modo claro, escurecida) em OKLCH mantendo a matiz. Quatro cores do prompt escuro ficam perto de 3:1 (o `$` da `azul` e as secundárias de `amarelo`, `ciano` e `verde`), e cinco do prompt claro também (os `$` de `amarelo`, `ciano` e `verde` e as secundárias de `azul` e `vermelho`); subir para 4,5:1 foi avaliado e recusado para manter as cores das paletas aprovadas.
- **Cores ANSI derivadas da paleta.** A primária, a secundária e o acento ocupam a cor ANSI cuja faixa de matiz contém a deles; as demais ficam com os tons da antiga paleta ciano. Vermelho (10°–40° em OKLCH) e verde (130°–170°) têm faixas estreitas para continuarem lembrando erro e sucesso. No modo claro, "brilhante" é o tom mais escuro (mais contraste), e o branco (7 e 15) fica fora da regra de contraste, como o preto (0) no modo escuro.
- **Destaque do GNOME pela matiz da primária** da variante escura, comparada com as cores de destaque do libadwaita (`slate` se a primária for quase cinza). A mesma primária escura dá o tom do vidro nos dois modos: a do modo claro, escurecida para o contraste, ficaria apagada no vidro.
- **Sem paleta, o script não mexe em cores nem no papel de parede (2026-11-28).** Antes ele aplicava sempre o ciano, o `teal` e o modo escuro. Agora, sem paleta, destaque, tema GTK, tema do terminal e prompt ficam como estão: o Bash fica com o prompt do Ubuntu. O ciano feito à mão foi removido: só existem as paletas dos wallpapers.
- **A paleta fica lembrada (2026-11-29).** Até então, rodar sem `--paleta` depois de uma execução com paleta (para mudar só a dock, por exemplo) deixava o sistema misturado: o destaque, o papel de parede e a paleta do Ptyxis ficavam, mas o tema do Ghostty, o tom do vidro e o Starship sumiam, porque esses arquivos são regenerados a cada execução. Agora a última paleta fica em `~/.config/setup-ubuntu/paleta` e:
  - sem `--paleta`, ela continua só no que o script regenera (terminal, prompt e vidro). O destaque, o tema GTK e o papel de parede são configurações do sistema, e só um `--paleta` explícito os grava; assim, uma troca feita depois no app Configurações sobrevive a uma nova execução;
  - `--sem-paleta` esquece a paleta e tira as cores dela do terminal, do prompt e do vidro, sem precisar do `--restore` (que desfaria todo o resto);
  - o modo não é lembrado: vale o de `--escuro`/`--claro` ou o atual do sistema, como com `--paleta`. Por isso rodar de novo depois de trocar o modo no GNOME acerta o terminal, o prompt e o véu dos menus.
- **`PROMPT_*` no lugar de `CYAN*` (2026-11-29).** As variáveis das cores do prompt tinham o nome do ciano fixo de antes das paletas. Os nomes antigos continuam aceitos, com um aviso.
- **Modo escuro e claro por parâmetro (`--escuro`, `--claro`).** Cada paleta tem as duas variantes. Sem nenhum dos dois, o modo do sistema não muda e a paleta usa a variante do modo atual. O terminal e o prompt **ficam no modo do script**: o prompt tem cores fixas no `~/.bashrc` e não acompanha uma troca feita pelo GNOME; deixar o terminal seguir o sistema faria o prompt descasar dele. Para trocar, roda-se o script de novo. Sem paleta não há esse motivo, e o Ptyxis não é preso a um modo (2026-11-29; antes, `--escuro`/`--claro` sem paleta também o prendiam).
- **O véu dos menus segue o modo.** O GNOME Shell tem estilo claro (texto escuro) desde antes do 46, então o véu escuro dos menus vira claro no modo claro; com paleta, o véu é o fundo dela. Pelo mesmo motivo da decisão anterior, ele não acompanha uma troca de modo feita depois pelo GNOME.
- **Vidro fosco com véu de 10% do fundo da paleta**, para a visão geral, a captura de tela e o fundo do terminal puxarem para a mesma cor. Sem paleta ele continua sem cor.
- **O wallpaper é copiado para `~/.local/share/backgrounds/`** em vez de apontar para `wlppr/`: o repositório pode mudar de lugar ou ser apagado.
- **O prompt segue o formato do Ubuntu** (`usuário@máquina:pasta$`), sem ícones, então não depende de uma Nerd Font.
- **O prompt é feito só pelo Bash, sem o Starship (2026-11-30).** O formato cabe num PS1 com as cores da paleta. O branch é lido do `.git/HEAD` pelo próprio Bash, sem rodar o `git` dentro de um repositório que pode ser de terceiros, e o nome passa por uma limpeza antes de ir para a tela. Sai um pacote do universe e um `eval` que rodava a cada prompt. Detalhes em [seguranca.md](seguranca.md#starship).

## Comportamento

- **O Bash continua sendo o shell padrão (2026-11-28).** Até então o script trocava o shell de login para o zsh, com autosuggestions e syntax highlighting. Agora ele só aplica o visual ao Bash: completions coloridas e, com paleta, o prompt nas cores dela (com o Starship até 2026-11-30; depois, só com o Bash), com o título da janela como no Ubuntu. Realce de sintaxe e autosugestões no Bash exigiriam o ble.sh, que está fora do APT oficial (não foi encontrado na verificação de 2026-11-28). Quem rodou a versão antiga volta ao shell do primeiro backup, a menos que o zsh já fosse o shell antes do script.
- **Super+V abre as notificações de novo (2026-11-30)**, como no GNOME padrão; até então abria o histórico do Clipboard Indicator, que saiu (ver Extensões). Super+M também abre as notificações.
- **Alt+Tab e a dock mostram só a área de trabalho atual**, para cada área funcionar como um contexto separado.
- **Rolar o mouse sobre a dock troca de área (2026-11-29)**, com `scroll-action 'switch-workspace'`. O schema da Ubuntu Dock também tem a chave booleana `scroll-switch-workspace` ("Switch workspace by scrolling over the dock"), mas o código da versão do Ubuntu 26.04 (branch `ubuntu-dock-resolute`, v105) não a lê; quem liga a rolagem na dock inteira é o `scroll-action`. Ele aceita uma ação só, então rolar sobre um ícone deixa de poder alternar as janelas do app (`cycle-windows`); o padrão era `do-nothing`, e nada se perde. Combina com a dock isolada por área: ao rolar, ela mostra os apps de cada área.
- **`icon-size-fixed false`, para a rolagem funcionar sobre os ícones (2026-11-29).** A troca de área fica ligada na caixa externa da dock (`dashtodockBox`), mas os ícones ficam numa lista rolável dentro dela. Com `icon-size-fixed true` (o que o script gravava antes), essa lista usa a rolagem para deslizar os ícones e não a repassa (`EVENT_STOP` em `dash.js`), então a troca só funcionava no espaço vazio ao lado dos ícones, que só existe no modo estendido. Com `false`, a lista repassa a rolagem. O preço: com mais apps do que cabem na largura da tela, os ícones diminuem em vez de virar uma lista que rola, o que numa dock embaixo pede umas 30 apps.
- **A luz noturna usa 3500 K** em vez dos 2700 K do GNOME, que deixam a tela bem alaranjada, e a localização com precisão de cidade, que basta para o pôr do sol.

## Segurança e robustez

- **Nunca rodar como root**, e o `sudo` só onde é necessário.
- **PATH fixo nos dois scripts (2026-11-30):** `/usr/sbin:/usr/bin:/sbin:/bin`. Um executável de mesmo nome em `~/.local/bin` não intercepta o `sudo`, que recebe a senha. Nada que o script chama mora fora dessas pastas.
- **`chsh` só com um shell de `/etc/shells` (2026-11-30).** O caminho vem de um arquivo da pasta pessoal (`login-shell` do backup) e vai para um `sudo chsh`, que como root aceitaria qualquer executável.
- **O backup fica fechado (`chmod 700`, e desde 2026-11-30 as pastas já nascem com `umask 077`)**, porque o dump completo do dconf pode ter histórico e dados pessoais.
- **A extração das extensões é segura:** o SHA-256 do zip é conferido antes de abri-lo, o download tem limite de tamanho, caminhos que saiam da pasta (zip slip) são recusados, o `metadata.json` precisa ter o UUID esperado e a troca de pasta é atômica.
- **Um arquivo regravado mantém a permissão dele (2026-11-30).** Antes, o `install -m 0644` deixava um `~/.bashrc` 0600 legível por todos.
- **Pacotes com `--no-install-recommends`, e o `universe` só é habilitado se faltar uma fonte (2026-11-30)**, para o script instalar e mudar o mínimo.
- **Blocos gerenciados nos dotfiles**, para que o usuário continue dono do próprio `~/.bashrc`.
- **Os symlinks de dotfiles são seguidos** (`real_path`), então quem usa stow ou um repositório de dotfiles tem o arquivo real editado e o link continua intacto.
