#!/usr/bin/env python3
import argparse
from collections import defaultdict
from pathlib import Path
import re

parser = argparse.ArgumentParser()
parser.add_argument("source", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()
entries = defaultdict(dict)
for line in args.source.read_text(encoding="utf-8-sig").splitlines():
    fields = line.split("\t")
    if len(fields) < 2 or fields[0].startswith("#"):
        continue
    word, pronunciation = fields[:2]
    syllables = pronunciation.split()
    key = "".join(syllables)
    if not word or not re.fullmatch("[a-z]+", key):
        continue
    weight = int(fields[2]) if len(fields) > 2 and fields[2].isdigit() else 0
    entries[key][word] = max(entries[key].get(word, 0), weight)
    if len(syllables) > 1:
        initials = "".join(s[0] for s in syllables)
        entries[initials][word] = max(entries[initials].get(word, 0), weight // 5)

with args.output.open("w", encoding="utf-8", newline="\n") as output:
    for key, words in sorted(entries.items()):
        ranked = sorted(words, key=lambda word: (-words[word], word))[:16]
        output.write("\t".join([key, *ranked]) + "\n")
print(f"Generated {len(entries)} pinyin keys")
