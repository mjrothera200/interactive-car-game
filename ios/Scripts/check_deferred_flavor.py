#!/usr/bin/env python3
"""Static check for the flavor lists that every genre asks for just before part 2
(TemplateFlavorLists.deferredKinds). A list may only be moved if nothing that is written before part 2 uses it:
  - no part 1 text,
  - no pool (pools are evaluated when the story is created or when any part is rendered),
  - no slot file,
  - no 'ideas' block for part 2 (its text is shown or written with part 2, but check the labels too).
Run from anywhere:  python3 ios/Scripts/check_deferred_flavor.py   (exit code 1 = problems found)
Keep DEFERRED in step with TemplateFlavorLists.deferredKinds."""
import re, os, sys, collections
BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'WanderStory', 'Resources', 'Templates')
DEFERRED = {
    'mystery': {'greeting', 'desk', 'trade', 'plant', 'animal', 'farewell'},
    'romance': {'remark', 'plant', 'animal', 'treat', 'farewell', 'gift'},
    'horror': {'greeting', 'oldthing', 'task', 'keepsake', 'farewell'},
    'fantasy': {'goods', 'farewell', 'traveler'},
    'scifi': {'farewell', 'lifeform'},
    'adventure': {'goods', 'farewell'},
}
FILES = {
    'mystery': ['template-mystery.txt', 'template-slots.txt', 'template-common.txt'],
    'romance': ['template-romance.txt', 'template-romance-slots.txt', 'template-common.txt', 'template-slots.txt'],
    'horror': ['template-horror.txt', 'template-horror-slots.txt', 'template-common.txt', 'template-slots.txt'],
    'fantasy': ['template-fantasy.txt', 'template-fantasy-slots.txt', 'template-common.txt', 'template-slots.txt'],
    'scifi': ['template-scifi.txt', 'template-scifi-slots.txt', 'template-common.txt', 'template-slots.txt'],
    'adventure': ['template-adventure.txt', 'template-adventure-slots.txt', 'template-common.txt', 'template-slots.txt'],
}
IDEA_BASE = {'mystery': 12, 'romance': 12, 'horror': 51}  # informational only; ideas blocks are reported, not guessed

def blocks(path):
    cur = '(top)'; out = collections.OrderedDict()
    for line in open(path, encoding='utf8'):
        if line.startswith('#'): continue
        m = re.match(r'@(pool|part|ideas|set|slot|slots)\s*(\S*)', line)
        if m:
            cur = f'{m.group(1)} {m.group(2)}'.strip(); out.setdefault(cur, []); continue
        out.setdefault(cur, []).append(line)
    return out

problems = 0
for genre, prefixes in DEFERRED.items():
    for fname in FILES[genre]:
        path = os.path.join(BASE, fname)
        if not os.path.exists(path):
            print(f'[{genre}] missing file {fname}'); problems += 1; continue
        for block, lines in blocks(path).items():
            text = ''.join(lines)
            hits = sorted({p for p in prefixes if re.search(r'(?<![A-Za-z.])' + p + r'\d', text, re.I)})
            if not hits: continue
            ok = block.startswith('part ') and block != 'part 1'
            # an ideas block for a later part is also fine; ideas for part 2 are reported for a manual look
            if block.startswith('ideas'): ok = False
            if not ok:
                problems += 1
                print(f'[{genre}] {fname} :: {block} uses {", ".join(hits)} -- needed before part 2, so the list cannot be deferred')
print('OK: no deferred list is used before part 2' if problems == 0 else f'{problems} problem(s)')
sys.exit(1 if problems else 0)
