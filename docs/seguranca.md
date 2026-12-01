# Segurança e dependências

Análise de 2026-11-30 das dependências do `setup-ubuntu.sh`, com o que foi removido, o que ficou e por quê. O objetivo é ter o mínimo de dependências externas e nenhuma que mude sozinha, sem passar por uma revisão.

## Resumo

| Dependência | Origem | Antes | Agora |
|---|---|---|---|
| Clipboard Indicator | extensions.gnome.org | instalada, sempre na versão mais nova | **removida** |
| `gnome-shell-extension-prefs` (app Extensões) | APT main | instalada para o Shell atualizar extensões sozinho | **removida** |
| Starship | APT universe | prompt com paleta | **removido**: o prompt é feito só pelo Bash |
| Ghostty | APT universe | terminal padrão (`TERMINAL_APP=auto`) | **removido**: o terminal é o Ptyxis (main) |
| Blur my Shell | extensions.gnome.org | sempre na versão mais nova, atualizada a cada 24 h | **fixado** na v78, conferido por SHA-256, fora da tela de bloqueio |
| `fonts-inter`, `fonts-hack` | APT universe | instaladas | instaladas (são dados, não código) |
| `python3-gi`, `dconf-cli`, `libglib2.0-bin` | APT main | instalados | instalados (base do sistema) |
| `dock-peek@setup-ubuntu` | gerada pelo script | local | local (código do próprio repositório) |

Eram até 10 dependências externas: 8 pacotes e 2 extensões sem versão fixa, que se atualizavam sozinhas. Agora são 5 pacotes do APT (3 deles já vêm na base do sistema) e 1 extensão com versão e hash fixos. Nada se atualiza sem passar pelo APT ou por uma troca de pin feita à mão.

Para quem já rodou uma versão anterior do script, o [`remover-dependencias.sh`](../remover-dependencias.sh) tira o que saiu (ver [abaixo](#computadores-que-rodaram-uma-versão-antiga)).

## Modelo de ameaça

O que pesa neste script:

1. **Código de terceiros dentro do compositor.** No Wayland, o `gnome-shell` é o compositor: é ele que isola um aplicativo do outro. Uma extensão é JavaScript carregado dentro desse processo, sem sandbox, com acesso a todo o teclado, à tela, à área de transferência e à injeção de entrada. Cada extensão de terceiros desfaz parte do isolamento do Wayland, por isso pesa mais que um pacote comum.
2. **Atualização sem revisão.** Uma dependência que se atualiza sozinha faz o computador rodar amanhã um código que ninguém leu hoje. A confiança fica toda no canal de distribuição e na conta de quem publica.
3. **Dados não confiáveis interpretados o tempo todo.** O terminal interpreta qualquer byte que um `cat` ou um `ssh` mostra. O prompt lê o `.git` de qualquer pasta em que você entra, inclusive de repositórios de terceiros.
4. **O `sudo`.** A senha digitada não pode ir parar num programa que não seja o do sistema.

## O que saiu e por quê

### Clipboard Indicator

- Fica dentro do compositor e lê **toda** a área de transferência, de qualquer aplicativo.
- Com o padrão `cache-only-favorites=false` (que o script não mudava), `registry.js` grava todo texto copiado em `~/.cache/clipboard-indicator@tudmotu.com/registry.txt`, **como JSON em texto puro**. O script configurava 50 itens.
- Não há exclusão de senhas: o código só olha o *content-purpose* da entrada para saber se o foco está num terminal, não para ignorar um campo de senha. Quem copiava senhas de um gerenciador deixava essas senhas no disco.
- Cria um teclado virtual (`keyboard.js`, `create_virtual_device`) para colar, ou seja, injeta teclas.
- Não existe no APT do Ubuntu 26.04.

O Super+V volta às notificações, como no GNOME padrão. Não há substituto: o GPaste está no universe (45.3), mas tem o mesmo perfil de privacidade e não teve a compatibilidade com o GNOME 50 conferida.

### `gnome-shell-extension-prefs` (app Extensões)

O pacote em si é do main e não é o problema. O problema é o efeito dele. No GNOME Shell, `updatesSupported` só é verdadeiro quando `org.gnome.Extensions.desktop` (este app) ou `com.mattjakeman.ExtensionManager.desktop` está instalado. Com um dos dois presente, o Shell:

- consulta `https://extensions.gnome.org/update-info/` ao iniciar a sessão e depois a cada 24 h (`UPDATE_CHECK_TIMEOUT`);
- baixa a versão nova de cada extensão do usuário para `~/.local/share/gnome-shell/extension-updates/`;
- aplica essa versão no próximo login (`_installExtensionUpdates`), sem perguntar nada.

Não há assinatura nem hash nesse caminho: a confiança fica no TLS do site e na revisão manual dos voluntários do extensions.gnome.org. O `ubuntu-desktop` e o `ubuntu-desktop-minimal` do 26.04 **não** instalam esse app, então era o script que ligava a atualização automática. Sem ele, ela fica desligada como no Ubuntu padrão.

> **`allow-extension-installation=false` não serve como trava.** A chave parece a solução óbvia, mas em `extensionSystem.js` ela também decide `includeUserDir`: desligada, o Shell deixa de **carregar** todas as extensões de `~/.local/share`, inclusive o Blur my Shell e a `dock-peek`.

Se o app Extensões ou o Extension Manager estiver instalado (por você ou por outro programa), o script avisa: o Shell vai trocar o Blur my Shell fixado pela versão mais nova no próximo login. Rodar o script de novo volta à versão fixada, mas o certo é remover o app.

### Starship

- É um binário em Rust, do universe (o compromisso de segurança da Canonical com o universe só existe no Ubuntu Pro). Rodava a cada prompt, por `eval "$(starship init bash)"`, e lia o `.git` de qualquer pasta.
- Já teve o [CVE-2024-41815](https://nvd.nist.gov/vuln/detail/CVE-2024-41815): injeção de comando no prompt do Bash, corrigida na 1.20. A 1.22.1 do 26.04 não é afetada, mas a classe de risco é essa.
- O formato do prompt (`usuário@máquina:pasta (branch)$`, sem ícones) cabe inteiro num PS1. Agora o bloco do `~/.bashrc` define o PS1 com as cores da paleta e uma função `__setup_ubuntu_branch` que:
  - lê o `.git/HEAD` com o `read` do Bash, sem rodar o `git` nem nada dentro do repositório (um `git status` no prompt pode executar um `core.fsmonitor` de um repositório hostil);
  - segue o arquivo `.git` de worktrees e submódulos (`gitdir: …`);
  - lê no máximo 4096 bytes do `.git` e 256 do `HEAD`, com `head -c`, e só arquivos regulares (um FIFO não trava o prompt). O `read -n` do Bash não serviria: ele não conta bytes nulos, e um `HEAD` esparso de gigabytes (que não ocupa disco) seria lido inteiro a cada prompt. Os testes conferem isso com um arquivo de 64 GB;
  - tira do nome do branch tudo que não é imprimível (ESC, BEL, `\001`/`\002` do readline, bytes inválidos), corta em 64 caracteres e guarda o resultado numa variável;
  - deixa o PS1 só referenciar a variável (`${__setup_ubuntu_git}`): o conteúdo dela não passa de novo pela expansão do prompt, então um branch chamado `$(comando)` aparece como texto e não roda. É o oposto do erro do CVE acima.

### Ghostty

- Um terminal interpreta bytes não confiáveis o tempo todo. O Ghostty já teve o [CVE-2024-56803](https://nvd.nist.gov/vuln/detail/CVE-2024-56803): por meio do título da janela, um arquivo malicioso conseguia executar comandos ([relato](https://dgl.cx/2024/12/ghostty-terminal-title)). Foi corrigido na 1.0.1.
- Está no universe e era instalado por padrão. O Ptyxis está no main, já vem instalado, é o terminal padrão do Ubuntu 26.04 e cobre o que o script usa (paleta, opacidade, blur por trás).
- O único ajuste exclusivo do Ghostty (`ctrl+shift+insert` para colar) existia só por causa do Clipboard Indicator.

`TERMINAL_APP` e `CLIPBOARD_KEY` deixaram de existir. Se vierem no ambiente, o script avisa e as ignora.

## O Blur my Shell fixado

É o visual central do projeto, então ficou, mas sob controle:

- **Versão fixa.** O script não pergunta mais ao extensions.gnome.org qual é a versão mais nova. Ele baixa direto o `version_tag` fixado (`EXT_BLUR_TAG=78246`, a v78) e confere o **SHA-256 do zip antes de abri-lo** (`EXT_BLUR_SHA256`). Um hash diferente recusa a instalação e mantém o que já estava lá. O download é limitado a 8 MB; a extração ainda recusa caminhos que saiam da pasta (zip slip) e um `metadata.json` com outro UUID.
- **Os bytes são estáveis.** O link do `version_tag` redireciona para um arquivo estático (`/extension-data/blur-my-shellaunetx.v78.shell-extension.zip`). Três downloads, por dois caminhos diferentes, deram o mesmo hash.
- **Fora da tela de bloqueio.** A extensão declara `"session-modes": ["unlock-dialog", "user"]`, e no modo `unlock-dialog` troca funções do `UnlockDialog` do Shell (está no comentário do `extension.js`). O script tira o `unlock-dialog` do `metadata.json` instalado, e o Shell passa a desligar a extensão ao bloquear a sessão. O componente `lockscreen` fica desligado. O GNOME já desfoca o papel de parede na tela de bloqueio sozinho, então quase nada se perde no visual.
- **Marca da instalação.** A pasta da extensão recebe um `.setup-ubuntu-sha256` com o hash conferido. Se a marca não bate (instalação antiga, atualização feita pelo Shell, troca à mão), o script reinstala a versão fixada.
- **Atualização pendente descartada.** Se o Shell deixou uma versão nova em `extension-updates/blur-my-shell@aunetx`, o script a apaga antes que seja aplicada no próximo login.
- **O que tem na v78.** Uma varredura no código (17.855 linhas de JS) não encontrou subprocessos, rede (só links na tela de preferências) nem injeção de entrada. Não foi uma auditoria linha a linha.

Como o Ubuntu 26.04 é LTS e fica no GNOME 50, um pin dura o ciclo inteiro. A v78 declara suporte do GNOME 46 ao 51.

### Como atualizar a versão fixada

Atualizar passa a ser uma decisão sua. Faça isto fora do repositório, numa pasta vazia, sem executar nada do que foi baixado:

```bash
# 1. a versão mais nova para o GNOME 50 e o version_tag dela
curl -s 'https://extensions.gnome.org/extension-info/?uuid=blur-my-shell@aunetx&shell_version=50' \
  | python3 -I -c 'import json,sys; d=json.load(sys.stdin); print(d["version"], d["version_tag"])'

# 2. baixar a fixada e a nova, e comparar
d=$(mktemp -d); cd "$d"
for t in 78246 NOVO_TAG; do
  curl -fsSL -o "$t.zip" "https://extensions.gnome.org/download-extension/blur-my-shell@aunetx.shell-extension.zip?version_tag=$t"
  mkdir "$t" && unzip -q "$t.zip" -d "$t"
done
sha256sum ./*.zip
diff -ru 78246 NOVO_TAG | less

# 3. no diff, procure o que muda o perfil de risco
grep -rnE 'Subprocess|spawn_|Soup\.|create_virtual_device|St\.Clipboard|unlock-dialog|eval\(|new Function' NOVO_TAG
```

Se estiver tudo certo, troque **juntos** `EXT_BLUR_VERSION`, `EXT_BLUR_TAG` e `EXT_BLUR_SHA256` no topo do `setup-ubuntu.sh`, teste numa VM e registre a troca em [decisoes.md](decisoes.md).

## Outras proteções do script

- **PATH fixo** (`/usr/sbin:/usr/bin:/sbin:/bin`) nos dois scripts: um executável de mesmo nome em `~/.local/bin`, ou em outra pasta do PATH do usuário, não intercepta o `sudo` (que recebe a senha) nem os outros comandos.
- **`chsh` só com um shell de `/etc/shells`.** O shell que volta (do zsh antigo, ou no `--restore`) vem de um arquivo da pasta pessoal e vai para um `sudo chsh`. Como root, o `chsh` aceitaria qualquer executável. Agora um caminho fora de `/etc/shells` é recusado, com um aviso.
- **Backup fechado desde a criação.** As pastas do backup nascem com `umask 077`, sem o intervalo entre o `mkdir` e o `chmod 700` em que outro usuário poderia entrar. O dump do dconf tem histórico e dados pessoais.
- **Permissão dos dotfiles preservada.** Um `~/.bashrc` com 0600 continuava sendo regravado com 0644. Agora um arquivo que já existe mantém a permissão dele.
- **Pacotes sem os "recomendados"** (`--no-install-recommends`): entram só o que foi pedido e as dependências obrigatórias dele.
- **`universe` só quando precisa.** O componente só é habilitado se faltar uma das fontes, que são as únicas que vêm dele.
- **`SETUP_PYTHON` validado:** precisa ser o caminho absoluto de um executável. Os trechos em Python rodam com `-I` (sem `PYTHONPATH`, sem o site do usuário, sem o diretório atual).

## Computadores que rodaram uma versão antiga

O `setup-ubuntu.sh` não remove sozinho o que as versões antigas instalaram. Ele **avisa** no início (Clipboard Indicator, app Extensões, Starship, Ghostty) e aponta para o `remover-dependencias.sh`. A remoção envolve `sudo apt-get remove` e apagar um histórico que pode ter dados seus, por isso fica num script à parte, que mostra o plano e pede confirmação.

```bash
./remover-dependencias.sh --simular          # só mostra o que faria
./remover-dependencias.sh                    # mostra, pede confirmação e aplica
./remover-dependencias.sh --apagar-historico # apaga também o histórico da área de transferência, sem perguntar
./setup-ubuntu.sh --paleta azul              # depois: fixa o Blur my Shell e põe o prompt só com o Bash
```

O que ele faz, sempre restrito ao que **o script** instalou (pelos backups em `~/setup-ubuntu-backup`; o que já existia antes da primeira execução fica, com um aviso):

| Item | O que acontece |
|---|---|
| Clipboard Indicator | sai de `enabled-extensions`, a pasta é apagada e o dconf dela é zerado; o Super+V volta às notificações, se era assim antes do script |
| Histórico em `~/.cache/clipboard-indicator@tudmotu.com` | apagado só com uma confirmação à parte ou com `--apagar-historico`; no fim, a recomendação de trocar senhas copiadas (apagar um arquivo não garante que ele suma de um SSD) |
| `gnome-shell-extension-prefs`, `starship`, `ghostty` | `sudo apt-get remove` só dos que aparecem no `packages-installed.txt` de algum backup e não estavam no `packages-before.txt` do primeiro |
| `extension-updates/` | descarta as atualizações pendentes do Blur my Shell e do Clipboard Indicator (as de outras extensões ficam) |
| `starship.toml`, `ghostty/config.ghostty`, `ghostty/themes/setup-*`, `ubuntu-xdg-terminals.list` | só se a primeira linha ainda for do script: volta o arquivo de antes, se o backup tiver um, ou o arquivo é apagado |
| Ghostty na dock e no blur | se o Ghostty foi desinstalado, o Ptyxis entra no lugar dele nos favoritos e ele sai da lista de blur do Blur my Shell |

Antes de mudar qualquer coisa, ele salva o `/org/gnome/shell/` do dconf em `~/setup-ubuntu-backup/remocao-<data>/`. Essa pasta não tem `files.tsv`, então o `--restore` do `setup-ubuntu.sh` a ignora.

### Sem backups: remoção à mão

Sem `~/setup-ubuntu-backup`, o script não tem como saber o que foi instalado por ele e não faz nada. À mão, conferindo antes se cada item é mesmo seu:

```bash
gnome-extensions disable clipboard-indicator@tudmotu.com
rm -rf ~/.local/share/gnome-shell/extensions/clipboard-indicator@tudmotu.com
rm -rf ~/.cache/clipboard-indicator@tudmotu.com            # o histórico em texto puro
dconf reset -f /org/gnome/shell/extensions/clipboard-indicator/
gsettings reset org.gnome.shell.keybindings toggle-message-tray
sudo apt remove gnome-shell-extension-prefs starship ghostty
rm -f ~/.config/starship.toml ~/.config/ubuntu-xdg-terminals.list ~/.config/ghostty/themes/setup-*
```

## Riscos que continuam

- **O Blur my Shell ainda é código de terceiros no compositor.** A versão está fixada e fora da tela de bloqueio, mas o código não foi revisado linha a linha. A alternativa sem esse risco é remover a extensão e ficar sem o vidro.
- **Versão fixa também significa não receber correções.** Uma falha descoberta na v78 só sai quando você atualizar o pin.
- **A pasta de extensões é sua.** Qualquer programa rodando com o seu usuário pode alterar `~/.local/share/gnome-shell/extensions` ou instalar outra extensão. Isso vale para o GNOME em geral, não só para este script.
- **Se o extensions.gnome.org tirar o `version_tag` do ar**, a instalação falha com um aviso. Não há reserva por projeto: baixar outra versão sem conferir seria justamente o que o pin evita.
- **Com o app Extensões ou o Extension Manager instalados**, a atualização automática volta. O script avisa, e rodá-lo de novo reinstala a versão fixada.
- **O terminal continua interpretando dados não confiáveis.** O Ptyxis usa o VTE, que fica no main e tem suporte de segurança da Canonical.
- **O `universe` continua habilitado** por causa das fontes Inter e Hack. Fontes são dados lidos pelo FreeType e pelo HarfBuzz, que são do main.
- **A `dock-peek` usa partes internas da Ubuntu Dock** (`docking.js`, `requiresVisibility`). Uma atualização do pacote pela APT pode quebrá-la. É um risco de funcionamento, não de cadeia de suprimentos: o código é do repositório.

## Como foi verificado

- **Lógica de atualização do GNOME Shell:** lida no `extensionSystem.js` e no `extensionDownloader.js` extraídos do `libshell-14.so` (GNOME 46, na máquina de desenvolvimento) com `gresource extract`. O mesmo mecanismo existe desde o GNOME 40. Para conferir no 26.04: `gresource extract /usr/lib/gnome-shell/libshell-*.so /org/gnome/shell/ui/extensionSystem.js`.
- **Pacotes do 26.04 (resolute):** pela API do Launchpad: `starship` 1.22.1 (universe), `ghostty` 1.3.0~us1 (universe, já com atualização em -updates), `fonts-inter` 4.1 e `fonts-hack` 3.003 (universe), `ptyxis` 50.1 e `gnome-shell` 50.1 (main). Nem o Blur my Shell nem o Clipboard Indicator estão empacotados. No índice do main, o `ubuntu-desktop` e o `ubuntu-desktop-minimal` não dependem do app Extensões nem do Extension Manager.
- **Extensões:** baixadas só como dados, numa pasta isolada, para ler `metadata.json`, schemas e código: Blur my Shell v78 (`version_tag` 78246) e Clipboard Indicator v74.
- **Testes automáticos** ([testes.md](testes.md)): as regras desta página (PATH fixo, `chsh` só depois de `valid_shell`, Python com `-I`, extensão só com versão e hash fixos, as dependências retiradas fora das listas), o prompt contra repositórios hostis (`$(…)`, crases e sequências de escape no `HEAD`, FIFO, arquivos esparsos de 64 GB), o pin recusando hash errado, o script inteiro com `--restore` e o `remover-dependencias.sh` num computador que rodou a versão antiga. Rodam no GitHub a cada merge na `deploy`, num container do Ubuntu 26.04. Cada verificação foi conferida introduzindo o defeito que ela deve pegar: 32 defeitos, 32 detectados.
