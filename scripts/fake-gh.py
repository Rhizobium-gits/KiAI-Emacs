#!/usr/bin/env python3
# Copyright (C) 2026 Auralune
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

"""A pretend GitHub CLI, for testing kiAI's autopilot without GitHub.

    KIAI_GH=/path/to/fake-gh.py FAKE_GH_LOG=/tmp/gh.jsonl ...

It answers `issue create` and `pr create` with the URL of a new number,
`issue comment N` with the URL of a comment on it, and `api` with an
empty object.  `issue list` answers from the JSON file FAKE_GH_ISSUES
(a list of issues), or with none.  `pr view N` and `pr list` answer from
the JSON file FAKE_GH_PRS (a list of pull requests).  `pr review` fails
while the file FAKE_GH_NO_REVIEW names exists, as GitHub can refuse it.  Each
call is added to FAKE_GH_LOG as one JSON object: the arguments, and the
text of --body-file.
"""

import json
import os
import sys


def main():
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    args = sys.argv[1:]
    log = os.environ.get("FAKE_GH_LOG")
    entry = {"args": args}
    if "--body-file" in args:
        with open(args[args.index("--body-file") + 1], encoding="utf-8") as f:
            entry["body"] = f.read()
    number = 0
    if args[:2] in (["issue", "create"], ["pr", "create"]) and log:
        counter = log + ".n"
        number = int(open(counter).read()) + 1 if os.path.exists(counter) else 1
        with open(counter, "w") as f:
            f.write(str(number))
    if log:
        with open(log, "a", encoding="utf-8") as f:
            f.write(json.dumps(entry, ensure_ascii=False) + "\n")
    if args[:2] == ["issue", "create"]:
        print(f"https://github.com/example/project/issues/{number}")
    elif args[:2] == ["pr", "create"]:
        print(f"https://github.com/example/project/pull/{number}")
    elif args[:2] == ["issue", "comment"]:
        print(f"https://github.com/example/project/issues/{args[2]}#issuecomment-1")
    elif args[:2] == ["issue", "list"]:
        path = os.environ.get("FAKE_GH_ISSUES")
        print(open(path, encoding="utf-8").read() if path and os.path.exists(path) else "[]")
    elif args[:1] == ["api"]:
        print("{}")
    elif args[:2] in (["pr", "view"], ["pr", "list"]):
        prs = json.load(open(os.environ["FAKE_GH_PRS"], encoding="utf-8"))
        if args[1] == "list":
            print(json.dumps(prs))
        else:
            pr = next((p for p in prs if str(p["number"]) == args[2]), None)
            if pr is None:
                sys.stderr.write(f"no pull requests found for {args[2]}\n")
                sys.exit(1)
            print(json.dumps(pr))
    elif args[:2] == ["pr", "review"] and os.path.exists(os.environ.get("FAKE_GH_NO_REVIEW", "/nonexistent")):
        sys.stderr.write("Review cannot be requested from pull request author.\n")
        sys.exit(1)


if __name__ == "__main__":
    main()
