#!/usr/bin/env bash
# =============================================================================
# Egy környezet Argo CD-repójának exportja (6. heti beadandó)
#
#   ./scripts/argocd-repo-export.sh [env]        # alapértelmezés: sbx
#
# Klónozza a <projekt>-<env>-argocd-resources repót, és két fájlt készít a
# kimenetek/ könyvtárba:
#   argocd-resources-<env>.md      a repó története (commitok, a színváltás és
#                                  a revert is), a fájlok listája és tartalma
#   argocd-resources-<env>.tar.gz  a repó tartalma (a .git nélkül)
# A repó nyilvános, a klónozáshoz nem kell token.
# =============================================================================
set -euo pipefail

ENV="${1:-sbx}"
OWNER="${GH_OWNER:-vighsandor}"
REPO="project-x-${ENV}-argocd-resources"
URL="https://github.com/${OWNER}/${REPO}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${ROOT}/kimenetek"
MD="${OUT_DIR}/argocd-resources-${ENV}.md"
TGZ="${OUT_DIR}/argocd-resources-${ENV}.tar.gz"

command -v git >/dev/null || { echo "Hiányzik: git" >&2; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "==> Klónozás: ${URL}"
git clone -q "${URL}.git" "${TMP}/${REPO}"
cd "${TMP}/${REPO}"

mkdir -p "$OUT_DIR"
tar --exclude=.git -czf "$TGZ" -C "$TMP" "$REPO"

{
  echo "# Argo CD erőforrás-repó – ${ENV} környezet"
  echo
  echo "Repó: <${URL}> (ág: \`$(git rev-parse --abbrev-ref HEAD)\`, utolsó commit: \`$(git rev-parse --short HEAD)\`)"
  echo
  echo "Készült: $(date '+%Y-%m-%d %H:%M %Z'), \`scripts/argocd-repo-export.sh ${ENV}\`. A repót a Terraform írja"
  echo "(\`terraform/modules/aks-baseline\`, \`terraform/demo-app.tf\`), az Argo CD gyökér-alkalmazása (\`cluster-root-app\`) az \`apps/\` könyvtárát követi."
  echo
  echo "## Történet"
  echo
  echo '```text'
  git log --date=format:'%Y-%m-%d %H:%M' --format='%h  %ad  %an  %s' --stat
  echo '```'
  echo
  echo "## Fájlok"
  echo
  echo '```text'
  git ls-files
  echo '```'
  while IFS= read -r f; do
    echo
    echo "### \`${f}\`"
    echo
    case "$f" in
      *.yaml|*.yml) echo '```yaml' ;;
      *.md)         echo '```markdown' ;;
      *)            echo '```text' ;;
    esac
    cat "$f"
    [[ -z "$(tail -c1 "$f")" ]] || echo
    echo '```'
  done < <(git ls-files)
} > "$MD"

echo "==> Kész:"
echo "    ${MD}"
echo "    ${TGZ}"
