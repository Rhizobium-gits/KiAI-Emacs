"""Draw an asciicast as a video.

    render.py IN.cast OUT.mp4 [POSTER.png]

The terminal's text is drawn as recorded.  Waits are shortened: a pause
longer than CAP seconds lasts CAP seconds in the video, and the bar
under the terminal shows the real time since the recording began, so a
shortened wait is seen as a jump of that clock.  The waits that the
recording marked (time to read the screen) are kept whole.
"""
import json, os, subprocess, sys
import pyte
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
CAP = float(os.environ.get("CAP", "1.2"))
FPS = 20
SIZE = 20
PAD = 26
BAR = 44
BG, FG, DIM = (24, 26, 31), (222, 226, 230), (132, 140, 150)
ACCENT = (88, 131, 155)
PALETTE = {"black": (60, 64, 72), "red": (224, 108, 117), "green": (152, 195, 121), "brown": (229, 192, 123),
           "blue": (97, 175, 239), "magenta": (198, 120, 221), "cyan": (86, 182, 194), "white": (222, 226, 230),
           "brightblack": (110, 118, 129), "brightred": (240, 130, 140), "brightgreen": (170, 215, 140),
           "brightbrown": (240, 210, 140), "brightblue": (120, 190, 250), "brightmagenta": (215, 140, 235),
           "brightcyan": (110, 200, 210), "brightwhite": (255, 255, 255)}

mono = ImageFont.truetype(os.path.join(HERE, "fira-mono-400.ttf"), SIZE)
bold = ImageFont.truetype(os.path.join(HERE, "fira-mono-500.ttf"), SIZE)
sans = ImageFont.truetype(os.path.join(HERE, "fira-sans-400.ttf"), 18)
fallback = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", SIZE - 1)
have = set()
from fontTools.ttLib import TTFont
have = set(TTFont(os.path.join(HERE, "fira-mono-400.ttf")).getBestCmap())

lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
head = json.loads(lines[0])
events = [json.loads(l) for l in lines[1:]]
COLS, ROWS = head["width"], head["height"]
CW = round(mono.getlength("M"))
CH = round(SIZE * 1.42)
W = (COLS * CW + 2 * PAD + 1) // 2 * 2
H = (ROWS * CH + 2 * PAD + BAR + 1) // 2 * 2

screen = pyte.Screen(COLS, ROWS)
stream = pyte.Stream(screen)


def color(name, default):
    if name == "default":
        return default
    if name in PALETTE:
        return PALETTE[name]
    if len(name) == 6:
        try:
            rgb = tuple(int(name[i:i + 2], 16) for i in (0, 2, 4))
            if default == FG and 0.3 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2] < 110:
                rgb = tuple(min(255, 110 + c * 145 // 255) for c in rgb)   # legible on the dark ground
            return rgb
        except ValueError:
            pass
    return default


def clock(s):
    s = int(s)
    return f"{s // 60}:{s % 60:02d}"


def frame(real, cursor_on=True):
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    for y in range(ROWS):
        row = screen.buffer[y]
        for x in range(COLS):
            c = row[x]
            fg, bg = color(c.fg, FG), color(c.bg, BG)
            if c.reverse:
                fg, bg = bg, fg
            px, py = PAD + x * CW, PAD + y * CH
            if bg != BG:
                d.rectangle([px, py, px + CW, py + CH], fill=bg)
            ch = c.data
            if ch and ch != " ":
                f = (bold if c.bold else mono) if ord(ch[0]) in have else fallback
                d.text((px, py + 3), ch, font=f, fill=fg)
    if cursor_on and not screen.cursor.hidden:
        px, py = PAD + screen.cursor.x * CW, PAD + screen.cursor.y * CH
        d.rectangle([px, py + 2, px + CW - 1, py + CH - 2], fill=(150, 158, 168))
    top = H - BAR
    d.rectangle([0, top, W, H], fill=(16, 17, 21))
    d.text((PAD, top + 12), "kiAI Emacs", font=sans, fill=DIM)
    label = f"real time {clock(real)}"
    d.text((W - PAD - sans.getlength(label), top + 12), label, font=sans, fill=FG)
    return im


out = sys.argv[2]
ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                       "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "24",
                       "-pix_fmt", "yuv420p", "-movflags", "+faststart", out], stdin=subprocess.PIPE)
video = 0.0     # seconds of video written
prev = 0.0      # real time of the event before


def hold(seconds, real_from, real_to):
    """Write SECONDS of video; the clock runs from REAL_FROM to REAL_TO."""
    global video
    n = max(1, round(seconds * FPS))
    still = None
    for i in range(n):
        real = real_from + (real_to - real_from) * (i + 1) / n
        if still is None or int(real) != still[0]:
            still = (int(real), frame(real).tobytes())
        ff.stdin.write(still[1])
    video += n / FPS


for t, kind, data in events:
    if kind == "m":             # a wait to keep whole: time to read the screen
        hold(t - prev, prev, t)
        prev = t
        continue
    if kind != "o":
        continue
    gap = t - prev
    if gap > 0.03:
        hold(min(gap, CAP), prev, t)
    stream.feed(data)
    prev = t
hold(2.5, prev, prev)
if len(sys.argv) > 3:
    frame(prev).save(sys.argv[3])
ff.stdin.close()
ff.wait()
print(f"{out}: {video:.1f} s of video for {prev:.0f} s of real time, {W}x{H}")
