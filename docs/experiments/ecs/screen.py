"""Screen historical guide concepts for review, without inferring ownership from a name."""
import csv
import re
from collections import Counter
from pathlib import Path

counts = Counter()
with (Path(__file__).resolve().parents[2] / "encounter-state-models.csv").open() as source:
    for row in csv.DictReader(source):
        if row["role"] not in {"fact", "evidence"}:
            counts[row["role"]] += 1
            continue
        concept = row["concept"]
        relation = re.search(r"\b(tether|link|pair|partner|buddy|clone|chain)s?\b", concept, re.I)
        actor = re.search(r"\b(actor|position|location|job|heading|status|effect)s?\b", concept, re.I)
        counts["both" if actor and relation else "actor" if actor else "relation" if relation else "other"] += 1
print(counts)
