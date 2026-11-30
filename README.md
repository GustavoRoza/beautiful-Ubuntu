# beautiful-Ubuntu

Um script que deixa o **Ubuntu 26.04 LTS (GNOME 50, Wayland)** mais bonito e agradável de usar, numa execução só.

## O que ele faz

- **Paletas dos wallpapers:** com `--paleta`, as cores de um dos wallpapers de `wlppr/` viram o destaque do GNOME, o tema Yaru, o terminal, o prompt e o tom do vidro, e o próprio wallpaper vira o papel de parede. A paleta fica lembrada: rodar de novo sem `--paleta` a mantém, e `--sem-paleta` a tira. `--escuro` e `--claro` escolhem o modo.
- **Aparência:** fontes Inter (interface) e Hack (monoespaçada). Sem paleta, as cores do sistema ficam como estão.
- **Efeito de vidro:** "Liquid Glass" na barra de cima, na dock, nos menus e nas notificações; vidro fosco na visão geral, na tela de bloqueio e atrás do terminal (via Blur my Shell).
- **Dock:** embaixo, centralizada, com auto-ocultar inteligente, mostra só os apps da área de trabalho atual, troca de área com a rolagem do mouse e aparece por um instante quando você troca de área.
- **Uso diário:** Alt+Tab só da área atual, histórico da área de transferência em Super+V, luz noturna automática do pôr ao nascer do sol.
- **Terminal:** Ghostty (ou Ptyxis) translúcido; com `--paleta`, o tema dela e o prompt Starship no mesmo tom. O Bash de sempre, com completions coloridas.
- **Pode rodar de novo sem medo:** o script é idempotente, faz backup antes de mudar qualquer coisa e desfaz tudo com `--restore`.

## Uso

```bash
sudo apt install git                     # se o git ainda não estiver instalado
git clone https://github.com/GustavoRoza/beautiful-Ubuntu.git
cd beautiful-Ubuntu
./setup-ubuntu.sh --listar-paletas       # amarelo, azul, ciano, verde, vermelho
./setup-ubuntu.sh --paleta azul          # aplica tudo com a paleta azul
./setup-ubuntu.sh --paleta verde --claro # variante clara, sistema no modo claro
./setup-ubuntu.sh                        # tudo de novo, mantendo a última paleta (se houver)
./setup-ubuntu.sh --sem-paleta           # tira as cores do terminal, do prompt e do vidro
./setup-ubuntu.sh --restore              # volta ao estado de antes da primeira execução
```

Rode como usuário normal (não root), num terminal aberto dentro da sessão GNOME. O `sudo` só é pedido para instalar pacotes e, para quem usou uma versão antiga que trocava o shell para o zsh, para voltar ao Bash. Extensões novas só passam a valer depois de sair e entrar de novo na sessão.

Use o script de dentro do clone: ele pega os wallpapers das paletas na pasta `wlppr/`, ao lado dele. Para atualizar, rode `git pull` e o script de novo.

## Documentação

Os detalhes ficam em [`docs/`](docs/README.md): cada etapa, todas as opções, backup e restauração, a arquitetura do script, as decisões tomadas e o roadmap.
