#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
command -v claude >/dev/null || { echo "lsp: install Claude Code first" >&2; exit 1; }

need=()
[[ -x /usr/bin/bash-language-server ]] || need+=(bash-language-server)
[[ -x /usr/lib/qt6/bin/qmlls ]] || need+=(qt6-declarative)
if ((${#need[@]})); then
    command -v paru >/dev/null || { echo "lsp: paru is needed to install ${need[*]}" >&2; exit 1; }
    paru -S --needed "${need[@]}"
fi

markets=$(claude plugin marketplace list 2>/dev/null || true)
if ! grep -Fq "Folder ($here)" <<<"$markets"; then
    grep -Fq 'umm-lsp' <<<"$markets" && claude plugin marketplace remove umm-lsp
    claude plugin marketplace add "$here"
fi
installed=$(claude plugin list 2>/dev/null || true)
for plugin in qml-lsp bash-lsp; do
    grep -q "$plugin@umm-lsp" <<<"$installed" || claude plugin install "$plugin@umm-lsp"
done
echo "lsp: ready. Run /reload-plugins in Claude Code."
