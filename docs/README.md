# Documentação do beautiful-Ubuntu

O repositório tem um único script, [`setup-ubuntu.sh`](../setup-ubuntu.sh), que personaliza o Ubuntu 26.04 LTS (GNOME 50, Wayland) em 12 etapas. Esta pasta explica o que ele faz e como evoluí-lo.

## Índice

| Documento | Conteúdo |
|---|---|
| [etapas.md](etapas.md) | Cada uma das 12 etapas: chaves do gsettings, arquivos e pacotes que ela toca |
| [configuracao.md](configuracao.md) | Todas as variáveis de ambiente, com padrões e valores válidos |
| [extensoes.md](extensoes.md) | Extensões do GNOME: instalação, pipelines de vidro do Blur my Shell, a extensão local `dock-peek` |
| [backup-e-restauracao.md](backup-e-restauracao.md) | Formato do backup e como o `--restore` funciona |
| [arquitetura.md](arquitetura.md) | Estrutura interna, funções utilitárias, armadilhas e como adicionar uma etapa |
| [decisoes.md](decisoes.md) | Por que as coisas são como são (para não desfazer sem querer) |
| [roadmap.md](roadmap.md) | Ideias para deixar o Ubuntu mais bonito e dívidas técnicas conhecidas |

## Requisitos

- Ubuntu 26.04 LTS com GNOME 50 em sessão Wayland. Em outras versões o script avisa e tenta seguir mesmo assim.
- Rodar como usuário comum, num terminal dentro da sessão gráfica (precisa de `DBUS_SESSION_BUS_ADDRESS` e de `XDG_CURRENT_DESKTOP` contendo `GNOME`).
- `sudo` para instalar pacotes do APT oficial e trocar o shell de login.
- Internet para baixar as extensões do extensions.gnome.org.

## Fluxo de execução

```
 1 preflight ─► 2 pacotes ─► 3 backup ─► 4 aparência ─► 5 luz noturna ─► 6 áreas de trabalho
 ─► 7 dock ─► 8 extensões ─► 9 config. das extensões ─► 10 terminal ─► 11 shell ─► 12 resumo
```

O backup (etapa 3) vem antes de qualquer mudança de configuração. A etapa 2 só instala pacotes, por isso pode vir antes dele.

Valem na hora: modo escuro, destaque, fontes, luz noturna, dock, Alt+Tab e as configurações do terminal.
Pedem logout/login: extensões recém-instaladas (no Wayland o Shell não pode ser reiniciado) e o Zsh como shell padrão.

## Modos de uso

```bash
./setup-ubuntu.sh                  # aplica tudo
./setup-ubuntu.sh --restore [DIR]  # restaura um backup (padrão: o primeiro já feito)
./setup-ubuntu.sh --help
```
