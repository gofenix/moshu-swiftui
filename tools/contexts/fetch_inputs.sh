#!/usr/bin/env bash
# Fetch the Tatoeba dumps that build_contexts.py reads.
#
#   ./tools/contexts/fetch_inputs.sh [dest]     # default: /tmp/tatoeba
#
# Tatoeba exports are CC BY 2.0 FR (https://tatoeba.org/en/terms_of_use).
# The dump is ~120 MB compressed, ~180 MB plain; it is build-time only and is
# not committed.
set -euo pipefail

DEST="${1:-/tmp/tatoeba}"
BASE="https://downloads.tatoeba.org/exports/per_language"
mkdir -p "$DEST"

get() {
  local lang="$1" name="$2"
  if [ -s "$DEST/$name" ]; then
    echo "have $name"
    return
  fi
  echo "fetch $name"
  curl -fsSL "$BASE/$lang/$name.bz2" | bzip2 -dc > "$DEST/$name.part"
  mv "$DEST/$name.part" "$DEST/$name"
}

get eng eng_sentences.tsv
get cmn cmn_sentences.tsv
get eng eng-cmn_links.tsv

wc -l "$DEST"/*.tsv
