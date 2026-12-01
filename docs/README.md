# Documentação do beautiful-Ubuntu

O repositório tem um script, [`setup-ubuntu.sh`](../setup-ubuntu.sh), que personaliza o Ubuntu 26.04 LTS (GNOME 50, Wayland) em 12 etapas, o [`remover-dependencias.sh`](../remover-dependencias.sh), que tira de um computador que rodou uma versão antiga o que saiu por segurança, e uma ferramenta de desenvolvimento, [`tools/extrair-paletas.py`](../tools/extrair-paletas.py), que tira dos wallpapers de `wlppr/` as paletas gravadas no script. Esta pasta explica o que os dois fazem e como evoluí-los.

## Índice

| Documento | Conteúdo |
|---|---|
| [etapas.md](etapas.md) | Cada uma das 12 etapas: chaves do gsettings, arquivos e pacotes que ela toca |
| [configuracao.md](configuracao.md) | Todas as variáveis de ambiente, com padrões e valores válidos |
| [extensoes.md](extensoes.md) | Extensões do GNOME: instalação, pipelines de vidro do Blur my Shell, a extensão local `dock-peek` |
| [backup-e-restauracao.md](backup-e-restauracao.md) | Formato do backup e como o `--restore` funciona |
| [arquitetura.md](arquitetura.md) | Estrutura interna, funções utilitárias, armadilhas e como adicionar uma etapa |
| [seguranca.md](seguranca.md) | Análise das dependências: o que saiu, o Blur my Shell em versão fixa, como atualizá-lo e o `remover-dependencias.sh` |
| [testes.md](testes.md) | Os testes automáticos: o que cada grupo confere, como rodar, o workflow do GitHub e como escrever um teste |
| [decisoes.md](decisoes.md) | Por que as coisas são como são (para não desfazer sem querer) |
| [roadmap.md](roadmap.md) | Ideias para deixar o Ubuntu mais bonito e dívidas técnicas conhecidas |

## Requisitos

- Um clone do repositório (`git clone`; num Ubuntu recém-instalado, antes `sudo apt install git`): o script já vem executável e usa os wallpapers de `wlppr/`, que ficam ao lado dele. Para atualizar, `git pull`.
- Ubuntu 26.04 LTS com GNOME 50 em sessão Wayland. Em outras versões o script avisa e tenta seguir mesmo assim.
- Rodar como usuário comum, num terminal dentro da sessão gráfica (precisa de `DBUS_SESSION_BUS_ADDRESS` e de `XDG_CURRENT_DESKTOP` contendo `GNOME`).
- `sudo` para instalar pacotes do APT oficial.
- Internet para baixar o Blur my Shell do extensions.gnome.org (numa versão fixa, conferida por SHA-256).

## Fluxo de execução

```
 1 preflight ─► 2 pacotes ─► 3 backup ─► 4 aparência ─► 5 luz noturna ─► 6 áreas de trabalho
 ─► 7 dock ─► 8 extensões ─► 9 config. das extensões ─► 10 terminal ─► 11 shell ─► 12 resumo
```

O backup (etapa 3) vem antes de qualquer mudança de configuração. A etapa 2 só instala pacotes, por isso pode vir antes dele.

Valem na hora: modo, destaque, papel de parede, fontes, luz noturna, dock, Alt+Tab, as configurações do terminal e o prompt (nos terminais abertos depois).
Pedem logout/login: extensões recém-instaladas (no Wayland o Shell não pode ser reiniciado) e, para quem usou uma versão antiga que trocava o shell para o zsh, a volta ao Bash.

## Modos de uso

```bash
./setup-ubuntu.sh                   # aplica tudo; mantém a última paleta no terminal, no prompt e no vidro
./setup-ubuntu.sh --paleta azul     # também as cores e o wallpaper da paleta azul
./setup-ubuntu.sh --sem-paleta      # esquece a paleta e tira as cores do terminal, do prompt e do vidro
./setup-ubuntu.sh --claro           # modo claro (vale com ou sem paleta)
./setup-ubuntu.sh --listar-paletas
./setup-ubuntu.sh --restore [DIR]   # restaura um backup (padrão: o primeiro já feito)
./setup-ubuntu.sh --help

./remover-dependencias.sh --simular  # quem rodou uma versão antiga: o que saiu por segurança e ainda está aqui
```

As paletas vêm de [`tools/extrair-paletas.py`](../tools/extrair-paletas.py), que precisa do Pillow (`python3-pil`). Depois de pôr um wallpaper novo em `wlppr/` (ou um par `NOME_escuro` + `NOME_claro`, que vira uma paleta só, com uma imagem para cada modo), rode `tools/extrair-paletas.py --previa previa.html` para conferir e `tools/extrair-paletas.py --atualizar` para gravar no script.
