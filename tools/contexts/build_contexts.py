#!/usr/bin/env python3
"""Build bundled context sentences for 墨书 word books.

Offline, reproducible, no user API keys. Tatoeba EN→ZH sentence pairs are
converted to simplified Chinese, sense-checked against each word's gloss, and
attached to the bundled vocabulary so the app ships ready-made retrieval cues
(the "variable context" lever from Butowska-Buczyńska et al., PNAS 2024).

Data sources
  https://downloads.tatoeba.org/exports/            CC BY 2.0 FR
  tools/contexts/data/opencc/                       Apache-2.0 (OpenCC)

Inputs  : eng_sentences.tsv, cmn_sentences.tsv, eng-cmn_links.tsv
Output  : Core/Sources/MoshuCore/Resources/contexts/<book>.json
          { wordId: [ {id, text, translation, ref}, ... ] }

Usage
  python3 tools/contexts/build_contexts.py \
      --dump /tmp/tatoeba --out Core/Sources/MoshuCore/Resources/contexts
"""

import argparse
import bz2
import hashlib
import json
import os
import re
import sys
from collections import defaultdict

CJK = re.compile(r"[\u3400-\u9fff]")
TOKEN = re.compile(r"[A-Za-z][A-Za-z'\-]*")
POS_PREFIX = re.compile(r"^(n|v|vt|vi|adj|adv|prep|conj|pron|num|art|aux|int)\s*\.\s*", re.I)
SENSE_SPLIT = re.compile(r"[;；,，、/()（）\[\]【】]")
BANNED = ("--", " - ", "...", "…", "http", "www.")


# ---------------------------------------------------------------- dictionaries

def to_simplified(translation, chars, phrases):
    for trad, simp in phrases:
        if trad in translation:
            translation = translation.replace(trad, simp)
    return "".join(chars.get(ch, ch) for ch in translation)


def load_opencc(data_dir):
    chars, phrases = {}, []
    path = os.path.join(data_dir, "TSCharacters.txt")
    for line in open(path, encoding="utf-8"):
        if line.startswith("#"):
            continue
        parts = line.rstrip("\n").split("\t")
        if len(parts) == 2 and len(parts[0]) == 1:
            chars[parts[0]] = parts[1].split(" ")[0]
    path = os.path.join(data_dir, "TSPhrases.txt")
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            if line.startswith("#"):
                continue
            parts = line.rstrip("\n").split("\t")
            if len(parts) == 2:
                phrases.append((parts[0], parts[1].split(" ")[0]))
        phrases.sort(key=lambda p: -len(p[0]))
    return chars, phrases


def glosses(translation):
    """Chinese senses of a vocabulary entry, without part-of-speech markers."""
    text = POS_PREFIX.sub("", translation.strip())
    return [p.strip() for p in SENSE_SPLIT.split(text) if len(p.strip()) >= 2 and CJK.search(p)]


def forms(word):
    """Conservative inflections worth matching in a learner sentence."""
    w = word.lower()
    seen = {w}
    if w.endswith("y") and len(w) > 2:
        seen.add(w[:-1] + "ies")
    for suffix in ("s", "es", "ed", "ing", "d"):
        seen.add(w + suffix)
    if w.endswith("e"):
        seen.add(w[:-1] + "ing")
    if len(w) > 2 and w[-1] not in "aeiou" and w[-2] in "aeiou" and w[-3] not in "aeiou":
        seen.add(w + w[-1] + "ing")
        seen.add(w + w[-1] + "ed")
    return seen


# ---------------------------------------------------------------------- filters

def acceptable(text, tokens):
    """Sentence-level hygiene, independent of which word we are serving."""
    if not (5 <= len(tokens) <= 15):
        return False
    if not text.endswith((".", "!", "?")) or text.count(".") > 1:
        return False
    if any(ch.isdigit() for ch in text) or CJK.search(text) or "\t" in text:
        return False
    if any(bad in text.lower() for bad in BANNED):
        return False
    if sum(1 for ch in text if ch.isupper()) > len(text) * 0.4:
        return False
    if text.startswith(("-", "*", '"', "“", "'")):
        return False
    if text.count(",") > 2:
        return False
    return True


def score(wid, info, text, translation, tokens, lowered):
    """Higher is better. Gloss agreement is a hard requirement, see caller."""
    if sum(1 for t in lowered if t in forms(info["word"])) > 2:
        return None
    matched = sum(1 for g in info["glosses"] if g[:2] in translation)
    if matched == 0:
        return None
    value = 3 + min(matched, 2) * 3
    value += 2 if 7 <= len(tokens) <= 12 else 0
    value += 1 if tokens[0].lower() != info["word"].lower() else 0
    if '"' in text or "“" in text:
        value -= 1
    return value


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dump", default="/tmp/tatoeba")
    ap.add_argument("--vocab", default="Core/Sources/MoshuCore/Resources/vocab")
    ap.add_argument("--out", default="Core/Sources/MoshuCore/Resources/contexts")
    ap.add_argument("--opencc", default="tools/contexts/data/opencc")
    ap.add_argument("--books", nargs="*", default=None, help="default: every book")
    ap.add_argument("--per-word", type=int, default=3)
    ap.add_argument("--report")
    args = ap.parse_args()

    chars, phrases = load_opencc(args.opencc)
    index = json.load(open(os.path.join(args.vocab, "_qwerty_index.json")))
    books = [b for b in index if args.books is None or b["id"] in args.books]

    words, by_form = {}, defaultdict(set)
    counts = defaultdict(int)
    for book in books:
        for entry in json.load(open(os.path.join(args.vocab, book["id"] + ".json"))):
            wid = entry["id"]
            words[wid] = {
                "book": book["id"],
                "word": entry["word"],
                "glosses": glosses(entry["translation"]),
            }
            counts[book["id"]] += 1
            for form in forms(entry["word"]):
                by_form[form].add(wid)

    zh = {}
    for sid, _, text in read_tsv(os.path.join(args.dump, "cmn_sentences.tsv")):
        zh[sid] = to_simplified(text, chars, phrases)
    links = {}
    for eng_id, cmn_id in read_pairs(os.path.join(args.dump, "eng-cmn_links.tsv")):
        if cmn_id in zh:
            links[eng_id] = zh[cmn_id]

    cap = args.per_word * 4
    cands = defaultdict(list)
    seen = defaultdict(set)

    for eng_id, _, raw in read_tsv(os.path.join(args.dump, "eng_sentences.tsv")):
        translation = links.get(eng_id)
        # A cue we cannot sense-check is worse than no cue: sentence pairs are
        # machine-linked and "bank = 河岸 vs 银行" style errors are common.
        if not translation:
            continue
        text = raw.strip()
        tokens = TOKEN.findall(text)
        if not tokens or not acceptable(text, tokens):
            continue
        lowered = [t.lower() for t in tokens]
        hit = {wid for t in set(lowered) for wid in by_form.get(t, ())}
        if not hit:
            continue
        for wid in hit:
            if text in seen[wid]:
                continue
            seen[wid].add(text)
            value = score(wid, words[wid], text, translation, tokens, lowered)
            if value is None:
                continue
            bucket = cands[wid]
            bucket.append((value, text, translation, "tatoeba:" + eng_id))
            if len(bucket) > cap:
                bucket.sort(key=lambda x: (-x[0], len(x[1])))
                del bucket[cap:]

    report = {"books": len(books), "words": 0, "covered": 0, "withTwoOrMore": 0}
    os.makedirs(args.out, exist_ok=True)
    total_bytes = 0
    for book in books:
        payload = {}
        for wid, info in words.items():
            if info["book"] != book["id"]:
                continue
            picked, texts, stems = [], set(), set()
            for value, text, translation, ref in sorted(cands.get(wid, []), key=lambda x: (-x[0], len(x[1]))):
                if len(picked) >= args.per_word:
                    break
                stem = " ".join(text.lower().split()[:3])
                if text in texts or stem in stems:
                    continue
                texts.add(text)
                stems.add(stem)
                picked.append({
                    "id": "ctx_" + hashlib.sha1((wid + text).encode()).hexdigest()[:10],
                    "text": text,
                    "translation": translation,
                    "ref": ref,
                })
            if picked:
                payload[wid] = picked
        path = os.path.join(args.out, book["id"] + ".json")
        if payload:
            with open(path, "w", encoding="utf-8") as f:
                json.dump(payload, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)
            total_bytes += os.path.getsize(path)
        elif os.path.exists(path):
            os.remove(path)
        report["words"] += counts[book["id"]]
        report["covered"] += len(payload)
        report["withTwoOrMore"] += sum(1 for v in payload.values() if len(v) > 1)
        print(f"{book['id']}: {len(payload)}/{counts[book['id']]}", file=sys.stderr)

    report["coverage"] = round(report["covered"] / report["words"], 4) if report["words"] else 0
    report["perWordCap"] = args.per_word
    report["outputBytes"] = total_bytes
    text = json.dumps(report, ensure_ascii=False, indent=1)
    print(text)
    if args.report:
        open(args.report, "w").write(text + "\n")


def read_tsv(path):
    """Tatoeba TSV: sentences are id/lang/text, links are id/id."""
    opener = bz2.open if path.endswith(".bz2") else open
    with opener(path, "rt", encoding="utf-8", errors="replace") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 3:
                yield parts[0], parts[1], parts[2]


def read_pairs(path):
    opener = bz2.open if path.endswith(".bz2") else open
    with opener(path, "rt", encoding="utf-8", errors="replace") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 2:
                yield parts[0], parts[1]


if __name__ == "__main__":
    main()
