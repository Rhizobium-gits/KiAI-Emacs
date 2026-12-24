#!/bin/sh
# The project of the demo: a small Python program with three tests and
# two open issues, in /tmp/kiai-demo/tally, with a kiAI home of its own
# (/tmp/kiai-demo/home) so that nothing of yours is in the recording.
#
#   sh scripts/demo/setup.sh        (from the top of kiAI's sources)
set -e
root=$(cd "$(dirname "$0")/../.." && pwd -P)
demo=/tmp/kiai-demo
export KIAI_HOME=$demo/home PATH=$demo/bin:$PATH
if [ -d $demo/tally ] && [ -x $demo/bin/kiai ]; then (cd $demo/tally && kiai stop >/dev/null 2>&1 || true); fi
rm -rf $demo/tally $demo/home $demo/bin
mkdir -p $demo/tally/tests $demo/tally/.kiai $demo/home $demo/bin
ln -s "$root/bin/kiai" $demo/bin/kiai
for d in adapters models; do [ -e "$HOME/.kiai/$d" ] && ln -s "$HOME/.kiai/$d" $demo/home/$d; done
cd $demo/tally
cat > tally.py <<'PY'
"""tally: count the words of a text.

    python3 tally.py FILE        the three most frequent words of FILE
"""
import re
import sys
from collections import Counter


def words(text):
    """The words of TEXT, in order."""
    return re.findall(r"[A-Za-z']+", text)


def count(text):
    """How often each word of TEXT occurs."""
    return Counter(words(text))


def top(text, n=3):
    """The N most frequent words of TEXT, as (word, times) pairs."""
    return count(text).most_common(n)


def main(argv):
    with open(argv[1], encoding="utf-8") as f:
        for word, times in top(f.read()):
            print(f"{times:4d}  {word}")


if __name__ == "__main__":
    main(sys.argv)
PY
cat > tests/test_tally.py <<'PY'
import unittest

import tally


class TallyTest(unittest.TestCase):
    def test_words(self):
        self.assertEqual(tally.words("a bird, a tree"), ["a", "bird", "a", "tree"])

    def test_count(self):
        self.assertEqual(tally.count("a bird, a tree")["a"], 2)

    def test_top(self):
        self.assertEqual(tally.top("b a b c b a", 2), [("b", 3), ("a", 2)])


if __name__ == "__main__":
    unittest.main()
PY
: > tests/__init__.py
cat > README.md <<'MD'
# tally

Count the words of a text: `python3 tally.py FILE`.
Tests: `python3 -m unittest -q`.
MD
printf '__pycache__/\n.kiai/\n' > .gitignore
cat > .kiai/config.eld <<'ELD'
(:test "python3 -m unittest -q"
 :local (:port 47192)
 :auto (:merge "ai" :rounds 2 :parallel 2)
 :agents (:claude (:permissions "allow" :mode "acceptEdits")
          :local (:permissions "allow")))
ELD
git init -q -b main .
git config user.name demo
git config user.email demo@example.invalid
git add -A
git commit -qm "tally: count the words of a text"
kiai up >/dev/null
kiai mem add issue "Words that differ only in case are counted apart" \
  "count('The cat saw the dog') counts 'The' and 'the' as two words. Count them as one word, in lower case." >/dev/null
kiai mem add issue "A word in quotes is counted with its quotes" \
  "words(\"she said 'hello' twice\") gives \"'hello'\" with the quotes. Keep an apostrophe inside a word (don't), but drop quotes around a word." >/dev/null
kiai mem list issue
