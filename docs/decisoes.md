# Decisões de projeto

O porquê de cada escolha, para que uma melhoria futura não desfaça uma delas sem querer. Quando tomar uma decisão nova e não óbvia, acrescente uma entrada aqui.

## Plataforma

- **Ubuntu 26.04 + GNOME 50, só Wayland.** No GNOME 50 não existe sessão X11, então não dá para reiniciar o Shell (Alt+F2 r). Extensões novas só carregam depois de logout/login, e o resumo diz isso.
- **Cor de destaque nativa, sem tema de terceiros.** O `accent-color` existe desde o GNOME 47. Para os apps GTK3 e os ícones, o script usa a variante Yaru correspondente (`teal` → `Yaru-prussiangreen-dark`), exatamente como o app Configurações faz.
- **As extensões do Ubuntu não são reinstaladas.** Dock e Tiling Assistant vêm em `gnome-shell-ubuntu-extensions` e são ligados pelo modo de sessão. Para desligar uma delas, usa-se `disabled-extensions`.
- **Só repositórios oficiais.** Pacotes vêm do APT do Ubuntu (main + universe) e extensões do extensions.gnome.org.

## Extensões

- **Download direto da API do extensions.gnome.org, sem o `gext`.** O `gext` tenta reiniciar o Shell (o que não tem efeito no GNOME 50) e puxa dependências do PyPI.
- **O app Extensões (`gnome-shell-extension-prefs`) é instalado** porque é ele que faz o Shell atualizar as extensões sozinho. Por isso o script não baixa de novo o que já está instalado.
- **O Tiling Shell foi aposentado** e o Tiling Assistant do próprio Ubuntu voltou a ser usado para encaixar janelas.
- **A "dock que aparece ao trocar de área" é uma extensão local** gerada pelo script, porque a Ubuntu Dock não tem essa opção. Ela usa o mesmo mecanismo (`requiresVisibility`) que a dock usa para apps urgentes.

## Visual

- **Fontes Inter e Hack no lugar de SF Pro e SF Mono.** A licença das fontes da Apple só permite usá-las em sistemas Apple. A Inter é a alternativa aberta mais próxima da SF Pro. A Hack tem a mesma base (Bitstream Vera/DejaVu) da Menlo, a fonte de terminal do Mac antes da SF Mono.
- **Liquid Glass claro na barra e na dock; nos menus, um véu na cor do fundo do Shell.** No modo escuro o texto dos menus e notificações é branco e, sobre janelas claras, precisa de um véu escuro para continuar legível, como no material escuro do macOS/iOS. No modo claro o texto é escuro e o véu é claro (ver "O véu dos menus segue o modo", abaixo).
- **Blur dinâmico na barra e na dock.** O blur estático só desfoca o papel de parede e vira um bloco opaco quando passa sobre uma janela.
- **O blur do terminal vem do Blur my Shell.** O `background-blur` do Ghostty só funciona no KDE e no macOS.
- **Paletas tiradas dos wallpapers (2026-11-28).** A identidade visual deixou de ser um ciano fixo. Cada wallpaper de `wlppr/` (ou par escuro/claro, ver a `neutro` abaixo) dá uma paleta de cinco papéis (fundo, superfície, primária, secundária, acento), extraída por `tools/extrair-paletas.py` com k-means em OKLab. Detalhes que não são óbvios:
  - o peso de cada cor é a **raiz** da frequência, para o fundo liso (mais da metade dos pixels) não engolir as cores pequenas e vivas;
  - a primária e a secundária são o tom **mais saturado** da maior e da segunda maior família de matiz (com pelo menos 2% da imagem), e não o mais frequente, que costuma ser a sombra do degradê;
  - o acento é o tom claro (L ≥ 0,6) mais vivo que se afasta das outras duas na matiz; os tons médios viravam cores barrentas no texto. Com k = 16 a escolha fica estável entre amostragens de 360 a 640 px; com k = 12 o acento do `vermelho` oscilava;
  - o nome vem da matiz da primária. Por isso nenhuma paleta se chama `roxo`: o violeta só aparece como secundária. Uma imagem sem cor se chama `neutro`;
  - o script recebe as cores prontas e não depende de Pillow nem de numpy.
- **Contraste mínimo: 4,5:1 para texto e 3:1 para o prompt em negrito**, sobre o fundo do terminal. A cor que não passa é clareada (no modo claro, escurecida) em OKLCH mantendo a matiz. Quatro cores do prompt escuro ficam perto de 3:1 (o `$` da `azul` e as secundárias de `amarelo`, `ciano` e `verde`), e cinco do prompt claro também (os `$` de `amarelo`, `ciano` e `verde` e as secundárias de `azul` e `vermelho`); subir para 4,5:1 foi avaliado e recusado para manter as cores das paletas aprovadas.
- **Cores ANSI derivadas da paleta.** A primária, a secundária e o acento ocupam a cor ANSI cuja faixa de matiz contém a deles; as demais ficam com os tons da antiga paleta ciano. Vermelho (10°–40° em OKLCH) e verde (130°–170°) têm faixas estreitas para continuarem lembrando erro e sucesso. No modo claro, "brilhante" é o tom mais escuro (mais contraste), e o branco (7 e 15) fica fora da regra de contraste, como o preto (0) no modo escuro.
- **Destaque do GNOME pela matiz da primária** da variante escura, comparada com as cores de destaque do libadwaita (`slate` se a primária for quase cinza). A mesma primária escura dá o tom do vidro nos dois modos: a do modo claro, escurecida para o contraste, ficaria apagada no vidro. A exceção é a `neutro` (abaixo).
- **Paleta `neutro`: um par de wallpapers, um para cada modo (2026-11-30).** `wallpaper_ubuntu_8k_neutro_escuro.png` e `…_claro.png` são o mesmo desenho, em preto e em branco. Viraram **uma paleta só**, e não `preto` e `branco`: com duas, `--paleta preto --claro` daria terminal claro sobre papel de parede preto, e a paleta passaria a disputar o modo com `--escuro`/`--claro`. Detalhes:
  - o script grava o claro em `picture-uri` e o escuro em `picture-uri-dark`, e quem escolhe entre eles é o GNOME. O papel de parede acompanha a troca de modo, até pelas Configurações rápidas, e a regra "papel de parede só com `--paleta`" continua valendo, porque o script não o toca de novo. O terminal, o prompt e o vidro continuam presos ao modo da última execução (ver "Modo escuro e claro por parâmetro");
  - o extrator junta qualquer par `NOME_escuro` + `NOME_claro`. A variante escura sai da imagem escura, e o fundo da clara, da imagem clara. Um wallpaper colorido com versão clara entraria do mesmo jeito;
  - uma imagem é "sem cor" quando menos de 1% dos pixels tem croma de 0,03 ou mais (a marca d'água vermelha no canto não chega a isso). Antes dessa regra, o extrator inventava uma primária a partir da matiz do fundo, que no cinza é ruído: a imagem clara virava uma paleta `vermelho` salmão, a escura uma `amarelo`, e os nomes colidiam com os das paletas que já existiam;
  - os papéis vêm da luminosidade, em cinza puro (croma 0). As cores ANSI 1–6 ficam com os tons de referência, e não em cinza: `git diff`, `ls` e as mensagens de erro perderiam o sentido. A escolha foi prompt em cinza e ANSI colorido, entre três opções (as outras eram ANSI dessaturado e tudo cinza);
  - destaque `slate`: o GNOME não tem um cinza puro, e o `slate` é o que o extrator já escolhe para uma primária sem matiz. Nos apps GTK3 e nos ícones ele vira o Yaru-sage, um pouco esverdeado, como no app Configurações. Não mexer no destaque deixaria o da paleta anterior (um vermelho num desktop cinza), e o laranja do Ubuntu seria a única cor que não sai do wallpaper;
  - o vidro tem um tom por modo, grafite (`#2e2e2e`) no escuro e branco no claro, no lugar da primária escura nos dois. A primária da `neutro` é quase branca, e o vidro ficaria leitoso mesmo no modo escuro.
- **Sem paleta, o script não mexe em cores nem no papel de parede (2026-11-28).** Antes ele aplicava sempre o ciano, o `teal` e o modo escuro. Agora, sem paleta, destaque, tema GTK, tema do terminal e prompt ficam como estão; o Starship nem é configurado e o Bash fica com o prompt do Ubuntu. O ciano feito à mão foi removido: só existem as paletas dos wallpapers.
- **A paleta fica lembrada (2026-11-29).** Até então, rodar sem `--paleta` depois de uma execução com paleta (para mudar só a dock, por exemplo) deixava o sistema misturado: o destaque, o papel de parede e a paleta do Ptyxis ficavam, mas o tema do Ghostty, o tom do vidro e o Starship sumiam, porque esses arquivos são regenerados a cada execução. Agora a última paleta fica em `~/.config/setup-ubuntu/paleta` e:
  - sem `--paleta`, ela continua só no que o script regenera (terminal, prompt e vidro). O destaque, o tema GTK e o papel de parede são configurações do sistema e só um `--paleta` explícito os grava; assim, uma troca feita depois no app Configurações sobrevive a uma nova execução;
  - `--sem-paleta` esquece a paleta e tira as cores dela do terminal, do prompt e do vidro, sem precisar do `--restore` (que desfaria todo o resto);
  - o modo não é lembrado: vale o de `--escuro`/`--claro` ou o atual do sistema, como com `--paleta`. Por isso rodar de novo depois de trocar o modo no GNOME acerta o terminal, o prompt e o véu dos menus.
- **`PROMPT_*` no lugar de `CYAN*` (2026-11-29).** As variáveis das cores do prompt tinham o nome do ciano fixo de antes das paletas. Os nomes antigos continuam aceitos, com um aviso.
- **Modo escuro e claro por parâmetro (`--escuro`, `--claro`).** Cada paleta tem as duas variantes. Sem nenhum dos dois, o modo do sistema não muda e a paleta usa a variante do modo atual. O terminal e o prompt **ficam no modo do script**: o Starship tem cores fixas no arquivo e não acompanha uma troca feita pelo GNOME; deixar o terminal seguir o sistema faria o prompt descasar dele. Para trocar, roda-se o script de novo. Sem paleta não há esse motivo, e o Ptyxis não é preso a um modo (2026-11-29; antes, `--escuro`/`--claro` sem paleta também o prendiam).
- **O véu dos menus segue o modo.** O GNOME Shell tem estilo claro (texto escuro) desde antes do 46, então o véu escuro dos menus vira claro no modo claro; com paleta, o véu é o fundo dela. Pelo mesmo motivo da decisão anterior, ele não acompanha uma troca de modo feita depois pelo GNOME.
- **Vidro fosco com véu de 10% do fundo da paleta**, para a visão geral, a tela de bloqueio, a captura de tela e o fundo do terminal puxarem para a mesma cor. Sem paleta ele continua sem cor.
- **O wallpaper é copiado para `~/.local/share/backgrounds/`** em vez de apontar para `wlppr/`: o repositório pode mudar de lugar ou ser apagado.
- **O prompt segue o formato do Ubuntu** (`usuário@máquina:pasta$`), sem ícones, então não depende de uma Nerd Font.

## Comportamento

- **O Bash continua sendo o shell padrão (2026-11-28).** Até então o script trocava o shell de login para o zsh, com autosuggestions e syntax highlighting. Agora ele só aplica o visual ao Bash: completions coloridas e, com paleta, o prompt do Starship nas cores dela, com o título da janela como no Ubuntu. Realce de sintaxe e autosugestões no Bash exigiriam o ble.sh, que está fora do APT oficial (não foi encontrado na verificação de 2026-11-28). Quem rodou a versão antiga volta ao shell do primeiro backup, a menos que o zsh já fosse o shell antes do script.
- **Super+V abre o histórico da área de transferência**, como no Windows e no macOS com gerenciadores de clipboard. As notificações continuam em Super+M.
- **Alt+Tab e a dock mostram só a área de trabalho atual**, para cada área funcionar como um contexto separado.
- **Rolar o mouse sobre a dock troca de área (2026-11-29)**, com `scroll-action 'switch-workspace'`. O schema da Ubuntu Dock também tem a chave booleana `scroll-switch-workspace` ("Switch workspace by scrolling over the dock"), mas o código da versão do Ubuntu 26.04 (branch `ubuntu-dock-resolute`, v105) não a lê; quem liga a rolagem na dock inteira é o `scroll-action`. Ele aceita uma ação só, então rolar sobre um ícone deixa de poder alternar as janelas do app (`cycle-windows`); o padrão era `do-nothing`, e nada se perde. Combina com a dock isolada por área: ao rolar, ela mostra os apps de cada área.
- **`icon-size-fixed false`, para a rolagem funcionar sobre os ícones (2026-11-29).** A troca de área fica ligada na caixa externa da dock (`dashtodockBox`), mas os ícones ficam numa lista rolável dentro dela. Com `icon-size-fixed true` (o que o script gravava antes), essa lista usa a rolagem para deslizar os ícones e não a repassa (`EVENT_STOP` em `dash.js`), então a troca só funcionava no espaço vazio ao lado dos ícones, que só existe no modo estendido. Com `false`, a lista repassa a rolagem. O preço: com mais apps do que cabem na largura da tela, os ícones diminuem em vez de virar uma lista que rola, o que numa dock embaixo pede umas 30 apps.
- **A luz noturna usa 3500 K** em vez dos 2700 K do GNOME, que deixam a tela bem alaranjada, e a localização com precisão de cidade, que basta para o pôr do sol.
- **O Ghostty ganha o atalho Ctrl+Shift+Insert para colar**, porque é a tecla que o Clipboard Indicator envia quando o foco está num terminal.

## Segurança e robustez

- **Nunca rodar como root**, e o `sudo` só onde é necessário.
- **O backup fica com `chmod 700`**, porque o dump completo do dconf pode ter histórico e dados pessoais.
- **A extração das extensões é segura:** caminhos que saiam da pasta (zip slip) são recusados, o `metadata.json` é obrigatório e a troca de pasta é atômica.
- **Blocos gerenciados nos dotfiles**, para que o usuário continue dono do próprio `~/.bashrc`.
- **Os symlinks de dotfiles são seguidos** (`real_path`), então quem usa stow ou um repositório de dotfiles tem o arquivo real editado e o link continua intacto.
