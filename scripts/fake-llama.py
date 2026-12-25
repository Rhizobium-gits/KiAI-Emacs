#!/usr/bin/env python3
# Copyright (C) 2026 Auralune
#
# This file is not part of GNU Emacs.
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

"""A pretend llama-server, for testing kiAI's local agent without a model.

    python3 fake-llama.py PORT

With PORT 0, it takes a free port.  It says "fake-llama: listening on
PORT" once it listens.

It answers GET /health, and POST /v1/chat/completions with a stream like
llama.cpp's: when the last message is the human's, it calls a tool
(`run` if the request says "run-check", else `write_file`), split over
several chunks; when the last message is a tool result, it answers in
text.  "loop-check" makes it call `memory_search` until kiAI refuses;
"think-check" makes it answer with thinking that ends in </think>;
"late-think-check", with thinking that ends in </think> only after 400
characters.  With FAKE_LLAMA_LOADING=SECONDS, /health answers 503
"Loading model" for that long first, as llama-server does.
"record-check" makes it record a new note with `memory_add` each time,
until kiAI refuses.
"brain-check" makes it search the human's notes with `brain_search`, then
read one with `brain_read`, by the name of an Obsidian link.
"claim-check" makes it `claim` work before it writes; a verifier (the
role kiAI gives it) tries `ls -la`, runs `echo tests-ok` and answers
"VERDICT: FAIL".  "auto-check" plays an autopilot run: it writes
hello.txt, and again when told of problems; its verifier takes two seconds,
and passes it only once it says "fixed"; its judge says merge only once
it says "judged".  A judge asked for its answer with no tools judges the
changes in its task.
A pull request titled "long-review" gets a review of 450 points.
"wander-check" writes hello.txt and leaves __pycache__/hello.pyc behind;
its verifier tries `memory_update`, then looks things up by turns without
end, and answers "VERDICT: PASS" only when the request allows no tools.
A reviewer of a pull request (role pr-reviewer) runs `cat hello.txt`
and suggests changes, naming a path under the home folder; for a
"silent-review" it runs it again and again, and when the request allows
no tools, writes a tool call as text; a "plan-review" tries `ls -a` six
times, runs `cat hello.txt`, and when the request allows no tools,
answers with a plan, and with its verdict only when asked again.
"ramble-check" runs on until the request's max_tokens cuts it off, and
answers "Done: in short." when asked to answer; "runaway-check" runs on
every time.  Without max_tokens they answer "No limit was sent.".
"remix-check" writes hello.txt, and "hello, fixed" when told of problems,
after twelve seconds; a remix of it (its task says "This is a remix")
writes "hello, remixed";
its verifier passes hello.txt once it says "fixed" or "remixed"; the
agent that compares two attempts (role picker) picks B; its judge says
merge.
"remix-answer-check" is a remix-check whose implementer answers the
problems without changing anything; its verifier takes four seconds, and
passes the work once it is told that answer.
"behind-check" writes hello.txt, and when told of conflicts, a version
with the lines from main; its verifier takes a second, and passes it
when hello.txt has no conflict markers; the model asked to resolve the
conflicts (role resolver) only talks about them.  "resolve-check" is the
same, but its resolver, asked again, keeps the lines of both sides of
each conflict.
"redtest-check" first writes hi.txt, which the test command does not
read, and hello.txt when told that the tests fail.
"joined-check" writes hello.txt, and "hello" and "joined" in it when told
that the tests fail; its verifier takes a second and a half, and passes it.
"given-check" writes hello.txt; its verifier passes it if the diff is in
its request and the request allows no tools.
"followup-check" writes hello.txt; its verifier passes it, with a
smaller point after FOLLOW-UP:, and "none"; its judge says merge.
"added-check" adds a line to a.txt and writes hello.txt; its verifier
takes a second and a half, and passes it.
"limit-check" writes hello.txt; the server answers its first check with
the error of a usage limit ("Try again at 7:05 PM"), and the next one
passes it; its judge says merge.
"issue-check" writes bye.txt when the request says "add bye", else
hello.txt; its verifier passes it, and its judge says merge.  Asked to
write kiAI's journal (role journal), it says how many pieces of work
were merged, as the facts say.
Asked to word a lesson from what a check found (role lesson), it answers
with one sentence about hello.txt, the same each time.
"dispute-check" writes hello.txt; its verifier fails it, until it is told
that the implementer answered without changing anything; the implementer
answers the problems without changing anything; its judge says merge.
"fill-check" reads a.txt without end, and says the conversation grows by
1000 tokens with each tool result kiAI has not removed; "spill-check"
reads it too, and the server refuses the request as too long for its
context once three such results are in it; both answer when the request
allows no tools.  For "error-check" the server fails before it streams,
as llama-server does, with one line of JSON and no newline.
The last request body is kept in FAKE_LLAMA_LOG, if that is set.
"""

import json
import os
import re
import sys
import time

STARTED = time.time()
import socketserver
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def chunk(delta=None, finish=None, **extra):
    c = {"object": "chat.completion.chunk",
         "choices": [{"index": 0, "delta": delta or {}, "finish_reason": finish}]}
    c.update(extra)
    return c


ROOM_NOTE = "(kiAI: this tool result was removed to make room"


def kept_tools(messages):
    """How many tool results in MESSAGES kiAI has not removed."""
    return sum(1 for m in messages if m["role"] == "tool" and not m["content"].startswith(ROOM_NOTE))


LIMITED = []

# What the model answers when it is asked to word a lesson.
LESSON = "Whoever changes hello.txt must keep the line that says it was fixed."


def failure(messages, choice):
    """The (status, error) the server answers MESSAGES with, or None."""
    first = next(m["content"] for m in messages if m["role"] == "user")
    if "limit-check" in first and "Role: **verifier**" in first and not LIMITED:
        LIMITED.append(first)
        return 429, {"code": 429, "type": "rate_limit_error",
                     "message": "You've hit your usage limit. Try again at 7:05 PM."}
    if "error-check" in first:
        return 500, {"code": 500, "message": "Loading model", "type": "unavailable_error"}
    if "spill-check" in first and choice != "none" and kept_tools(messages) >= 3:
        n = 70000 + len(messages)
        return 400, {"code": 400, "type": "exceed_context_size_error", "n_prompt_tokens": n, "n_ctx": 65536,
                     "message": f"request ({n} tokens) exceeds the available context size (65536 tokens), "
                                "try increasing it"}
    return None


def usage(messages):
    """How many tokens the conversation MESSAGES takes, by the server's count."""
    first = next(m["content"] for m in messages if m["role"] == "user")
    prompt = 500 + 1000 * kept_tools(messages) if "fill-check" in first else 120
    return {"prompt_tokens": prompt, "completion_tokens": 12, "total_tokens": prompt + 12}


def answer(messages, choice="auto"):
    """The chunks that answer MESSAGES, with the tool_choice CHOICE."""
    last = messages[-1]
    first = next(m["content"] for m in messages if m["role"] == "user")
    tools_done = sum(1 for m in messages if m["role"] == "tool")
    if "fill-check" in first or "spill-check" in first:
        if choice == "none":
            return text_answer(f"Done: I read a.txt {tools_done} times.")
        return tool_call("read_file", json.dumps({"path": "a.txt", "start_line": tools_done % 3 + 1,
                                                  "end_line": tools_done % 3 + 1}), len(messages))
    if "Role: **pr-reviewer**" in first and "plan-review" in first:
        if choice == "none":
            if last["role"] == "user" and last["content"].startswith("That is not a verdict"):
                return text_answer("REVIEW: LOOKS GOOD\nhello.txt says hello, as the description says.")
            return text_answer("Let me run the tests first.")
        command = "ls -a" if tools_done < 6 else "cat hello.txt"
        return tool_call("run", json.dumps({"command": command}), len(messages))
    if "Role: **pr-reviewer**" in first and "long-review" in first:
        # A review longer than a task keeps whole: its verdict is first.
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        points = "".join(f"- Point {i}: hello.txt could say who it greets, and why.\n" for i in range(1, 451))
        return text_answer("REVIEW: CHANGES SUGGESTED\n" + points + "That is all.")
    if "Role: **pr-reviewer**" in first and "silent-review" in first:
        if choice == "none":
            return text_answer("<tool_call>\n<function=read_file>\n<parameter=path>\nhello.txt\n</parameter>\n"
                               "</function>\n</tool_call>")
        return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
    if "Role: **pr-reviewer**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        home = os.path.expanduser("~")
        return text_answer(f"REVIEW: CHANGES SUGGESTED\n- hello.txt:1 says only \"{last['content'].strip()[-6:].strip()}\"; "
                           f"say who it greets.\nChecked in {home}/.kiai/workspaces/x/worktrees/t1.")
    if "Role: **lesson**" in first:
        # Before the rest: its task names the goal of the run it comes from.
        return text_answer(LESSON)
    if "Role: **journal**" in first:
        m = re.search(r"\*\*Merged \((\d+)\)\*\*", first)
        merged = int(m.group(1)) if m else 0
        return text_answer(f"The autopilot merged {merged} pieces of work; nothing waits for a person.")
    if "Role: **resolver**" in first:
        if "resolve-check" in first and last["role"] == "user" and last["content"].startswith("That is not"):
            return text_answer(both_sides(first))
        if "resolve-check" in first:
            return text_answer("Let me read hello.txt first.")
        return text_answer("Both sides added a line to hello.txt: keep both.")
    if "Role: **judge**" in first:
        if choice != "none" and last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        if any(k in first for k in ("dispute-check", "remix-check", "remix-answer-check", "behind-check",
                                    "resolve-check", "redtest-check", "joined-check", "followup-check",
                                    "issue-check", "added-check", "limit-check")):
            return text_answer("MERGE: YES\nIt does what the issue asks.")
        # With no tools it judges the changes in its task.
        seen = first if choice == "none" else last["content"]
        if "+hello, fixed, judged" in seen or (choice != "none" and "judged" in seen):
            return text_answer("MERGE: YES\nIt does what the issue asks.")
        return text_answer("MERGE: NO\nhello.txt does not say it was judged.")
    if "given-check" in first and "Role: **verifier**" in first:
        # Handed the diff, it answers at once: it has no tools to call.
        ok = choice == "none" and "+++ b/hello.txt" in first
        return text_answer("VERDICT: PASS\nThe diff adds hello.txt." if ok
                           else "VERDICT: FAIL\nThe diff is not in the request, or tools are.")
    if "followup-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        return text_answer("VERDICT: PASS\nhello.txt is there.\n\nFOLLOW-UP:\n- say who hello.txt greets\n- none")
    if "followup-check" in first and last["role"] == "user":
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello\n"}), len(messages))
    if "limit-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        return text_answer("VERDICT: PASS\nhello.txt says hello.")
    if "limit-check" in first and last["role"] == "user":
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello\n"}), len(messages))
    if "added-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            time.sleep(1.5)
            return tool_call("run", json.dumps({"command": "cat a.txt"}), len(messages))
        return text_answer("VERDICT: PASS\na.txt has the line.")
    if "added-check" in first and last["role"] == "user":
        return tool_call("write_file", json.dumps({"path": "a.txt", "content": "one\nfrom the work\n"}), len(messages))
    if "added-check" in first and last["role"] == "tool" and tools_done == 1:
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello\n"}), len(messages))
    if "issue-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat a.txt"}), len(messages))
        return text_answer("VERDICT: PASS\nThe file is there.")
    if "issue-check" in first and last["role"] == "user":
        name = "bye" if "add bye" in first else "hello"
        return tool_call("write_file", json.dumps({"path": f"{name}.txt", "content": f"{name}\n"}), len(messages))
    if "redtest-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        return text_answer("VERDICT: PASS\nhello.txt is there.")
    if "redtest-check" in first and last["role"] == "user":
        path = "hello.txt" if "so that the tests pass" in last["content"] else "hi.txt"
        return tool_call("write_file", json.dumps({"path": path, "content": "hello\n"}), len(messages))
    if "joined-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            time.sleep(1.5)
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        return text_answer("VERDICT: PASS\nhello.txt is there.")
    if "joined-check" in first and last["role"] == "user":
        content = "hello\njoined\n" if "so that the tests pass" in last["content"] else "hello\n"
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": content}), len(messages))
    if "dispute-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        if "without changing anything" in first:
            return text_answer("VERDICT: PASS\nThe answer is right: hello.txt is as asked.")
        return text_answer("VERDICT: FAIL\nhello.txt should say more.")
    if "dispute-check" in first and last["role"] == "user":
        if "found problems" in last["content"]:
            return text_answer("hello.txt is right as it is: the goal asks for hello and nothing more, so there is nothing to change.")
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello\n"}), len(messages))
    if "wander-check" in first and "Role: **verifier**" in first:
        if choice == "none":
            return text_answer("VERDICT: PASS\nhello.txt is there.")
        if tools_done == 0:
            return tool_call("memory_update", json.dumps({"id": "I1", "status": "resolved"}), len(messages))
        name = ["memory_search", "task_list", "project_brief"][tools_done % 3]
        return tool_call(name, json.dumps({"query": "hello"} if name == "memory_search" else {}), len(messages))
    if "wander-check" in first and last["role"] == "user":
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello\n"}), len(messages))
    if "wander-check" in first and tools_done == 1:
        return tool_call("write_file", json.dumps({"path": "__pycache__/hello.pyc", "content": "built\n"}),
                         len(messages))
    if ("behind-check" in first or "resolve-check" in first) and "Role: **verifier**" in first:
        if last["role"] == "user":
            time.sleep(1.5)
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        ok = "<<<<<<<" not in last["content"]
        return text_answer("VERDICT: PASS\nNo conflict markers." if ok else "VERDICT: FAIL\nConflict markers.")
    if "resolve-check" in first and last["role"] == "user":
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello\n"}), len(messages))
    if "behind-check" in first and last["role"] == "user":
        content = "hello\nhi from main\nbye from main\n" if "conflicts with yours" in last["content"] else "hello\n"
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": content}), len(messages))
    if "Role: **picker**" in first:
        return text_answer("PICK: B\nB does what the issue asks, and A does too, but B says more.")
    if "remix-answer-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        time.sleep(4)
        good = "without changing anything" in first or "remixed" in last["content"]
        return text_answer("VERDICT: PASS\nhello.txt is right." if good else "VERDICT: FAIL\nhello.txt says too little.")
    if "remix-answer-check" in first and last["role"] == "user" and "Role: **judge**" not in first:
        if "This is a remix" in first:
            return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello, remixed\n"}),
                             len(messages))
        if "found problems" in last["content"]:
            return text_answer("hello.txt is right as it is: the goal asks for hello and nothing more.")
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello\n"}), len(messages))
    if "remix-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        good = "fixed" in last["content"] or "remixed" in last["content"]
        return text_answer("VERDICT: PASS\nhello.txt is right." if good else "VERDICT: FAIL\nhello.txt says too little.")
    if "remix-check" in first and last["role"] == "user" and "Role: **judge**" not in first:
        if "This is a remix" in first:
            content = "hello, remixed\n"
        elif "found problems" in last["content"]:
            # Long enough that a remix passes its check first, even on a
            # slow runner of MS-Windows.
            time.sleep(12)
            content = "hello, fixed\n"
        else:
            content = "hello\n"
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": content}), len(messages))
    if "auto-check" in first and "Role: **verifier**" in first:
        if last["role"] == "user":
            return tool_call("run", json.dumps({"command": "cat hello.txt"}), len(messages))
        time.sleep(2)
        verdict = "VERDICT: PASS\nhello.txt is fixed." if "fixed" in last["content"] else "VERDICT: FAIL\nhello.txt is not fixed yet."
        return text_answer(verdict)
    if "auto-check" in first and last["role"] == "user":
        if "judge (task" in last["content"]:
            content = "hello, fixed, judged\n"
        elif "found problems" in last["content"]:
            content = "hello, fixed\n"
        else:
            content = "hello\n"
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": content}), len(messages))
    if "loop-check" in first and not (last["role"] == "tool" and "Not run" in last["content"]):
        # A model stuck on one tool: kiAI must stop it.
        args = json.dumps({"query": "anything"})
        return [chunk({"role": "assistant", "tool_calls": [{"index": 0, "id": f"call-{len(messages)}", "type": "function",
                                                             "function": {"name": "memory_search", "arguments": args}}]}),
                chunk(finish="tool_calls")]
    if "record-check" in first and not (last["role"] == "tool" and "Not run" in last["content"]):
        # A model that records without end, each time something new, by
        # turns adding and updating.
        if tools_done % 2 == 1:
            return tool_call("memory_update", json.dumps({"id": "N1", "append": f"More at {len(messages)}."}),
                             len(messages))
        return tool_call("memory_add", json.dumps({"kind": "note", "title": f"note {len(messages)}",
                                                    "body": "Something I noticed."}), len(messages))
    if "late-think-check" in first and last["role"] == "user":
        # Thinking that ends with </think> only after 400 characters, when
        # kiAI has begun to show it as the answer.
        thought = "I should look at the sort key first. " * 15
        return [chunk({"role": "assistant", "content": thought[:200]}), chunk({"content": thought[200:450]}),
                chunk({"content": thought[450:] + "So the fix is there.</thi"}),
                chunk({"content": "nk>Done: the bug"}), chunk({"content": " is in the sort key."}),
                chunk(finish="stop")]
    if "think-check" in first and last["role"] == "user":
        # Thinking the server did not separate, ended by </think>.
        return [chunk({"role": "assistant", "content": "I should look first."}),
                chunk({"content": " Then answer.</think>Done: "}), chunk({"content": "the work is finished."}),
                chunk(finish="stop")]
    if "brain-check" in first and tools_done == 0:
        return tool_call("brain_search", json.dumps({"query": "発酵 温度"}), len(messages))
    if "brain-check" in first and tools_done == 1:
        return tool_call("brain_read", json.dumps({"note": "[[Sourdough|my bread]]"}), len(messages))
    if "Role: **verifier**" in first:
        if tools_done == 0:
            return tool_call("run", json.dumps({"command": "ls -la"}), len(messages))
        if tools_done == 1:
            return tool_call("run", json.dumps({"command": "echo tests-ok"}), len(messages))
        return [chunk({"role": "assistant", "content": "VERDICT: FAIL\nhello.txt has no test."}), chunk(finish="stop")]
    if "claim-check" in first and tools_done == 0:
        return tool_call("claim", json.dumps({"what": "the docs for hello.txt"}), len(messages))
    if "claim-check" in first and tools_done == 1:
        return tool_call("write_file", json.dumps({"path": "hello.txt", "content": "hello from the local model\n"}),
                         len(messages))
    if last["role"] == "tool":
        text = "Not allowed, so I stopped." if "not allow" in last["content"] else "Done: the work is finished."
        half = len(text) // 2
        return [chunk({"role": "assistant", "reasoning_content": "Checking the result."}),
                chunk({"content": text[:half]}), chunk({"content": text[half:]}), chunk(finish="stop")]
    if "run-check" in last["content"]:
        name, args = "run", json.dumps({"command": "echo checked"})
    else:
        name, args = "write_file", json.dumps({"path": "hello.txt", "content": "hello from the local model\n"})
    return tool_call(name, args, len(messages))


def both_sides(prompt):
    """A resolver's answer to PROMPT: each conflict keeps the lines of both sides."""
    out = []
    for n, block in re.findall(r"## Conflict (\d+), in [^\n]*\n.*?The conflict:\n```\n(.*?)```", prompt, re.S):
        lines = [l for l in block.splitlines(True)
                 if not l.startswith(("<<<<<<<", "=======", ">>>>>>>", "|||||||"))]
        out.append(f"=== RESOLVED {n}\n{''.join(lines)}=== END")
    return "\n\n".join(out)


def text_answer(text):
    """An answer in text."""
    return [chunk({"role": "assistant", "content": text}), chunk(finish="stop")]


def tool_call(name, args, n):
    """Call N, of the tool NAME with ARGS, split over chunks as llama.cpp does."""
    cut = len(args) // 2
    return [chunk({"role": "assistant", "tool_calls": [{"index": 0, "id": f"call-{n}", "type": "function",
                                                         "function": {"name": name, "arguments": args[:cut]}}]}),
            chunk({"tool_calls": [{"index": 0, "function": {"arguments": args[cut:]}}]}),
            chunk(finish="tool_calls")]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        loading = time.time() - STARTED < float(os.environ.get("FAKE_LLAMA_LOADING", "0"))
        if self.path != "/health":
            code, body = 404, b"{}"
        elif loading:
            code, body = 503, json.dumps({"error": {"code": 503, "message": "Loading model"}}).encode()
        else:
            code, body = 200, json.dumps({"status": "ok"}).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if os.environ.get("FAKE_LLAMA_LOG"):
            with open(os.environ["FAKE_LLAMA_LOG"], "w", encoding="utf-8") as f:
                json.dump(req, f)
        # Sent no tools, the model can only answer in text.
        choice = req.get("tool_choice", "auto") if req.get("tools") else "none"
        fail = failure(req["messages"], choice)
        if fail:
            body = json.dumps({"error": fail[1]}).encode()
            self.send_response(fail[0])
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.end_headers()
        first = next(m["content"] for m in req["messages"] if m["role"] == "user")
        last = req["messages"][-1]["content"] or ""
        if ("ramble-check" in first and not last.startswith("Your reply ran past")) or "runaway-check" in first:
            if req.get("max_tokens"):
                chunks = [chunk({"role": "assistant", "content": "Let me look at it once more. " * 40}),
                          chunk(finish="length")]
            else:
                chunks = text_answer("No limit was sent.")
        elif "ramble-check" in first:
            chunks = text_answer("Done: in short.")
        else:
            chunks = answer(req["messages"], choice)
        chunks.append(chunk(usage=usage(req["messages"]),
                            timings={"prompt_n": 120, "prompt_ms": 300.0, "predicted_n": 12, "predicted_ms": 400.0}))
        for c in chunks:
            self.wfile.write(b"data: " + json.dumps(c).encode() + b"\n\n")
            self.wfile.flush()
        self.wfile.write(b"data: [DONE]\n\n")


class Server(ThreadingHTTPServer):
    def server_bind(self):
        # Not HTTPServer's: it looks up the host's name, which can take
        # half a minute where name lookups are slow (GitHub's macOS).
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]


if __name__ == "__main__":
    server = Server(("127.0.0.1", int(sys.argv[1])), Handler)
    print("fake-llama: listening on %d" % server.server_port, flush=True)
    server.serve_forever()
