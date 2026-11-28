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
- **Liquid Glass claro na barra e na dock, escuro nos menus.** Sobre janelas claras, o texto branco dos menus e notificações precisa de um véu escuro para continuar legível, como no material escuro do macOS/iOS.
- **Blur dinâmico na barra e na dock.** O blur estático só desfoca o papel de parede e vira um bloco opaco quando passa sobre uma janela.
- **O blur do terminal vem do Blur my Shell.** O `background-blur` do Ghostty só funciona no KDE e no macOS.
- **Paleta ciano com contraste ≈ 14:1** entre texto e fundo no terminal.
- **O prompt segue o formato do Ubuntu** (`usuário@máquina:pasta$`), sem ícones, então não depende de uma Nerd Font.

## Comportamento

- **O Bash continua sendo o shell padrão (2026-11-28).** Até então o script trocava o shell de login para o zsh, com autosuggestions e syntax highlighting. Agora ele só aplica o visual ao Bash: prompt Starship em ciano, completions coloridas e título da janela como no Ubuntu. Realce de sintaxe e autosugestões no Bash exigiriam o ble.sh, que está fora do APT oficial (não foi encontrado na verificação de 2026-11-28). Quem rodou a versão antiga volta ao shell do primeiro backup, a menos que o zsh já fosse o shell antes do script.

- **Super+V abre o histórico da área de transferência**, como no Windows e no macOS com gerenciadores de clipboard. As notificações continuam em Super+M.
- **Alt+Tab e a dock mostram só a área de trabalho atual**, para cada área funcionar como um contexto separado.
- **A luz noturna usa 3500 K** em vez dos 2700 K do GNOME, que deixam a tela bem alaranjada, e a localização com precisão de cidade, que basta para o pôr do sol.
- **O Ghostty ganha o atalho Ctrl+Shift+Insert para colar**, porque é a tecla que o Clipboard Indicator envia quando o foco está num terminal.

## Segurança e robustez

- **Nunca rodar como root**, e o `sudo` só onde é necessário.
- **O backup fica com `chmod 700`**, porque o dump completo do dconf pode ter histórico e dados pessoais.
- **A extração das extensões é segura:** caminhos que saiam da pasta (zip slip) são recusados, o `metadata.json` é obrigatório e a troca de pasta é atômica.
- **Blocos gerenciados nos dotfiles**, para que o usuário continue dono do próprio `~/.bashrc`.
- **Os symlinks de dotfiles são seguidos** (`real_path`), então quem usa stow ou um repositório de dotfiles tem o arquivo real editado e o link continua intacto.
