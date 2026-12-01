# Testes estáticos: sintaxe, shellcheck, ajuda e as regras de segurança que o código precisa manter
# (ver docs/seguranca.md). Não rodam nada além do --help.
# shellcheck shell=bash
# shellcheck disable=SC2016  # padrões com $ entre aspas simples são texto a procurar, não expansões

SCRIPTS=(setup-ubuntu.sh remover-dependencias.sh)

teste_sintaxe_bash() {
  local s
  for s in "${SCRIPTS[@]}" tests/lib.sh tests/executar.sh tests/*.sh; do
    bash -n "$RAIZ/$s" || falha "bash -n $s"
  done
}

teste_shellcheck() {
  requer "shellcheck" command -v shellcheck
  local s ruins=()
  for s in "${SCRIPTS[@]}" tests/*.sh; do   # todos, antes de falhar: uma rodada mostra tudo
    shellcheck -s bash -S style "$RAIZ/$s" || ruins+=("$s")
  done
  (( ${#ruins[@]} == 0 )) || falha "shellcheck encontrou problemas em: ${ruins[*]}"
}

teste_sintaxe_python_da_ferramenta() {
  python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' \
    "$RAIZ/tools/extrair-paletas.py" || falha "erro de sintaxe em tools/extrair-paletas.py"
}

teste_ajuda_sao_as_linhas_2_a_12() {
  local s saida
  for s in "${SCRIPTS[@]}"; do
    grep -qF "usage() { sed -n '2,12p' \"\$0\"" "$RAIZ/$s" || falha "$s: usage() devia imprimir as linhas 2–12"
    igual "#" "$(sed -n 13p "$RAIZ/$s")" "$s: a linha 13 devia ser um # fechando o texto da ajuda"
    saida=$("$RAIZ/$s" --help) || falha "$s --help saiu com erro"
    contem "$(head -n 1 <<<"$saida")" "$s —" "$s: a ajuda devia começar pelo nome do script"
    igual 11 "$(wc -l <<<"$saida")" "$s: a ajuda devia ter as 11 linhas de 2 a 12"
  done
}

teste_total_steps_bate_com_as_etapas() {
  local total chamadas
  total=$(sed -nE 's/^STEP=0 TOTAL_STEPS=([0-9]+).*/\1/p' "$RAIZ/setup-ubuntu.sh")
  chamadas=$(grep -cE '^[[:space:]]+step "' "$RAIZ/setup-ubuntu.sh")
  igual "$chamadas" "$total" "TOTAL_STEPS diferente do número de etapas (chamadas a step)"
}

teste_regra_path_fixo_logo_no_inicio() {
  local s linha_set linha_path
  for s in "${SCRIPTS[@]}"; do
    linha_set=$(grep -nxF 'set -Eeuo pipefail' "$RAIZ/$s" | head -n 1 | cut -d: -f1)
    linha_path=$(grep -nxF 'export PATH=/usr/sbin:/usr/bin:/sbin:/bin' "$RAIZ/$s" | head -n 1 | cut -d: -f1)
    [[ -n $linha_path ]] || falha "$s: sem o PATH fixo nas pastas do sistema"
    (( linha_path > linha_set && linha_path - linha_set <= 4 )) ||
      falha "$s: o PATH fixo devia vir logo depois do set -Eeuo pipefail, antes de qualquer comando"
  done
}

teste_regra_gsettings_so_pelos_utilitarios() {
  # gset/greset pulam chaves inexistentes; um gsettings set/reset direto quebraria noutra versão do GNOME
  local linhas
  linhas=$(grep -nE '\bgsettings\b.*[[:space:]](set|reset)[[:space:]]' "$RAIZ/setup-ubuntu.sh" | grep -vE '^[0-9]+:[[:space:]]*#') || true
  igual 2 "$(grep -c . <<<"$linhas")" "gsettings set/reset direto fora de gset/greset:\n$linhas"
  contem "$linhas" 'gsettings "${opts[@]}" set "$1" "$2" "$3"' "a gravação devia ficar só no gset"
  contem "$linhas" 'gsettings reset "$1" "$2"' "a volta ao padrão devia ficar só no greset"
}

teste_regra_chsh_so_depois_de_valid_shell() {
  # o caminho vem de um arquivo do HOME; como root, o chsh aceitaria qualquer executável
  local s n inicio
  for s in "${SCRIPTS[@]}"; do
    while IFS=: read -r n _; do
      [[ -n $n ]] || continue
      inicio=$((n > 6 ? n - 6 : 1))
      sed -n "${inicio},${n}p" "$RAIZ/$s" | grep -q 'valid_shell' ||
        falha "$s:$n: sudo chsh sem valid_shell logo antes"
    done < <(grep -n 'sudo chsh' "$RAIZ/$s" || true)
  done
}

teste_regra_sem_ppa_curl_pipe_sh_nem_pip() {
  local s achados
  for s in "${SCRIPTS[@]}"; do
    achados=$(grep -nE 'ppa:|curl[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z)?sh\b|\bwget[[:space:]]|\bpip3?[[:space:]]+install|\bsnap[[:space:]]+install|\bflatpak[[:space:]]+install' "$RAIZ/$s") || true
    [[ -z $achados ]] || falha "$s instala de fora do APT oficial:\n$achados"
  done
}

teste_regra_python_sempre_isolado() {
  # -I: sem PYTHONPATH, sem o site do usuário e sem o diretório atual
  local achados
  achados=$(grep -nE '"\$(SETUP_)?PYTHON"' "$RAIZ/setup-ubuntu.sh" "$RAIZ/remover-dependencias.sh" | grep -vE '"\$(SETUP_)?PYTHON" -I ') || true
  [[ -z $achados ]] || falha "Python chamado sem -I:\n$achados"
}

teste_regra_extensao_da_loja_so_com_versao_e_hash_fixos() {
  novo_home; carregar
  [[ $EXT_BLUR_TAG =~ ^[0-9]+$ ]] || falha "EXT_BLUR_TAG devia ser um número: $EXT_BLUR_TAG"
  [[ $EXT_BLUR_VERSION =~ ^[0-9]+$ ]] || falha "EXT_BLUR_VERSION devia ser um número: $EXT_BLUR_VERSION"
  [[ $EXT_BLUR_SHA256 =~ ^[0-9a-f]{64}$ ]] || falha "EXT_BLUR_SHA256 devia ter 64 dígitos hexadecimais"
  # toda chamada passa UUID, version_tag e SHA-256; nunca a API "versão mais nova" (extension-info)
  local chamadas
  chamadas=$(grep -E 'ego_install "' "$RAIZ/setup-ubuntu.sh")
  [[ -n $chamadas ]] || falha "nenhuma chamada a ego_install"
  while IFS= read -r l; do
    [[ $l =~ ego_install\ \"\$[A-Z_]+\"\ \"\$[A-Z_]+_TAG\"\ \"\$[A-Z_]+_SHA256\" ]] || falha "ego_install sem versão e hash fixos: $l"
  done <<<"$chamadas"
  if grep -q 'extension-info' "$RAIZ/setup-ubuntu.sh"; then falha "o script consulta extension-info (a versão mais nova)"; fi
}

teste_regra_dependencias_retiradas_nao_voltam() {
  novo_home; carregar
  local p e
  for p in "${LEGACY_PACKAGES[@]}"; do
    [[ " ${PACKAGES[*]} " != *" $p "* ]] || falha "$p saiu por segurança e voltou para PACKAGES"
  done
  for e in "${LEGACY_EXTENSIONS[@]}"; do
    [[ " ${EXTENSIONS[*]} " != *" $e "* ]] || falha "$e saiu por segurança e voltou para EXTENSIONS"
  done
  # o app Extensões e o Extension Manager ligariam a atualização automática das extensões
  for p in gnome-shell-extension-prefs gnome-shell-extension-manager; do
    [[ " ${PACKAGES[*]} " != *" $p "* ]] || falha "$p faria o Shell atualizar as extensões sozinho"
  done
}

teste_regra_previa_das_paletas_sem_recursos_externos() {
  local achados
  achados=$(grep -nE 'https?://' "$RAIZ/tools/extrair-paletas.py") || true
  [[ -z $achados ]] || falha "a prévia das paletas carrega algo de fora:\n$achados"
}
