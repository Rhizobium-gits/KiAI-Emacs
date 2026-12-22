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
and `api` with an empty object.  Each call is added to FAKE_GH_LOG as
one JSON object: the arguments, and the text of --body-file.
"""

import json
import os
import sys


def main():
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
    elif args[:1] == ["api"]:
        print("{}")


if __name__ == "__main__":
    main()
