"""Generates grayscale SVG wireframes (393x852, iPhone 15/16) for each app screen."""
import os, sys
from xml.sax.saxutils import escape

W, H = 393, 852
FONT = "Inter, -apple-system, Helvetica, Arial, sans-serif"
INK, MID, LIGHT, LINE, BG, CARD = "#111111", "#6b6b6b", "#b5b5b5", "#d9d9d9", "#f2f2f2", "#ffffff"

class S:
    def __init__(self, name, title, large=True, tab=0, back=None, right=None, left=None):
        self.name, self.out, self.y = name, [], 0
        self.tab, self.large = tab, large
        self.rect(0, 0, W, H, BG, group=False)
        self.text(24, 34, "9:41", 15, INK, weight=600)
        self.rect(330, 24, 40, 12, INK, rx=3)
        y = 60
        if back: self.text(16, y + 18, "‹ " + back, 17, INK)
        if left: self.text(16, y + 18, left, 17, INK)
        if right: self.text(W - 16, y + 18, right, 17, INK, anchor="end", weight=600)
        if large:
            self.text(16, y + 70, title, 32, INK, weight=700); self.y = y + 92
        else:
            self.text(W / 2, y + 18, title, 17, INK, weight=600, anchor="middle"); self.y = y + 44

    def rect(self, x, y, w, h, fill, rx=0, stroke=None, group=True):
        s = f' stroke="{stroke}"' if stroke else ""
        self.out.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}"{s}/>')

    def text(self, x, y, t, size=15, fill=INK, weight=400, anchor="start"):
        self.out.append(f'<text x="{x}" y="{y}" font-family="{FONT}" font-size="{size}" font-weight="{weight}" fill="{fill}" text-anchor="{anchor}">{escape(t)}</text>')

    def line(self, x1, y1, x2, y2, c=LINE):
        self.out.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{c}" stroke-width="1"/>')

    def header(self, t, sub=None):
        self.y += 14
        self.text(32, self.y + 12, t.upper(), 12, MID, weight=500)
        self.y += 20
        if sub:
            self.text(32, self.y + 10, sub, 12, MID); self.y += 18

    def section(self, rows, h=44, footer=None):
        """rows: list of callables(x, y, w, h) or (left, right) tuples."""
        x, w = 16, W - 32
        self.rect(x, self.y, w, h * len(rows), CARD, rx=10)
        for i, r in enumerate(rows):
            ry = self.y + i * h
            if i: self.line(x + 16, ry, x + w, ry)
            if callable(r): r(self, x, ry, w, h)
            else:
                left, right = r
                self.text(x + 16, ry + h / 2 + 5, left, 16, INK)
                if right: self.text(x + w - 16, ry + h / 2 + 5, right, 16, MID, anchor="end")
        self.y += h * len(rows) + 8
        if footer:
            for ln in footer.split("\n"):
                self.text(32, self.y + 8, ln, 12, MID); self.y += 16
            self.y += 4

    def button(self, label, h=56, filled=True, size=22, x=16, w=None, y=None):
        w = w or W - 32
        y = self.y if y is None else y
        self.rect(x, y, w, h, INK if filled else "#e6e6e6", rx=14)
        self.text(x + w / 2, y + h / 2 + size * 0.36, label, size, "#ffffff" if filled else INK, weight=800 if filled else 600, anchor="middle")
        return y + h

    def tabbar(self):
        self.rect(0, H - 83, W, 83, "#fafafa"); self.line(0, H - 83, W, H - 83)
        for i, t in enumerate(["Today", "Exercises", "History", "Settings"]):
            cx = W / 8 + i * W / 4
            c = INK if i == self.tab else LIGHT
            self.rect(cx - 12, H - 74, 24, 24, c, rx=6)
            self.text(cx, H - 38, t, 10, c, anchor="middle", weight=500)
        self.rect(W / 2 - 67, H - 13, 134, 5, INK, rx=3)

    def save(self, d):
        if self.tab is not None: self.tabbar()
        svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">\n<title>{escape(self.name)}</title>\n' + "\n".join(self.out) + "\n</svg>\n"
        open(os.path.join(d, self.name + ".svg"), "w").write(svg)

def checkbox(s, x, y, done):
    s.rect(x, y, 22, 22, INK if done else CARD, rx=5, stroke=INK)
    if done: s.text(x + 11, y + 17, "✓", 16, "#fff", anchor="middle", weight=700)

def field(s, x, y, w, t):
    s.rect(x, y, w, 28, "#f4f4f4", rx=6, stroke=LINE)
    s.text(x + w - 8, y + 19, t, 15, INK, anchor="end")

def set_row(num, prev, kg, reps, done, unit="kg"):
    def f(s, x, y, w, h):
        s.text(x + 16, y + 27, str(num), 15, MID)
        s.text(x + 38, y + 27, prev, 12, MID)
        field(s, x + 112, y + 8, 50, kg); s.text(x + 166, y + 27, unit, 11, INK)
        field(s, x + 212 if unit != "kg" else x + 192, y + 8, 36, reps)
        s.text((x + 252 if unit != "kg" else x + 232), y + 27, "reps", 11, INK)
        checkbox(s, x + w - 38, y + 11, done)
    return f

def aim_row(last_date, last, aim, reason):
    def f(s, x, y, w, h):
        s.text(x + 16, y + 20, "Last · " + last_date, 12, MID)
        s.text(x + w - 16, y + 20, last, 12, INK, anchor="end", weight=600)
        s.rect(x + 16, y + 32, 34, 18, INK, rx=9); s.text(x + 33, y + 45, "AIM", 10, "#fff", anchor="middle", weight=800)
        s.text(x + 58, y + 47, aim, 19, INK, weight=700)
        s.rect(x + w - 66, y + 30, 50, 26, "#e6e6e6", rx=7); s.text(x + w - 41, y + 48, "Use", 14, INK, anchor="middle", weight=600)
        s.text(x + 16, y + 72, reason, 11, MID)
    return f

def link_row(t, right=None):
    def f(s, x, y, w, h):
        s.text(x + 16, y + h / 2 + 5, t, 16, INK)
        if right: s.text(x + w - 34, y + h / 2 + 5, right, 14, MID, anchor="end")
        s.text(x + w - 16, y + h / 2 + 5, "›", 18, LIGHT, anchor="end")
    return f

def two_line(t, sub, right=None, chevron=True):
    def f(s, x, y, w, h):
        s.text(x + 16, y + 22, t, 16, INK, weight=600 if right else 400)
        s.text(x + 16, y + 41, sub, 12, MID)
        if right: s.text(x + w - (34 if chevron else 16), y + 22, right, 14, MID, anchor="end")
        if chevron: s.text(x + w - 16, y + h / 2 + 5, "›", 18, LIGHT, anchor="end")
    return f

def button_row(t, color=INK):
    def f(s, x, y, w, h): s.text(x + 16, y + h / 2 + 5, t, 16, color, weight=500)
    return f

def toggle_row(t, sub, on=True):
    def f(s, x, y, w, h):
        s.text(x + 16, y + 22, t, 15, INK); s.text(x + 16, y + 41, sub, 12, MID)
        s.rect(x + w - 67, y + h / 2 - 15, 51, 31, INK if on else LINE, rx=15.5)
        s.out.append(f'<circle cx="{x + w - 32 if on else x + w - 52}" cy="{y + h / 2}" r="13" fill="#fff"/>')
    return f

def main(d):
    os.makedirs(d, exist_ok=True)

    s = S("01 Today - Start", "Today", tab=0)
    s.y = 300; s.button("START", h=140, size=44)
    s.text(W / 2, 480, "Last workout", 12, MID, anchor="middle")
    s.text(W / 2, 502, "22 Oct 2026 · 6 exercises · 24 sets", 15, INK, anchor="middle")
    s.y = 530; s.button("Import history from FitNotes 2", h=44, filled=False, size=15, x=66, w=W - 132)
    s.save(d)

    s = S("02 Today - Workout", "Today", tab=0)
    s.section([lambda s_, x, y, w, h: (s_.text(x + 16, y + 27, "Started 17:42", 16, INK), s_.text(x + w - 16, y + 27, "0:32:10", 17, INK, anchor="end", weight=700))])
    s.header("Barbell Front Squat")
    x0, y0 = 16, s.y; s.rect(x0, y0, W - 32, 84, CARD, rx=10)
    aim_row("20 Oct", "35 × 6, 35 × 6, 35 × 6", "37.5 kg × 6  ↑", "All 3 sets hit 6 reps at 35 kg last time. Add 2.5 kg.")(s, x0, y0, W - 32, 84)
    s.y += 84
    s.out[-1:] = s.out[-1:]
    s.y -= 10
    s.section([set_row(1, "35 × 6", "37.5", "6", True), set_row(2, "35 × 6", "37.5", "6", False), button_row("Add set")])
    s.header("Cable Row · Single arm")
    x0, y0 = 16, s.y; s.rect(x0, y0, W - 32, 84, CARD, rx=10)
    aim_row("18 Oct", "20 × 10, 20 × 8", "20 kg/side × 10", "1 of 2 sets missed 10 reps at 20 kg. Stay and get them all.")(s, x0, y0, W - 32, 84)
    s.y += 74
    s.section([set_row(1, "20 × 10", "20", "10", False, unit="kg/side"), button_row("Add set")])
    s.section([button_row("+  Add exercise")])
    s.rect(0, H - 83 - 130, W, 130, "#fafafa"); s.line(0, H - 213, W, H - 213)
    s.rect(16, H - 203, 22, 22, LIGHT, rx=5)
    s.text(48, H - 186, "1:24", 20, INK, weight=700)
    for i, t in enumerate(["−15", "+15", "Skip"]):
        s.rect(200 + i * 62, H - 207, 54, 30, "#e6e6e6", rx=8); s.text(227 + i * 62, H - 187, t, 14, INK, anchor="middle", weight=600)
    s.button("FINISH", h=52, y=H - 165)
    s.save(d)

    s = S("03a Add exercise - Muscle group", "Muscle group", large=False, tab=None, left="Cancel", right="New")
    s.rect(16, s.y, W - 32, 36, "#e3e3e3", rx=10); s.text(40, s.y + 23, "Search exercises", 16, MID); s.y += 52
    groups = [("Legs", 22), ("Back", 18), ("Chest", 14), ("Shoulders", 21), ("Biceps", 17), ("Triceps", 15), ("Abs", 8), ("Cardio", 6)]
    tw = (W - 32 - 12) / 2
    for i, (g, n) in enumerate(groups):
        x = 16 + (i % 2) * (tw + 12); y = s.y + (i // 2) * 122
        s.rect(x, y, tw, 110, "#e6e6e6", rx=16)
        s.text(x + tw / 2, y + 56, g, 22, INK, anchor="middle", weight=700)
        s.text(x + tw / 2, y + 78, f"{n} exercises", 12, MID, anchor="middle")
    s.save(d)

    s = S("03b Add exercise - Pick exercise", "Legs", large=False, tab=None, back="Muscle group")
    s.y += 8
    s.section([link_row("Barbell Front Squat"), link_row("Dumbbell Lunge"), link_row("Leg Extension", "1 variant"), link_row("Leg Press", "1 variant"), link_row("Seated Calf Raise", "1 variant"), link_row("Seated Leg Curl", "1 variant")])
    s.rect(0, 0, W, H, "#000000"); s.out[-1] = s.out[-1].replace('fill="#000000"', 'fill="#000000" fill-opacity="0.35"')
    s.rect(8, H - 300, W - 16, 222, "#f7f7f7", rx=14)
    s.text(W / 2, H - 272, "Leg Extension", 13, MID, anchor="middle", weight=600)
    for i, t in enumerate(["Standard", "Single leg"]):
        s.line(8, H - 256 + i * 58, W - 8, H - 256 + i * 58)
        s.text(W / 2, H - 220 + i * 58, t, 20, INK, anchor="middle")
    s.rect(8, H - 70, W - 16, 58, "#ffffff", rx=14); s.text(W / 2, H - 34, "Cancel", 20, INK, anchor="middle", weight=600)
    s.save(d)

    s = S("04 Workout done", "Workout done", large=False, tab=None, right="Close")
    s.section([("Duration", "1h 04m"), ("Exercises", "6"), ("Sets done", "24"), ("Volume", "9,840 kg"), ("Apple Health", "Saved")])
    s.header("New records"); s.section([("Barbell Front Squat: est. 1RM 45 kg", None)])
    s.header("Exercises")
    s.section([two_line("Barbell Front Squat", "37.5 kg × 6, 37.5 kg × 6, 37.5 kg × 5", chevron=False),
               two_line("Cable Row · Single arm", "22.5 kg × 10, 22.5 kg × 10, 22.5 kg × 9", chevron=False),
               two_line("Leg Extension", "80 kg × 8, 80 kg × 8, 80 kg × 8", chevron=False)], h=56)
    s.save(d)

    s = S("05 Exercises", "Exercises", tab=1, right="+")
    s.rect(16, s.y, W - 32, 36, "#e3e3e3", rx=10); s.text(40, s.y + 23, "Search exercises", 16, MID); s.y += 50
    s.y += 8
    s.section([link_row(g, str(n)) for g, n in [("Legs", 22), ("Back", 18), ("Chest", 14), ("Shoulders", 21), ("Biceps", 17), ("Triceps", 15), ("Abs", 8), ("Cardio", 6)]])
    s.save(d)

    s = S("05b Exercises - Muscle group", "Legs", tab=1, back="Exercises")
    s.section([link_row("Barbell Front Squat"), link_row("Dumbbell Lunge"), link_row("Leg Extension", "1 variant"), link_row("Leg Press", "1 variant"), link_row("Seated Calf Raise", "1 variant"), link_row("Seated Leg Curl", "1 variant")])
    s.save(d)

    s = S("06 Exercise detail", "Leg Extension", tab=1, back="Exercises", right="Edit")
    s.rect(16, s.y, W - 32, 32, "#e3e3e3", rx=9)
    for i, t in enumerate(["All", "Standard", "Single leg"]):
        if i == 0: s.rect(18, s.y + 2, (W - 36) / 3, 28, "#ffffff", rx=7)
        s.text(16 + (W - 32) / 6 + i * (W - 32) / 3, s.y + 21, t, 13, INK, anchor="middle", weight=600 if i == 0 else 400)
    s.y += 40
    s.header("Estimated 1RM")
    top = s.y; s.rect(16, top, W - 32, 150, CARD, rx=10)
    pts = [(40 + i * 36, top + 120 - v) for i, v in enumerate([10, 22, 18, 35, 44, 40, 58, 66, 72])]
    s.out.append('<polyline fill="none" stroke="#111" stroke-width="2" points="' + " ".join(f"{x},{y}" for x, y in pts) + '"/>')
    s.line(32, top + 130, W - 32, top + 130); s.y += 158
    s.header("Best"); s.section([("80 kg × 10", "est. 1RM 107 kg")])
    s.header("Variants"); s.section([("Single leg", "Weight per side"), button_row("Add variant")], footer="E.g. Single arm, Incline or Neutral grip.")
    s.header("History"); s.section([two_line("22 Oct 2026", "80 kg × 8, 80 kg × 8, 80 kg × 8", chevron=False), two_line("18 Oct 2026", "40 kg × 10 (Single leg), 40 kg × 10 (Single leg)", chevron=False)], h=56)
    s.save(d)

    s = S("07 History", "History", tab=2)
    s.header("October 2026 · 11 workouts")
    s.section([two_line("Thu 22 Oct", "Barbell Front Squat, Leg Extension, Seated Leg Curl", "1:04"),
               two_line("Tue 20 Oct", "Machine Row, Cable Row, Rope Push Down", "0:58"),
               two_line("Sun 18 Oct", "Dumbbell Bench Press, Cable Flies", None),
               two_line("Fri 16 Oct", "Barbell Front Squat, Leg Press", None)], h=58)
    s.header("September 2026 · 13 workouts")
    s.section([two_line("Tue 29 Sep", "Seated Calf Raise, Leg Extension", None), two_line("Sun 27 Sep", "Cable Row, Machine Row", None)], h=58)
    s.save(d)

    s = S("08 Workout detail", "22 Oct 2026", tab=2, back="History")
    s.section([("Started", "17:42"), ("Finished", "18:46"), ("Duration", "1h 04m"), ("Sets", "24"), ("Volume", "9,840 kg")])
    s.header("Barbell Front Squat"); s.section([("1   37.5 kg × 6", None), ("2   37.5 kg × 6", None), ("3   37.5 kg × 5", None)])
    s.header("Notes"); s.section([("Felt strong today", None)])
    s.save(d)

    s = S("09 Settings", "Settings", tab=3)
    s.header("Workouts"); s.section([lambda s_, x, y, w, h: (s_.text(x + 16, y + 27, "Default rest: 120 s", 16, INK), s_.rect(x + w - 110, y + 7, 94, 30, "#e6e6e6", rx=8), s_.text(x + w - 63, y + 28, "−   |   +", 15, INK, anchor="middle"))])
    s.header("Apple Health"); s.section([button_row("Connect Apple Health")], footer="Connected. Finished workouts are saved to Health.")
    s.header("Data"); s.section([link_row("Import from FitNotes 2")])
    s.section([("Version", "0.1 wireframe")])
    s.save(d)

    s = S("10 Import FitNotes 2", "Import FitNotes 2", large=False, tab=3, back="Settings")
    s.section([lambda s_, x, y, w, h: (s_.text(x + 16, y + 24, "In FitNotes 2, export workouts and body tracker", 13, INK), s_.text(x + 16, y + 42, "as CSV, save them to Files, then pick them here.", 13, INK))], h=58)
    s.header("Files"); s.section([("Workout log", "6,746 sets, 268 days"), ("Body tracker", "245 entries")])
    s.header("Merge into variants (23 of 23)")
    s.section([toggle_row("Cable Single Arm Row", "→ Cable Row (new) · Single arm"),
               toggle_row("Leg Extension, Single Leg", "→ Leg Extension · Single leg"),
               toggle_row("Seated Leg Curl, Single Leg", "→ Seated Leg Curl · Single leg"),
               toggle_row("Straight Arm Single Cable", "→ Straight Arm Cable (new) · Single arm", on=False)], h=56,
              footer="One-arm and one-leg copies become a variant of the\nmain exercise, with weight logged per side.")
    s.section([button_row("Import")])
    s.save(d)

if __name__ == "__main__":
    main(sys.argv[1])
