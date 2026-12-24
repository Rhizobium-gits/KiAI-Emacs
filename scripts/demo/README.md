# The demo video

`docs/demo.mp4`, on the home page of the site, is a recording of a
terminal: `kiai auto` takes on two open issues of a small Python
program, and both are merged.

| File | What it is |
|---|---|
| `setup.sh` | Makes the project in `/tmp/kiai-demo/tally`: a program, three tests, two open issues, and a kiAI home of its own |
| `session.txt` | The lines typed, in order |
| `record.py` | Types them into a shell in a pseudo-terminal and writes down what the terminal shows, with its time |
| `demo.cast` | The recording, as it came (asciicast v2), of 2026-12-24 |
| `render.py` | Draws a recording as a video |

Nothing is added to what the terminal showed and nothing is cut from
it. The waits are shortened in the video: a pause longer than 1.2 s
lasts 1.2 s, and the clock under the terminal shows the real time.
The pauses that `session.txt` asks for (`sleep`) are kept whole.

To record it again, with Claude Code, Codex and the model of this
computer set up as the README says:

```sh
sh scripts/demo/setup.sh
python3 -m venv /tmp/kiai-demo/venv
/tmp/kiai-demo/venv/bin/pip install pyte pillow fonttools brotli
/tmp/kiai-demo/venv/bin/python scripts/demo/record.py scripts/demo/demo.cast scripts/demo/session.txt
/tmp/kiai-demo/venv/bin/python scripts/demo/render.py scripts/demo/demo.cast docs/demo.mp4 last.png
```

The picture shown before the video plays, `docs/demo.png`, is one frame
of it (`ffmpeg -ss 41 -i docs/demo.mp4 -frames:v 1 docs/demo.png`).

`render.py` needs ffmpeg, and Fira Mono and Fira Sans as TrueType
files beside it (`fira-mono-400.ttf`, `fira-mono-500.ttf`,
`fira-sans-400.ttf`; fontTools turns the `.woff2` files of
`site/fonts/` into them); a character they lack is drawn with Menlo.

Another run does not go the same way. The run recorded took 19 min
for the two issues, with one round of fixes; a run of the same two
issues just before it took 5 min, with none.
