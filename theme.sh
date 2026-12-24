#!/usr/bin/env bash
# theme.sh — Exporta, aplica e publica no GitHub a configuração macOS do KDE Plasma.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$SCRIPT_DIR/dotfiles"
CORE_MANIFEST="$SCRIPT_DIR/manifest.core"
ASSETS_MANIFEST="$SCRIPT_DIR/manifest.assets"
CACHE_DIR="$SCRIPT_DIR/.cache"
PLACEHOLDER='@HOME@'

C_BLUE='\033[0;34m'; C_GREEN='\033[0;32m'; C_YELLOW='\033[0;33m'
C_RED='\033[0;31m'; C_RESET='\033[0m'

INCLUDE_ASSETS=0
DRY_RUN=0
ASSUME_YES=0
REPO=""
CREATE_REPO=""
PUBLIC_REPO=0
USE_SSH=0

log()  { printf '%b\n' "${C_BLUE}==>${C_RESET} $*"; }
ok()   { printf '%b\n' "${C_GREEN}  ok${C_RESET}  $*"; }
warn() { printf '%b\n' "${C_YELLOW}aviso${C_RESET} $*" >&2; }
die()  { printf '%b\n' "${C_RED}erro${C_RESET}  $*" >&2; exit 1; }

usage() {
  cat <<EOF
Uso: $(basename "$0") <comando> [opções]

Comandos:
  export     Copia os arquivos do \$HOME para dotfiles/ (normaliza o caminho do \$HOME)
  apply      Restaura dotfiles/ para o \$HOME (cria backup antes)
  status     Mostra diferenças entre o \$HOME e dotfiles/
  publish    Exporta, checa segredos e faz commit + push para o GitHub
  deps       Instala os temas base (WhiteSur) e fontes a partir do GitHub

Opções:
  --assets             Inclui também temas/ícones/fontes instalados (~340 MB)
  --repo owner/nome    Repositório GitHub de destino (ou env GITHUB_REPO)
  --create [nome]      Cria o repositório via 'gh' ou GITHUB_TOKEN (PAT)
  --public             Com --create, cria repositório público (padrão: privado)
  --ssh                Usa git@github.com: em vez de https://github.com/
  --dry-run            Não altera o \$HOME (apply)
  --yes                Não pede confirmação (publish/deps)
  -h, --help           Mostra esta ajuda

Exemplos:
  ./theme.sh export
  ./theme.sh status
  ./theme.sh apply --dry-run
  ./theme.sh publish --repo zephas/kde-macos-theme
  GITHUB_TOKEN="..." ./theme.sh publish --create kde-macos-theme --public
  ./theme.sh deps
EOF
}

# Substitui o caminho absoluto do $HOME por @HOME@ (ou o contrário) em texto puro.
normalize_file() {
  local file="$1" direction="$2"
  python3 - "$file" "$HOME" "$PLACEHOLDER" "$direction" <<'PY'
import sys
path, home, placeholder, direction = sys.argv[1:5]
try:
    with open(path, 'rb') as f:
        data = f.read()
except OSError:
    sys.exit(0)
if b'\x00' in data:
    sys.exit(0)
old, new = ((home.encode(), placeholder.encode()) if direction == 'normalize'
            else (placeholder.encode(), home.encode()))
if old != new and old in data:
    with open(path, 'wb') as f:
        f.write(data.replace(old, new))
PY
}

# Emite o conteúdo normalizado de um arquivo do $HOME (para comparação).
normalized_content() {
  python3 - "$1" "$HOME" "$PLACEHOLDER" <<'PY'
import sys
path, home, placeholder = sys.argv[1:4]
with open(path, 'rb') as f:
    data = f.read()
if b'\x00' not in data:
    data = data.replace(home.encode(), placeholder.encode())
sys.stdout.buffer.write(data)
PY
}

# Lista os arquivos do manifesto que existem no $HOME, um por linha.
list_files() {
  local manifests=("$CORE_MANIFEST")
  (( INCLUDE_ASSETS )) && manifests+=("$ASSETS_MANIFEST")

  local mf line rel
  for mf in "${manifests[@]}"; do
    [[ -f "$mf" ]] || die "manifesto não encontrado: $mf"
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%%#*}"
      line="${line#"${line%%[![:space:]]*}"}"
      line="${line%"${line##*[![:space:]]}"}"
      [[ -z "$line" ]] && continue
      case "$line" in
        /*|../*|*/../*|*"/../"*) die "caminho inválido no manifesto: $line" ;;
      esac
      if [[ -d "$HOME/$line" ]]; then
        find "$HOME/$line" -type f -printf '%P\n' | while IFS= read -r sub; do
          printf '%s/%s\n' "$line" "$sub"
        done
      elif [[ -f "$HOME/$line" ]]; then
        printf '%s\n' "$line"
      fi
    done < "$mf"
  done | LC_ALL=C sort -u
}

cmd_export() {
  log "Exportando configuração para $DOTFILES_DIR"
  local count=0 rel src dst
  while IFS= read -r rel; do
    [[ -z "$rel" ]] && continue
    src="$HOME/$rel"
    dst="$DOTFILES_DIR/$rel"
    [[ -f "$src" ]] || continue
    mkdir -p -- "$(dirname -- "$dst")"
    cp -a -- "$src" "$dst"
    normalize_file "$dst" normalize
    count=$((count + 1))
  done < <(list_files)
  ok "$count arquivo(s) exportado(s)"
}

cmd_apply() {
  local rel src dst count=0
  local -a files=()
  while IFS= read -r rel; do
    [[ -n "$rel" && -f "$DOTFILES_DIR/$rel" ]] && files+=("$rel")
  done < <(list_files)

  (( ${#files[@]} )) || die "nenhum arquivo em $DOTFILES_DIR para aplicar (rode 'export' antes)"

  local backup="$HOME/.local/share/kde-macos-theme-backups/$(date +%Y%m%d-%H%M%S)"
  if (( DRY_RUN )); then
    log "[dry-run] ${#files[@]} arquivo(s) seriam aplicados em $HOME"
    for rel in "${files[@]}"; do
      [[ -e "$HOME/$rel" ]] && printf '  substituir: %s\n' "$rel" || printf '  criar:      %s\n' "$rel"
    done
    return 0
  fi

  log "Aplicando ${#files[@]} arquivo(s); backup em $backup"
  for rel in "${files[@]}"; do
    src="$DOTFILES_DIR/$rel"
    dst="$HOME/$rel"
    if [[ -e "$dst" ]]; then
      mkdir -p -- "$backup/$(dirname -- "$rel")"
      cp -a -- "$dst" "$backup/$rel"
    fi
    mkdir -p -- "$(dirname -- "$dst")"
    cp -a -- "$src" "$dst"
    normalize_file "$dst" denormalize
    count=$((count + 1))
  done
  ok "$count arquivo(s) aplicado(s)"
  warn "Para o KDE usar tudo: saia e entre novamente na sessão (ou reinicie o plasmashell)."
}

cmd_status() {
  local rel src dst diffs=0
  while IFS= read -r rel; do
    [[ -z "$rel" ]] && continue
    src="$HOME/$rel"
    dst="$DOTFILES_DIR/$rel"
    if [[ ! -f "$src" ]]; then
      printf 'SOMENTE NO REPO  %s\n' "$rel"; diffs=$((diffs + 1))
    elif [[ ! -f "$dst" ]]; then
      printf 'SOMENTE NO HOME  %s\n' "$rel"; diffs=$((diffs + 1))
    elif ! cmp -s <(normalized_content "$src") "$dst"; then
      printf 'DIFERENTE        %s\n' "$rel"; diffs=$((diffs + 1))
    fi
  done < <(list_files)
  if (( diffs )); then
    printf '%b\n' "${C_YELLOW}==>${C_RESET} $diffs diferença(s)"
  else
    ok "Tudo sincronizado"
  fi
}

check_secrets() {
  local hits=0 file
  log "Verificando possíveis dados sensíveis em dotfiles/"
  while IFS= read -r -d '' file; do
    if grep -IqiE '(password|passwd|token|api[_-]?key|secret|authorization|bearer)[[:space:]]*[:=]' "$file"; then
      warn "possível segredo em: ${file#$DOTFILES_DIR/}"
      grep -IniE '(password|passwd|token|api[_-]?key|secret|authorization|bearer)[[:space:]]*[:=]' "$file" | head -5 >&2
      hits=$((hits + 1))
    fi
  done < <(find "$DOTFILES_DIR" -type f -print0)
  if (( hits )); then
    if (( ! ASSUME_YES )); then
      die "$hits arquivo(s) com possível segredo. Revise, ou use --yes se tiver certeza."
    fi
    warn "continuando por causa de --yes; confira os arquivos acima antes de tornar o repo público."
  else
    ok "nenhum padrão óbvio de segredo encontrado"
  fi
}

git_commit_and_push() {
  cd "$SCRIPT_DIR"
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    log "Inicializando repositório Git"
    git init -b main
  fi

  if [[ -z "$(git config user.name || true)" || -z "$(git config user.email || true)" ]]; then
    die "Git sem identidade configurada. Rode antes:\n  git config --global user.name \"Seu Nome\"\n  git config --global user.email \"seu@email.com\""
  fi

  git add -A
  if ! git diff --cached --quiet; then
    git commit -m "Atualiza configuração macOS do KDE ($(date +%Y-%m-%d))"
    ok "commit criado"
  else
    ok "nada novo para commitar"
  fi

  local remote_url="${REPO:-${GITHUB_REPO:-}}"
  local branch
  branch="$(git branch --show-current)"
  [[ -n "$branch" ]] || branch=main

  local push_header=()
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    local basic
    basic="$(printf 'x-access-token:%s' "$GITHUB_TOKEN" | base64 -w0)"
    push_header=(-c "http.extraHeader=Authorization: Basic $basic")
  fi

  if [[ -n "$CREATE_REPO" ]]; then
    if ! git remote get-url origin >/dev/null 2>&1; then
      local visibility="private"; (( PUBLIC_REPO )) && visibility="public"
      log "Criando repositório '$CREATE_REPO' ($visibility) no GitHub"
      if command -v gh >/dev/null 2>&1; then
        local vis="--private"; (( PUBLIC_REPO )) && vis="--public"
        gh repo create "$CREATE_REPO" "$vis" --source="$SCRIPT_DIR" --remote=origin
      elif [[ -n "${GITHUB_TOKEN:-}" ]]; then
        local payload
        payload="$(printf '{"name":"%s","private":%s}' "$CREATE_REPO" \
          "$([[ "$visibility" == private ]] && echo true || echo false)")"
        local full_name
        full_name="$(curl -fsS -X POST https://api.github.com/user/repos \
          -H "Authorization: Bearer $GITHUB_TOKEN" \
          -H "Accept: application/vnd.github+json" \
          -d "$payload" | python3 -c 'import json,sys; print(json.load(sys.stdin)["full_name"])')"
        git remote add origin "https://github.com/${full_name}.git"
      else
        die "--create exige 'gh' ou a variável de ambiente GITHUB_TOKEN (Personal Access Token)"
      fi
    fi
  elif [[ -n "$remote_url" ]] && ! git remote get-url origin >/dev/null 2>&1; then
    if [[ "$remote_url" == *"://"* || "$remote_url" == git@* ]]; then
      git remote add origin "$remote_url"
    elif [[ "$remote_url" == */* ]]; then
      local prefix="https://github.com/"; (( USE_SSH )) && prefix="git@github.com:"
      git remote add origin "${prefix}${remote_url}.git"
    else
      die "--repo deve ser 'owner/nome' ou uma URL Git válida"
    fi
    ok "remote origin: $(git remote get-url origin)"
  fi

  if ! git remote get-url origin >/dev/null 2>&1; then
    warn "sem remote 'origin' configurado."
    cat <<EOF

Crie um repositório em https://github.com/new e depois rode:

  git remote add origin https://github.com/zephas/kde-macos-theme.git
  git push -u origin $branch

Ou use: ./theme.sh publish --repo zephas/kde-macos-theme
        GITHUB_TOKEN="..." ./theme.sh publish --create kde-macos-theme --public
EOF
    exit 1
  fi

  log "Enviando para origin ($branch)"
  git "${push_header[@]}" push -u origin "$branch"
  ok "publicado no GitHub"
}

cmd_publish() {
  cmd_export
  check_secrets
  git_commit_and_push
}

install_upstream() {
  local name="$1" url="$2" dir="$CACHE_DIR/$name"
  if [[ -d "$dir/.git" ]]; then
    log "Atualizando $name"
    git -C "$dir" pull --ff-only --quiet
  else
    log "Clonando $name ($url)"
    mkdir -p "$CACHE_DIR"
    git clone --depth=1 --quiet "$url" "$dir"
  fi
}

cmd_deps() {
  log "Instalando temas base (usa os instaladores oficiais dos repositórios upstream)"
  if (( ! ASSUME_YES )); then
    printf 'Isso instala temas em ~/.themes, ~/.icons, ~/.local/share e ~/.config/Kvantum.\n'
    read -r -p 'Continuar? [s/N] ' answer
    [[ "$answer" == [sS]* ]] || die "cancelado"
  fi
  install_upstream WhiteSur-kde https://github.com/vinceliuice/WhiteSur-kde.git
  install_upstream WhiteSur-gtk-theme https://github.com/vinceliuice/WhiteSur-gtk-theme.git
  install_upstream WhiteSur-icon-theme https://github.com/vinceliuice/WhiteSur-icon-theme.git
  install_upstream WhiteSur-cursors https://github.com/vinceliuice/WhiteSur-cursors.git

  log "Instalando WhiteSur-kde"
  "$CACHE_DIR/WhiteSur-kde/install.sh"
  log "Instalando WhiteSur-gtk-theme (dark, libadwaita)"
  "$CACHE_DIR/WhiteSur-gtk-theme/install.sh" -c dark -l --silent-mode
  log "Instalando WhiteSur-icon-theme"
  "$CACHE_DIR/WhiteSur-icon-theme/install.sh"
  log "Instalando WhiteSur-cursors"
  "$CACHE_DIR/WhiteSur-cursors/install.sh"

  ok "Dependências instaladas. Agora rode: ./theme.sh apply"
  warn "Fontes Inter e JetBrains Mono: instale via pacote do sistema ou Google Fonts."
}

main() {
  local cmd="${1:-}"
  shift || true

  while (( $# )); do
    case "$1" in
      --assets)     INCLUDE_ASSETS=1 ;;
      --dry-run)    DRY_RUN=1 ;;
      --yes|-y)     ASSUME_YES=1 ;;
      --repo)       shift; REPO="${1:-}" ;;
      --create)     CREATE_REPO="kde-macos-theme"; [[ "${2:-}" != -* && -n "${2:-}" ]] && { shift; CREATE_REPO="$1"; } ;;
      --public)     PUBLIC_REPO=1 ;;
      --ssh)        USE_SSH=1 ;;
      -h|--help)    usage; exit 0 ;;
      *)            die "opção desconhecida: $1 (use -h)" ;;
    esac
    shift
  done

  case "$cmd" in
    export)  cmd_export ;;
    apply)   cmd_apply ;;
    status)  cmd_status ;;
    publish) cmd_publish ;;
    deps)    cmd_deps ;;
    ""|-h|--help) usage ;;
    *)       die "comando desconhecido: $cmd (use -h)" ;;
  esac
}

main "$@"
