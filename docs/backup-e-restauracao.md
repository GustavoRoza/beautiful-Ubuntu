# Backup e restauração

## Estrutura do backup

Cada execução cria uma pasta nova. Nada é apagado automaticamente.

```
~/setup-ubuntu-backup/                 chmod 700, criado com umask 077 (o dump do dconf tem histórico e afins)
├── original -> 20261128-153000        symlink para o PRIMEIRO backup já feito
└── 20261128-153000/
    ├── LEIA-ME.txt                    como restaurar
    ├── backup-dconf-<ts>.ini          dump completo do dconf (/), para recuperação manual
    ├── dconf/
    │   ├── index.tsv                  caminho do dconf → arquivo
    │   └── 1.ini … 9.ini              dump de cada caminho em DCONF_PATHS
    ├── files.tsv                      estado de cada arquivo antes da 1ª mudança
    ├── files/<caminho absoluto>       cópia dos arquivos que já existiam
    ├── login-shell                    shell de login de antes
    ├── extensions-before.txt          extensões que já estavam em ~/.local/share/gnome-shell/extensions
    ├── packages-before.txt            pacotes da lista que já estavam instalados
    └── packages-installed.txt         pacotes que esta execução instalou
```

### Caminhos do dconf salvos (`DCONF_PATHS`)

```
/org/gnome/desktop/interface/          /org/gnome/settings-daemon/plugins/color/
/org/gnome/desktop/wm/preferences/     /org/gnome/system/location/
/org/gnome/desktop/peripherals/touchpad/  /org/gnome/shell/   (inclui extensões, dock, atalhos)
/org/gnome/mutter/                     /org/gnome/Ptyxis/
/org/gnome/desktop/background/         (papel de parede da paleta)
```

> **Regra:** qualquer chave nova que o script passe a gravar precisa estar debaixo de um desses caminhos. Se não estiver, acrescente o caminho em `DCONF_PATHS`, senão o `--restore` não desfaz a mudança.

### `files.tsv`

Uma linha por arquivo, `ESTADO<TAB>CAMINHO<TAB>EXTRA`, gravada por `track_file` na primeira vez que a execução vai alterar aquele arquivo:

| Estado | Significado | Na restauração |
|---|---|---|
| `saved` | o arquivo existia e foi copiado para `files/` | volta a cópia |
| `absent` | o arquivo não existia | é apagado |
| `block` | dotfile com bloco gerenciado; `EXTRA` = `1` se o arquivo existia antes, `0` se não | o bloco sai; se o arquivo não existia e ficou vazio, é apagado |

Arquivos que já estão iguais ao que o script geraria não são tocados e por isso não entram no `files.tsv`.

## `--restore [DIR]`

Sem argumento, usa `~/setup-ubuntu-backup/original`, ou seja, o estado de antes da primeira execução.

1. **Cadeia de backups:** pega o backup escolhido e todos os posteriores, em ordem. Para cada caminho do dconf e cada arquivo, vale o **primeiro** backup da cadeia que o registrou. Assim, algo que só foi tocado numa execução posterior (um caminho do dconf novo no script, o arquivo de outro terminal) volta ao estado de antes desse primeiro toque.
2. **dconf:** para cada caminho, `dconf reset -f` e depois `dconf load` do dump salvo.
3. **Arquivos:** aplica `files.tsv` como na tabela acima.
4. **Extensões:** apaga as do script (`EXTENSIONS`, `RETIRED_EXTENSIONS`, `LEGACY_EXTENSIONS`, `dock-peek`) que não estavam em `extensions-before.txt`.
5. **Shell de login:** volta ao anterior com `sudo chsh`, se mudou e se o shell do backup estiver em `/etc/shells` (senão, avisa e não muda).
6. **Pacotes:** **não** são removidos. O script só imprime o `sudo apt remove …` dos que ele instalou (inclusive os que versões anteriores instalavam, como `starship`, `ghostty` e `gnome-shell-extension-prefs`), deixando de fora `python3-gi`, `dconf-cli` e `libglib2.0-bin`, que fazem parte da base do sistema.

No fim, peça logout/login para o Shell recarregar as extensões.

O wallpaper copiado para `~/.local/share/backgrounds/` (os dois, na `neutro`) entra no `files.tsv` como qualquer arquivo gerado, então o `--restore` o apaga. O mesmo vale para a paleta lembrada (`~/.config/setup-ubuntu/paleta`): depois de restaurar o backup original, a próxima execução sem `--paleta` roda sem cores. Backups feitos antes de `/org/gnome/desktop/background/` entrar em `DCONF_PATHS` não têm essa seção; a cadeia de backups resolve isso, porque o primeiro backup posterior que a registrou guarda o papel de parede de antes da primeira mudança.

## Pastas `remocao-<data-hora>`

O [`remover-dependencias.sh`](../remover-dependencias.sh) salva em `~/setup-ubuntu-backup/remocao-<data-hora>/` o `/org/gnome/shell/` do dconf antes de mudar qualquer coisa (`shell.ini`, com um `LEIA-ME.txt`). Essas pastas não têm `files.tsv`, então o `--restore` as ignora. Ver [seguranca.md](seguranca.md#computadores-que-rodaram-uma-versão-antiga).

## Limitações conhecidas

- O restore troca **seções inteiras** do dconf. Uma mudança feita à mão depois do script num desses caminhos (por exemplo, um app novo fixado na dock, que fica em `/org/gnome/shell/`) também é desfeita.
- A ativação do componente `universe` do APT não é desfeita.
- Os backups se acumulam a cada execução e não há limpeza automática.
