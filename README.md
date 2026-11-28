# beautiful-Ubuntu

Um script que deixa o **Ubuntu 26.04 LTS (GNOME 50, Wayland)** mais bonito e agradável de usar, numa execução só.

## O que ele faz

- **Aparência:** modo escuro, cor de destaque nativa (`teal` por padrão) com o tema Yaru que combina com ela, fontes Inter (interface) e Hack (monoespaçada).
- **Efeito de vidro:** "Liquid Glass" na barra de cima, na dock, nos menus e nas notificações; vidro fosco na visão geral, na tela de bloqueio e atrás do terminal (via Blur my Shell).
- **Dock:** embaixo, centralizada, com auto-ocultar inteligente, mostra só os apps da área de trabalho atual e aparece por um instante quando você troca de área.
- **Uso diário:** Alt+Tab só da área atual, histórico da área de transferência em Super+V, luz noturna automática do pôr ao nascer do sol.
- **Terminal:** Ghostty (ou Ptyxis) translúcido com paleta ciano; Zsh com autosugestões, realce de sintaxe e prompt Starship.
- **Pode rodar de novo sem medo:** o script é idempotente, faz backup antes de mudar qualquer coisa e desfaz tudo com `--restore`.

## Uso

```bash
chmod +x setup-ubuntu.sh
./setup-ubuntu.sh                  # aplica tudo
./setup-ubuntu.sh --restore        # volta ao estado de antes da primeira execução
ACCENT=purple ./setup-ubuntu.sh    # opções por variável de ambiente
```

Rode como usuário normal (não root), num terminal aberto dentro da sessão GNOME. O `sudo` só é pedido para instalar pacotes e trocar o shell de login. Extensões novas e o Zsh como shell padrão só passam a valer depois de sair e entrar de novo na sessão.

## Documentação

Os detalhes ficam em [`docs/`](docs/README.md): cada etapa, todas as opções, backup e restauração, a arquitetura do script, as decisões tomadas e o roadmap.
