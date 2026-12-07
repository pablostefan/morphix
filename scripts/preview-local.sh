#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CATALOG_DIR="${ROOT_DIR}/morphix_ds_catalog"
STUDIO_DIR="${ROOT_DIR}/studio"
OUT_DIR="${ROOT_DIR}/.morphix_preview"
PORT="${1:-4173}"

echo "==> Validando registro e gerando manifest do catalogo..."
(cd "${CATALOG_DIR}" && flutter pub get && dart run morphix generate)

echo "==> Compilando Flutter Web (morphix_ds_catalog)..."
(cd "${CATALOG_DIR}" && flutter build web --release --pwa-strategy=none --base-href "/main/")

echo "==> Compilando Morphix Studio (React)..."
(cd "${STUDIO_DIR}" && npm ci && npm run build)

echo "==> Montando bundle local em ${OUT_DIR}..."
rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}/main" "${OUT_DIR}/head"

cp -R "${STUDIO_DIR}/dist/." "${OUT_DIR}/"
cp -R "${CATALOG_DIR}/build/web/." "${OUT_DIR}/main/"
cp -R "${CATALOG_DIR}/build/web/." "${OUT_DIR}/head/"

# Ajusta base-href do build 'head' para funcionar corretamente em /head/ local
sed -i 's#<base href="/main/">#<base href="/head/">#g' "${OUT_DIR}/head/index.html"

cat > "${OUT_DIR}/morphix-branches.json" <<'JSON'
{
  "defaultBranch": "main",
  "branches": [
    {
      "slug": "main",
      "branch": "main",
      "shortSha": "local-base"
    },
    {
      "slug": "head",
      "branch": "local/head",
      "shortSha": "local-head"
    }
  ]
}
JSON

echo ""
echo "Bundle pronto em: ${OUT_DIR}"
echo "Iniciando servidor local na porta ${PORT}..."
echo "Abra: http://localhost:${PORT}/?compare=1&component=ds_button&base=main&head=head"
echo ""
python3 -m http.server "${PORT}" --directory "${OUT_DIR}"
