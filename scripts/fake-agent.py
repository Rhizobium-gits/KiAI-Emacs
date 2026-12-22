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

"""A pretend ACP agent, for trying kiAI Emacs's flow without using an AI.

It speaks just enough of the Agent Client Protocol: it streams a reply in
small pieces, shows a tool call, and, when the request contains "ask", asks
for permission first and waits for the answer.  ("ask" is matched as a
word: the kernel's own instructions around the request say "task".)  Put it in a project's
.kiai/config.toml:

    [agents.fake]
    label = "pretend agent (no AI)"
    command = "python3"
    args = ["-u", "/path/to/kiai-emacs/scripts/fake-agent.py"]

then `kiai task "ask before editing" --agent fake`.
"""

import json
import re
import sys
import threading
import time

lock = threading.Lock()
waiting = {}          # our request id -> threading.Event, with the reply in replies
replies = {}
next_id = [1000]


def send(msg):
    with lock:
        sys.stdout.write(json.dumps(msg, ensure_ascii=False) + "\n")
        sys.stdout.flush()


def request(method, params):
    with lock:
        next_id[0] += 1
        rid = next_id[0]
    ev = threading.Event()
    waiting[rid] = ev
    send({"jsonrpc": "2.0", "id": rid, "method": method, "params": params})
    ev.wait()
    return replies.pop(rid)


def update(session, u):
    send({"jsonrpc": "2.0", "method": "session/update", "params": {"sessionId": session, "update": u}})


def say(session, text, pause=0.25):
    for piece in text:
        update(session, {"sessionUpdate": "agent_message_chunk", "content": {"type": "text", "text": piece}})
        time.sleep(pause)


def prompt(rid, params):
    session = params.get("sessionId", "s1")
    text = " ".join(p.get("text", "") for p in params.get("prompt", []) if isinstance(p, dict))
    update(session, {"sessionUpdate": "agent_thought_chunk", "content": {"type": "text", "text": "どう進めるか考えています。"}})
    time.sleep(0.5)
    if re.search(r"\bask\b", text):
        update(session, {"sessionUpdate": "tool_call", "toolCallId": "c1", "title": "Edit notes.txt",
                         "kind": "edit", "status": "pending"})
        r = request("session/request_permission", {
            "sessionId": session,
            "toolCall": {"toolCallId": "c1", "title": "Edit notes.txt", "kind": "edit",
                         "rawInput": {"path": "notes.txt", "text": "hello from the fake agent"}},
            "options": [
                {"optionId": "allow", "name": "Allow", "kind": "allow_once"},
                {"optionId": "always", "name": "Always allow", "kind": "allow_always"},
                {"optionId": "reject", "name": "Reject", "kind": "reject_once"},
            ],
        })
        chosen = (r.get("result") or {}).get("outcome", {}).get("optionId", "cancelled")
        ok = chosen in ("allow", "always")
        update(session, {"sessionUpdate": "tool_call_update", "toolCallId": "c1",
                         "status": "completed" if ok else "failed"})
        say(session, ["許可", "の答え: ", chosen, "。", "続けました。"])
    else:
        update(session, {"sessionUpdate": "tool_call", "toolCallId": "c2", "title": "Read notes.txt",
                         "kind": "read", "status": "completed"})
        say(session, ["少しずつ", "返事を", "流して", "います。", "\n\n", "終わりです。"], pause=0.6)
    send({"jsonrpc": "2.0", "id": rid, "result": {"stopReason": "end_turn"}})


def main():
    # ACP is UTF-8 with LF, also where the system's code page says otherwise.
    sys.stdin.reconfigure(encoding="utf-8")
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    for line in sys.stdin:
        try:
            msg = json.loads(line)
        except ValueError:
            continue
        rid, method = msg.get("id"), msg.get("method")
        if method is None and rid in waiting:          # an answer to our request
            replies[rid] = msg
            waiting.pop(rid).set()
        elif method == "initialize":
            send({"jsonrpc": "2.0", "id": rid, "result": {"protocolVersion": 1, "agentCapabilities": {}}})
        elif method == "session/new":
            send({"jsonrpc": "2.0", "id": rid, "result": {"sessionId": "s1"}})
        elif method == "session/prompt":
            threading.Thread(target=prompt, args=(rid, msg.get("params", {})), daemon=True).start()
        elif rid is not None:
            send({"jsonrpc": "2.0", "id": rid, "result": {}})


if __name__ == "__main__":
    main()
