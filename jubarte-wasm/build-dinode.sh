#!/usr/bin/env bash
# Added by the dinodeSimon/jubarte-redlines fork of Jubarte (branch dinode/0.21.0).
#
# build-dinode.sh: build the one target the fork releases, and pack it.
#
# The target is the renderer plus the `doc` layer, for the web: upstream's
# PDF-only build (`jubarte-wasm/pdf`) has no `updateFields`, which needs both.
# It leaves out the markdown, edit and CLI layers of the full build.
#
# Writes pkg-dinode/jubarte-wasm-<version>.tgz: an npm package named
# jubarte-wasm whose one export is `web-pdf-fields`. Build from a clean tree:
# the commit is stamped into the package.
set -euo pipefail
cd "$(dirname "$0")"

if [ -n "$(git status --porcelain --untracked-files=all -- . ..)" ]; then
  echo "ERROR: the working tree is dirty: ENGINE_COMMIT.txt would name a commit the build can't be made from." >&2
  exit 1
fi
if [ -n "${RUSTFLAGS:-}${CARGO_ENCODED_RUSTFLAGS:-}" ]; then
  echo "ERROR: RUSTFLAGS or CARGO_ENCODED_RUSTFLAGS is set; it would replace .cargo/config.toml's flags." >&2
  exit 1
fi

# As build-npm.sh does: keep the builder's home and checkout out of the panic
# locations the .wasm holds.
repo_logical=$(cd .. && pwd -L)
repo_physical=$(cd .. && pwd -P)
case "$HOME$repo_logical$repo_physical" in
  *[[:space:]]*)
    echo "ERROR: whitespace in \$HOME or the checkout path; cargo splits the rustflags list on it." >&2
    exit 1
    ;;
esac
export CARGO_TARGET_WASM32_UNKNOWN_UNKNOWN_RUSTFLAGS="--remap-path-prefix=$HOME=~ --remap-path-prefix=$repo_logical=jubarte-redlines --remap-path-prefix=$repo_physical=jubarte-redlines"

version=$(sed -n 's/^version = "\(.*\)"$/\1/p' Cargo.toml | head -1)
out=pkg-dinode
rm -rf "$out"

wasm-pack build --target web --release --out-dir "$out/built" -- --no-default-features --features "pdf,doc,console-panic"

package="$out/package"
mkdir -p "$package/web-pdf-fields"
for f in jubarte_wasm.js jubarte_wasm.d.ts jubarte_wasm_bg.wasm jubarte_wasm_bg.wasm.d.ts; do
  cp "$out/built/$f" "$package/web-pdf-fields/"
done
cp npm/web/package.json "$package/web-pdf-fields/package.json"
cp ../LICENSE "$package/LICENSE"
cp ../NOTICE "$package/NOTICE"
cp npm/THIRD_PARTY_NOTICES.md "$package/THIRD_PARTY_NOTICES.md"
git rev-parse HEAD > "$package/ENGINE_COMMIT.txt"
cat > "$package/package.json" <<JSON
{
  "name": "jubarte-wasm",
  "version": "$version",
  "description": "Jubarte's renderer and field updates (docxToPdf, updateFields, pdfPageCount), built by the dinodeSimon/jubarte-redlines fork.",
  "license": "Apache-2.0",
  "repository": { "type": "git", "url": "git+https://github.com/dinodeSimon/jubarte-redlines.git" },
  "exports": {
    "./web-pdf-fields": { "types": "./web-pdf-fields/jubarte_wasm.d.ts", "default": "./web-pdf-fields/jubarte_wasm.js" },
    "./web-pdf-fields/jubarte_wasm_bg.wasm": "./web-pdf-fields/jubarte_wasm_bg.wasm",
    "./package.json": "./package.json"
  },
  "files": ["web-pdf-fields/", "ENGINE_COMMIT.txt", "LICENSE", "NOTICE", "THIRD_PARTY_NOTICES.md"]
}
JSON

python3 -I ../scripts/check_npm_paths.py "$package"
(cd "$package" && npm pack --pack-destination ..)
shasum -a 256 "$out"/*.tgz "$package/web-pdf-fields/jubarte_wasm_bg.wasm" "$package/web-pdf-fields/jubarte_wasm.js"
