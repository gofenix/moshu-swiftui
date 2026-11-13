#!/usr/bin/env python3
"""Validate the generated context files before they are bundled.

Checks every cue against its vocabulary entry and the product rules the UI
relies on (the word must really appear, the Chinese gloss must be shown, the
sentence must stay short). Exit code 1 on the first category of failure.

  python3 tools/contexts/check_contexts.py
"""

import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_contexts import forms  # noqa: E402  (single source of truth)

ROOT = "Core/Sources/MoshuCore/Resources"
TOKEN = re.compile(r"[A-Za-z][A-Za-z'\-]*")


def main():
    vocab_dir = os.path.join(ROOT, "vocab")
    ctx_dir = os.path.join(ROOT, "contexts")
    words = {}
    for name in os.listdir(vocab_dir):
        if not name.endswith(".json") or name.startswith("_"):
            continue
        for entry in json.load(open(os.path.join(vocab_dir, name))):
            words[entry["id"]] = entry["word"]

    cues = files = 0
    problems = []
    for name in sorted(os.listdir(ctx_dir)):
        if not name.endswith(".json"):
            continue
        files += 1
        payload = json.load(open(os.path.join(ctx_dir, name)))
        for wid, items in payload.items():
            word = words.get(wid)
            if word is None:
                problems.append(f"{name}: unknown word id {wid}")
                continue
            texts = set()
            for cue in items:
                cues += 1
                text = cue.get("text", "")
                translation = cue.get("translation", "")
                if text in texts:
                    problems.append(f"{wid}: duplicate cue {cue.get('id')}")
                texts.add(text)
                lowered = [t.lower() for t in TOKEN.findall(text)]
                if not (set(lowered) & forms(word)):
                    problems.append(f"{wid}: cue lacks the word: {text}")
                if not (5 <= len(lowered) <= 15):
                    problems.append(f"{wid}: cue length {len(lowered)}: {text}")
                if not text.endswith((".", "!", "?")):
                    problems.append(f"{wid}: cue has no terminator: {text}")
                if not translation.strip():
                    problems.append(f"{wid}: cue without Chinese gloss: {text}")
                if not cue.get("ref", "").startswith("tatoeba:"):
                    problems.append(f"{wid}: cue without source ref: {text}")
    print(f"files={files} cues={cues} problems={len(problems)}")
    for problem in problems[:20]:
        print(" -", problem)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
