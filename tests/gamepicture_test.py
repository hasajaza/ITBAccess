"""The game's own frame, from Lua's memory reads to the companion's digits.

Real screenshots of his stand in for the frame. gamepicture.lua runs whole,
against a made-up process memory laid out as the loader's source says; the
file it writes is then read by the real functions of speak.ps1, when a
PowerShell with System.Drawing is here (7.2 with libgdiplus).
"""
import base64
import io
import os
import shutil
import struct
import subprocess
import sys

from lupa import lua51
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.join(HERE, "..", "work", "ITB_Speech")
with open(os.path.join(WORK, "scripts", "gamepicture.lua"), encoding="utf-8") as h:
    MODULE = h.read()
with open(os.path.join(WORK, "scripts", "init.lua"), encoding="utf-8") as h:
    INIT = h.read()
TMP = "/tmp/gamepicture_test"
FAILED = []


def check(label, ok, detail=""):
    print("  %s %s%s" % ("ok  " if ok else "FAIL", label,
                         "" if ok else " - " + str(detail)))
    if not ok:
        FAILED.append(label)


OBJ, PIX = 0x00A01000, 0x90000000      # the pixels above 2 GB, on purpose


class Game:
    """The Lua side, with a frame in its memory."""

    def __init__(self, img, screen=None, spoil=None, route="obj"):
        shutil.rmtree(TMP, ignore_errors=True)
        os.makedirs(os.path.join(TMP, "mods", "ITB_Speech"))
        self.img = img.convert("RGBA")
        self.raw = self.img.tobytes()
        w, h = self.img.size
        head = struct.pack("<IIQii", PIX, 0, 7, w, h)
        if spoil == "size":
            head = struct.pack("<IIQii", PIX, 0, 7, w + 1, h)
        self.reads = []

        def rint(at):
            at = int(at) % 2 ** 32
            if OBJ <= at < OBJ + 24:
                return struct.unpack_from("<i", head, at - OBJ)[0]
            if at == 0x00B00004:
                return OBJ
            if PIX <= at < PIX + len(self.raw):
                self.reads.append(at)
                return struct.unpack_from("<i", self.raw, at - PIX)[0]
            return 0

        def bad(at, size):
            at = int(at)
            ok = (at == OBJ or (at == PIX and at + size <= PIX + len(self.raw)
                                and spoil != "pixels"))
            return not ok

        L = self.L = lua51.LuaRuntime(unpack_returned_tuples=True)
        g = L.globals()
        g.rint, g.bad, g.W, g.H = rint, bad, w, h
        g.SX, g.SY = screen or (w, h)
        g.ROOT, g.OBJADDR = TMP + "/", OBJ if route == "obj" else 5
        L.execute(r"""
            logged, hooks, puts = {}, {}, 0
            function LOG(s) logged[#logged+1] = s end
            function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end
            function ScreenSizeX() return SX end
            function ScreenSizeY() return SY end
            local open = io.open
            io = { open = function(p, m) return open(ROOT .. p, m) end }
            modApi = { scheduleHook = function(_, ms, f) hooks[#hooks+1] = f end }
            shot = { w = function() return W end, h = function() return H end }
            setmetatable(shot, { __tostring = function() return "userdata: 00B00000" end })
            sdl = { screenshot = function() return shot end }
            memedit = {}
            ITBMemProbe = { openDll = function()
                return { debug = { getAddrInt = function(a) return rint(a) end,
                    isAddrNotPointer = function(a, n) return bad(a, n) end,
                    getObjAddr = function() return OBJADDR end } },
                    function() puts = puts + 1 end end }
        """)
        L.execute(MODULE)

    def ask(self, boxes):
        t = self.L.table_from([self.L.table_from(b) for b in boxes])
        return self.L.eval("""function(b)
            local out, n = nil, 0
            ITBPicture.ask(b, function(note) out, n = note, n + 1 end)
            local now = hooks hooks = {}
            for _, f in ipairs(now) do f() end
            return out, n end""")(t)

    def log(self):
        return list(self.L.eval("logged").values())


def screen(name):
    return Image.open(os.path.join("/mnt/user-data/uploads", name)).convert("RGB")


def bitmap(note):
    name = note.split("|")[0]
    with open(os.path.join(TMP, "mods", "ITB_Speech", name)) as h:
        return base64.b64decode(h.read())


print("gamepicture_test: out of memory and into a bitmap")
import random
rnd = random.Random(4)
img = Image.new("RGB", (301, 203))
img.putdata([(rnd.randrange(256), rnd.randrange(256), rnd.randrange(256))
             for _ in range(301 * 203)])
G = Game(img)
note, calls = G.ask([(20, 10, 50, 30), (0, 0, 10, 5), (290, 195, 11, 8)])
check("answered once", calls == 1 and note, (note, G.log()))
print("       | " + note)
print("       | " + G.log()[-1])
name, size, boxes = note.split("|")
boxes = [tuple(int(v) for v in b.split(",")) for b in boxes.split(";")]
got = Image.open(io.BytesIO(bitmap(note)))
got.load()
check("a whole bitmap, padded to four", got.mode == "RGB" and got.size[0] % 4 == 0)
row, same = 0, True
for x, y, w, h in boxes:
    same = same and (got.crop((0, row, w, row + h)).tobytes()
                     == img.crop((x, y, x + w, y + h)).tobytes())
    row += h
check("every pixel is the frame's own, the right way up and the right colour",
      same and row == got.size[1])
check("a box at the edge is cut to the frame", boxes[1][:2] == (0, 0)
      and boxes[2][0] + boxes[2][2] == 301 and boxes[2][1] + boxes[2][3] == 203)
check("memedit was put back", G.L.eval("puts") == 1)
G.ask([(0, 0, 9, 9)])
check("...and is not opened again", G.L.eval("puts") == 1)
names = {G.ask([(0, 0, 9, 9)])[0].split("|")[0] for _ in range(20)}
check("the files are used in turn", len(names) == 6, names)

print("gamepicture_test: what stops it")
G = Game(img, route="hand")
check("the address is also found by hand", G.ask([(0, 0, 9, 9)])[0], G.log())
for spoil, word in (("size", "size"), ("pixels", "cannot be read")):
    G = Game(img, spoil=spoil)
    note, calls = G.ask([(0, 0, 9, 9)])
    check("a wrong %s: nothing is read" % spoil, note is None and calls == 1
          and not G.reads and word in G.log()[-1], G.log()[-1:])
for _ in range(2):
    G.ask([(0, 0, 9, 9)])
check("three failures and it is not offered again",
      G.L.eval("ITBPicture.usable()") is False)
G = Game(Image.new("RGB", (900, 700)))
check("a box the size of the screen is refused",
      G.ask([(0, 0, 900, 700)])[0] is None and not G.reads)

print("gamepicture_test: when it is used")


def part(start, end):
    a = INIT.index(start)
    return INIT[a:INIT.index(end, a)]


def speech(answers, usable=True):
    """The real request code of init.lua against a companion that answers."""
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    g = L.globals()
    logs, sent = [], []

    def write(flag, payload):
        sent.append(flag)
        if flag != "v" and answers:
            for line in answers.pop(0):
                logs.append("23:00:%02d.%03d  %s" % (len(logs), len(logs), line))
        return True

    g.pywrite, g.USABLE = write, usable
    g.pylines = lambda: "\n".join(logs) + "\n"
    L.execute(r"""
        said, logged, hooks = {}, {}, {}
        function LOG(s) logged[#logged+1] = s end
        function LOGF(f, ...) logged[#logged+1] = string.format(f, ...) end
        function ScreenSizeX() return 1536 end
        function ScreenSizeY() return 961 end
        io = { open = function() local t = pylines() return {
            lines = function() return t:gmatch("[^\n]+") end,
            close = function() end } end }
        modApi = { scheduleHook = function(_, ms, f) hooks[#hooks+1] = f end }
        ITBSpeech = { say = function(t) said[#said+1] = t end,
            shotPoint = function(x, y) return x * .8, y * .8 end }
        ITBPicture = { usable = function() return USABLE end,
            ask = function(b, f) f(USABLE and "note" or nil) end }
        local writeLine = pywrite
        function run() for i = 1, 60 do local now = hooks hooks = {}
            for _, f in ipairs(now) do f() end end end
    """ + "\n" + part("local function lastOcrLine()", "\n--[[\n\tunit, 1.69.0")
        + part("function ITBSpeech.readRegionAsk(", "function ITBSpeech.readRegionAndSay")
        + part("local function lastPipsLine()", "\n--[[\n\t2.13.52: IS THE GAME")
        + part("local function lastFullscreenLine()", "function ITBSpeech.readReputation")
        + part("function ITBSpeech.readRegion(", "function ITBSpeech.click("))
    return L, sent


BLACK = ["OCR: the brightest pixel in that box is 0 of 255 - the screen could "
         "not be captured, so nothing was read", "OCR: read ''"]
PBLACK = ["PIPS: the brightest pixel on any of those 1 line(s) is 0 of 255 - "
          "the screen could not be captured, so no pip was read",
          "PIPS: a program is running full screen (state 2)", "PIPS: blank"]
ASK = """got, n = "none", 0
    ITBSpeech.readRegionAsk(1, 2, 30, 20, true, function(v) got, n = v, n + 1 end) run()"""
PIPS = """pips, n = "none", 0
    ITBSpeech.readPips({ { 10, 10, 50, 10 } }, function(v) pips, n = v, n + 1 end) run()"""

L, sent = speech([["OCR: read '5'"]])
L.execute(ASK)
check("a desktop that can be read is read as it always was",
      sent == ["r"] and L.eval("got") == "5" and L.eval("n") == 1, sent)
L, sent = speech([BLACK, ["OCR: read '5'"], ["PIPS: 1,0,1"], ["OCR: read '7'"]])
L.execute(ASK)
check("a black one is asked again from the game's frame, and answered once",
      sent == ["r", "v", "r"] and L.eval("got") == "5" and L.eval("n") == 1, sent)
check("and he is not told the screen could not be captured",
      L.eval("ITBSpeech.blankTail()") == "")
L.execute(PIPS)
L.execute(ASK)
check("after that every request goes there at once",
      sent[3:] == ["v", "l", "v", "r"] and L.eval("pips[1].power") == 1
      and L.eval("got") == "7", sent)
L, sent = speech([PBLACK, ["PIPS: 2,1,0@p20:p40:s60"]])
L.execute(PIPS)
check("the pips the same", sent == ["l", "v", "l"] and L.eval("pips[1].power") == 2
      and L.eval("n") == 1, sent)
L, sent = speech([BLACK, BLACK, ["OCR: read '3'"]])
L.execute(ASK)
check("both black: one empty answer, and the reason", L.eval("got") == ""
      and L.eval("n") == 1 and "could not capture" in L.eval("ITBSpeech.blankTail()"),
      (sent, L.eval("got")))
L.execute(ASK)
check("...and no going round in circles", sent == ["r", "v", "r", "r"], sent)
L, sent = speech([BLACK], usable=False)
L.execute(ASK)
check("without memedit it is exactly as before", sent == ["r"]
      and L.eval("got") == "" and L.eval("n") == 1, sent)
L, sent = speech([BLACK, ["OCR: read '5'"], ["FULLSCREEN: no - x"], ["OCR: read '6'"]])
L.execute(ASK)
L.execute("ITBSpeech.askFullscreen(function() end) run()")
L.execute(ASK)
check("back in a window the desktop is used again",
      sent == ["r", "v", "r", "f", "r"] and L.eval("got") == "6", sent)
L, sent = speech([["COLOURS: 1=000000/000000 2=000000/000000"],
                  ["COLOURS: 1=0000FF/0000FF 2=FF0000/FF0000"]])
L.execute("ITBSpeech.readColours({{5,5},{9,9}}, function(c) cols = c end) run()")
check("colours: all black is asked again", sent == ["o", "v", "o"]
      and L.eval("cols[1].avg[3]") == 255, sent)
L, sent = speech([["COLOURS: 1=000000/000000 2=000100/000100"]])
L.execute("ITBSpeech.readColours({{5,5},{9,9}}, function(c) cols = c end) run()")
check("...one that is only dark is not", sent == ["o"], sent)
L, sent = speech([["box: blank - the screen could not be captured"],
                  ["box: (1,2) 3x4 bright 0.0% -> tips off"]])
L.execute("ITBSpeech.readBox(1, 2, 3, 4, 50, 'on', 'off') run()")
check("the tips box: asked again, and Lua says nothing over it",
      sent == ["k", "v", "k"] and L.eval("#said") == 0, sent)

print("gamepicture_test: read by the companion itself")
PWSH = "/opt/pwsh72/pwsh"
SHOTS = "/mnt/user-data/uploads"
if not os.access(PWSH, os.X_OK) or not os.path.isdir(SHOTS):
    print("  SKIP - needs PowerShell 7.2 with libgdiplus and his screenshots")
else:
    DRIVER = os.path.join(TMP + "_ps", "drive.ps1")
    os.makedirs(os.path.dirname(DRIVER), exist_ok=True)
    with open(DRIVER, "w") as h:
        h.write(r'''
$src = (Get-Content -Raw $args[0]) -replace 'Add-Type -AssemblyName System.Runtime.WindowsRuntime', ''
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    . ([scriptblock]::Create($f.Extent.Text)) }
foreach ($a in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $args[0].Left.Extent.Text -match 'digit' }, $false)) {
    . ([scriptblock]::Create($a.Extent.Text)) }
$root = $args[1]
function Write-Log([string]$m) { Write-Output "LOG $m" | Out-Host }
function Get-BlankReason() { 'black' }
function GetWindowInfo() { $n = $args2 -split ','; @{ OriginX = [double]$n[0]; OriginY = [double]$n[1]; Width = [double]$n[2]; Height = [double]$n[3] } }
$args2 = $args[2]
foreach ($line in (Get-Content $args[3])) {
    $flag, $payload = $line -split "`t", 2
    switch ($flag) {
        'v' { Load-Picture $payload }
        'r' { DoReadRegion $payload; Clear-Picture }
        'l' { DoPips $payload; Clear-Picture }
        'o' { DoColours $payload; Clear-Picture }
        'k' { DoReadBox $payload; Clear-Picture }
    }
}
''')

    PIXELS = DRIVER + ".pixels.ps1"
    with open(DRIVER) as h:
        body = h.read()
    with open(PIXELS, "w") as h:
        h.write(body.split("foreach ($line in")[0] + r"""
Load-Picture $args[3]
$n = $args[4] -split ','
$b = Get-Grab ([int]$n[0]) ([int]$n[1]) ([int]$n[2]) ([int]$n[3]) (GetWindowInfo)
$b.Save($args[5], [System.Drawing.Imaging.ImageFormat]::Png)
""")

    def companion(window, lines):
        with open(DRIVER + ".in", "w") as h:
            h.write("\n".join("\t".join(x) for x in lines) + "\n")
        p = subprocess.run([PWSH, "-NoProfile", "-File", DRIVER,
                            os.path.join(WORK, "speak.ps1"),
                            os.path.join(TMP, "mods", "ITB_Speech"),
                            window, DRIVER + ".in"],
                           capture_output=True, text=True, timeout=110)
        return p.stdout + p.stderr

    # The figures are the ones in the pictures. His display scalings are
    # 100, 125 and 150 per cent: the frame is that much smaller than the
    # screen it is shown on.
    KNOWN = {"48579e10-screen_190200.png": (4, 0),
             "bf4e6ebc-screen_231714.png": (0, 1),
             "5858a37a-screen_140701.png": (3, 0),
             "3909dc6f-screen_081232.png": (7, 0),
             "f88f2f58-screen_185014.png": (2, 1)}
    # Where his own log says the pip lines fell on a 1920x1080 screen.
    PIPS15 = [(800, 397, 1280, 397),
              (850, 718, 990, 718),
              (1106, 718, 1245, 718),
              (850, 793, 990, 793),
              (1106, 793, 1245, 793),
              (850, 654, 980, 654),
              (1100, 654, 1240, 654),
              (850, 508, 980, 508),
              (1100, 508, 1240, 508),
              (860, 354, 964, 354),
              (860, 373, 964, 373),
              (1120, 354, 1226, 354),
              (1120, 373, 1226, 373),
              (1120, 414, 1226, 414)]
    MECH = ("48579e10-screen_190200.png", "bf4e6ebc-screen_231714.png",
            "f88f2f58-screen_185014.png")
    # "desktop" is what Windows shows and the companion has always copied:
    # the small frame stretched over the screen. Read at the screen's own
    # size, it is what the game's own frame has to agree with.
    first = None
    for fw, fh, desktop in ((1920, 1080, None), (1920, 1080, (1536, 864)),
                            (1536, 864, None), (1920, 1080, (1280, 720)),
                            (1280, 720, None)):
        what = ("a %dx%d frame, " % (desktop or (fw, fh))
                + ("as the desktop shows it" if desktop else "from the game"))
        s = fw / 1920.0
        lines, want, ask = [], [], []
        for name, figures in KNOWN.items():
            img = screen(name).resize(desktop or (fw, fh), Image.LANCZOS)
            if desktop:
                img = img.resize((fw, fh), Image.BILINEAR)
            G = Game(img)
            for n, b in enumerate(((352, 12, 168, 48), (560, 12, 150, 48))):
                b = [int(round(v * s)) for v in b]
                note, _ = G.ask([b])
                keep = "picture%d.txt" % (100 + len(want))
                shutil.copy(os.path.join(TMP, "mods", "ITB_Speech",
                                         note.split("|")[0]),
                            DRIVER + "." + keep)
                ask += [("v", keep + "|" + note.split("|", 1)[1]),
                        ("r", ",".join(map(str, b))
                         + ",%d,%d,digits,quiet" % (fw, fh))]
                want.append(str(figures[n]))
            if name in MECH:
                use = [[int(round(v * s)) for v in l] for l in PIPS15]
                boxes = [(min(a, c), min(b, d), abs(c - a) + 1, abs(d - b) + 1)
                         for a, b, c, d in use]
                note, _ = G.ask(boxes)
                keep = "picture%d.txt" % (200 + len(lines))
                shutil.copy(os.path.join(TMP, "mods", "ITB_Speech",
                                         note.split("|")[0]),
                            DRIVER + "." + keep)
                lines.append(name)
                ask += [("v", keep + "|" + note.split("|", 1)[1]),
                        ("l", "%d,%d,%d," % (fw, fh, len(use)) + ",".join(
                            str(v) for l in use for v in l))]
        for f in os.listdir(os.path.dirname(DRIVER)):
            if ".picture" in f:
                shutil.move(os.path.join(os.path.dirname(DRIVER), f),
                            os.path.join(TMP, "mods", "ITB_Speech",
                                         f.split("drive.ps1.")[1]))
        out = companion("0,0,1920,1080", ask)
        if "-v" in sys.argv:
            print(out)
        import re
        got = re.findall(r"OCR: read '(.*?)'", out)
        check(what + ": reputation and cores of five screens",
              got == want, (got, want))
        pips = [re.sub(r"@[^|]*", "", x)
                for x in re.findall(r"PIPS: (\d[^\n]*)", out)]
        print("       | " + "\n       | ".join(pips))
        if desktop:
            first = pips
        elif first and fw == 1280:
            # At 1536 one line lies exactly between two rows of pixels and
            # its colour on the edge of a class; the pixels are compared
            # below instead.
            check(what + ": the pips the desktop would have given",
                  len(pips) == 3 and pips == first, (pips, first))

    from PIL import ImageChops
    for fw, fh, ox, oy, ww, wh in ((1536, 864, 0, 0, 1920, 1080),
                                   (1280, 720, 0, 0, 1920, 1080),
                                   (1280, 720, 160, 90, 1600, 900),
                                   (1536, 961, 0, 0, 1920, 1201)):
        frame = screen("48579e10-screen_190200.png").resize((fw, fh), Image.LANCZOS)
        shown = Image.new("RGB", (1920, 1201))
        shown.paste(frame.resize((ww, wh), Image.BILINEAR), (ox, oy))
        G = Game(frame)
        worst = 0
        for x, y, w, h in ((800, 397, 481, 1), (352 + ox, 12 + oy, 168, 48),
                           (1106, 718, 140, 1)):
            box = [(x - ox) * fw / ww, (y - oy) * fh / wh, w * fw / ww, h * fh / wh]
            note, _ = G.ask([box])
            subprocess.run([PWSH, "-NoProfile", "-File", PIXELS,
                            os.path.join(WORK, "speak.ps1"),
                            os.path.join(TMP, "mods", "ITB_Speech"),
                            "%d,%d,%d,%d" % (ox, oy, ww, wh), note,
                            "%d,%d,%d,%d" % (x, y, w, h), DRIVER + ".png"],
                           capture_output=True, timeout=60)
            got = Image.open(DRIVER + ".png").convert("RGB")
            diff = ImageChops.difference(got, shown.crop((x, y, x + w, y + h)))
            worst = max([worst] + [hi for _, hi in diff.getextrema()])
        check("a %dx%d frame shown at %dx%d from %d,%d: the desktop's own "
              "pixels, within 6 of 255" % (fw, fh, ww, wh, ox, oy), worst <= 6, worst)

print()
if FAILED:
    print("gamepicture_test: %d FAILED" % len(FAILED))
    sys.exit(1)
print("gamepicture_test: ok")
