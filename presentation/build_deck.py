"""Builds the Aavishkar podium deck (16:9, editable PowerPoint). Run: python3 build_deck.py
Rules followed: no names/college (only Slot No.), Annexure-2 first slide, minimal text,
pictures/diagrams/graphs/tables, <= 7 min (notes total ~5.5 min), universal font (Arial)."""
import os, re
from pptx import Presentation
from pptx.util import Cm, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE, MSO_CONNECTOR
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.chart.data import CategoryChartData
from pptx.enum.chart import XL_CHART_TYPE, XL_LABEL_POSITION
from pptx.oxml.ns import qn
from lxml import etree

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "poster", "assets")
SLOT = "S1051235"            # <- put the allotted Slot Number here
FONT = "Arial"
NAVY, BLUE, TEXT, MUTE = "0F1F3D", "1E45B4", "16213A", "55627A"
LIGHT, LINE = "EEF2FB", "C9D3EA"
GREEN, AMBER, RED, GOLD = "1B6B3A", "9A5200", "C62828", "FFD88A"
W, H = 33.867, 19.05

prs = Presentation()
prs.slide_width, prs.slide_height = Cm(W), Cm(H)
BLANK = prs.slide_layouts[6]
rgb = lambda h: RGBColor.from_string(h)

def rect(s, x, y, w, h, fill=None, line=None, lw=1.5, shape=MSO_SHAPE.RECTANGLE, radius=None):
    sh = s.shapes.add_shape(shape, Cm(x), Cm(y), Cm(w), Cm(h))
    sh.shadow.inherit = False
    if fill: sh.fill.solid(); sh.fill.fore_color.rgb = rgb(fill)
    else: sh.fill.background()
    if line: sh.line.color.rgb = rgb(line); sh.line.width = Pt(lw)
    else: sh.line.fill.background()
    if radius is not None and shape == MSO_SHAPE.ROUNDED_RECTANGLE:
        sh.adjustments[0] = radius
    return sh

TOK = re.compile(r"(\*\*.+?\*\*|\^\{.+?\})")
def runs(p, text, size, color=TEXT, bold=False):
    for part in TOK.split(text):
        if not part: continue
        b, sup = bold, False
        if part.startswith("**"): part, b = part[2:-2], True
        elif part.startswith("^{"): part, sup = part[2:-1], True
        r = p.add_run(); r.text = part
        f = r.font; f.name = FONT; f.size = Pt(size); f.bold = b; f.color.rgb = rgb(color)
        if sup: r._r.get_or_add_rPr().set("baseline", "30000")

def bullet(p, char="•", indent_cm=0.9):
    pPr = p._p.get_or_add_pPr()
    pPr.set("marL", str(int(Cm(indent_cm)))); pPr.set("indent", str(-int(Cm(indent_cm))))
    bc = etree.SubElement(pPr, qn("a:buChar")); bc.set("char", char)

def text(s, x, y, w, h, paras, size=24, color=TEXT, bold=False, align=PP_ALIGN.LEFT,
         anchor=MSO_ANCHOR.TOP, bullets=False, gap=8, shape=None, margin=0.2):
    sh = shape or s.shapes.add_textbox(Cm(x), Cm(y), Cm(w), Cm(h))
    tf = sh.text_frame; tf.word_wrap = True; tf.vertical_anchor = anchor
    tf.margin_left = tf.margin_right = Cm(margin); tf.margin_top = tf.margin_bottom = Cm(0.1)
    if isinstance(paras, str): paras = [paras]
    for i, t in enumerate(paras):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align; p.space_after = Pt(gap)
        runs(p, t, size, color, bold)
        if bullets: bullet(p)
    return sh

def new_slide(title, n, notes):
    s = prs.slides.add_slide(BLANK)
    s.background.fill.solid(); s.background.fill.fore_color.rgb = rgb("F4F7FC")
    rect(s, 0, 0, W, 2.9, NAVY)
    rect(s, 0, 2.9, W, 0.22, BLUE)
    chip = rect(s, 1.3, 0.62, 1.7, 1.7, GOLD, None, 1, MSO_SHAPE.OVAL)
    text(s, 1.3, 0.62, 1.7, 1.7, str(n), 28, NAVY, True, PP_ALIGN.CENTER, MSO_ANCHOR.MIDDLE, margin=0, gap=0)
    text(s, 3.6, 0.35, W - 5.0, 2.2, title, 38, "FFFFFF", True, anchor=MSO_ANCHOR.MIDDLE)
    s.notes_slide.notes_text_frame.text = notes
    return s

def card(s, x, y, w, h, fill="FFFFFF", line=LINE, accent=None):
    c = rect(s, x, y, w, h, fill, line, 1.5, MSO_SHAPE.ROUNDED_RECTANGLE, 0.04)
    if accent: rect(s, x, y + 0.5, 0.28, h - 1.0, accent)
    return c

def row(s, x, y, w, h, txt, chip, color, size=24, fill="FFFFFF"):
    """one list row: coloured circle with a glyph + text"""
    rect(s, x, y, w, h, fill, LINE, 1.25, MSO_SHAPE.ROUNDED_RECTANGLE, 0.18)
    d = min(h - 0.5, 1.5)
    rect(s, x + 0.35, y + (h - d) / 2, d, d, color, None, 1, MSO_SHAPE.OVAL)
    text(s, x + 0.35, y + (h - d) / 2, d, d, chip, 22, "FFFFFF", True, PP_ALIGN.CENTER, MSO_ANCHOR.MIDDLE, margin=0, gap=0)
    text(s, x + 0.35 + d + 0.3, y, w - d - 1.2, h, txt, size, anchor=MSO_ANCHOR.MIDDLE, gap=0)

def arrow(s, x1, y1, x2, y2, color="334155", lw=3):
    c = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, Cm(x1), Cm(y1), Cm(x2), Cm(y2))
    c.line.color.rgb = rgb(color); c.line.width = Pt(lw)
    ln = c.line._get_or_add_ln(); te = etree.SubElement(ln, qn("a:tailEnd")); te.set("type", "triangle")
    return c

def pic(s, name, x, y, h):
    path = os.path.join(ASSETS, name)
    return s.shapes.add_picture(path, Cm(x), Cm(y), height=Cm(h))

def table(s, x, y, w, col_w, rows, size=22, head_fill=BLUE, row_h=1.7):
    gs = s.shapes.add_table(len(rows), len(col_w), Cm(x), Cm(y), Cm(w), Cm(row_h * len(rows)))
    tbl = gs.table
    for j, cw in enumerate(col_w): tbl.columns[j].width = Cm(cw)
    for i, row in enumerate(rows):
        for j, val in enumerate(row):
            c = tbl.cell(i, j); c.fill.solid()
            c.fill.fore_color.rgb = rgb(head_fill if i == 0 else ("FFFFFF" if i % 2 else LIGHT))
            c.margin_left = c.margin_right = Cm(0.3); c.margin_top = c.margin_bottom = Cm(0.15)
            c.vertical_anchor = MSO_ANCHOR.MIDDLE
            tf = c.text_frame; tf.word_wrap = True
            p = tf.paragraphs[0]
            runs(p, val, size, "FFFFFF" if i == 0 else TEXT, bold=(i == 0))
    return tbl

# ───────────────────────── 1. First slide (Annexure-2 format) ─────────────────────────
s = prs.slides.add_slide(BLANK)
rect(s, 1.0, 0.9, W - 2.0, H - 1.8, "FFFFFF", "000000", 2)
text(s, 1.5, 1.4, W - 3, 2.0, "Aavishkar", 48, "000000", True, PP_ALIGN.CENTER)
text(s, 1.5, 3.4, W - 3, 1.3, "Inter-Collegiate / Institute / Department Research Convention", 26, "000000", True, PP_ALIGN.CENTER)
text(s, 2.0, 5.6, 17, 1.2, "Category: Engineering and Technology", 24, "000000", True)
text(s, W - 12, 5.6, 10, 1.2, "Level: UG", 24, "000000", True, PP_ALIGN.RIGHT)
text(s, 2.0, 7.6, W - 4, 5.6, ["ScamShield: Offline-First, Explainable", "Scam Checking for Indian Users"], 42, "000000", True,
     PP_ALIGN.CENTER, MSO_ANCHOR.MIDDLE, gap=4)
text(s, 1.5, 15.0, W - 3, 1.8, f"Slot No.: {SLOT}", 36, "000000", True, PP_ALIGN.CENTER)
s.notes_slide.notes_text_frame.text = ("~10 s. Introduce yourself with the Slot Number ONLY. Do not say your name, "
    "your guide, or your college. Do not wear any college badge.")

# ───────────────────────── 2. Problem and objective ─────────────────────────
s = new_slide("Problem and Objective", 2,
  "~40 s. Say: ₹22,845 crore lost in 2024. Victims have seconds, scripts keep changing, and many people are more "
  "comfortable in Hindi or Marathi. Our objective is a clear verdict with reasons, on the phone, without internet.")
rect(s, 1.4, 3.9, 14.6, 5.6, NAVY, None, 1, MSO_SHAPE.ROUNDED_RECTANGLE, 0.05)
text(s, 1.8, 4.2, 13.8, 2.6, "₹22,845 crore", 58, GOLD, True)
text(s, 1.8, 6.9, 13.8, 2.4, "lost to cyber fraud in India in 2024, about 206% more than in 2023^{[1]}", 24, "FFFFFF")
text(s, 1.4, 10.0, 14.6, 1.2, "The problem", 28, BLUE, True)
for i, t in enumerate(["Only seconds to decide, under pressure^{[7],[8]}",
                       "Scripts keep changing: digital arrest, KYC, fake jobs",
                       "Many users prefer Hindi or Marathi"]):
    row(s, 1.4, 11.4 + i * 2.3, 14.6, 2.0, t, str(i + 1), RED, 22)
text(s, 16.6, 3.9, 15.9, 1.2, "Objective", 28, BLUE, True)
for i, t in enumerate(["Clear **Safe / Suspicious / Scam** verdict **with reasons**", "Works on the phone, **offline first**",
                       "Server and AI **only when the rules are unsure**", "Measure honestly, **including non-English** messages",
                       "Next safe step: **call 1930**, warn family"]):
    row(s, 16.6, 5.4 + i * 2.55, 15.9, 2.25, t, "✓", GREEN, 24)

# ───────────────────────── 3. Existing work and gap ─────────────────────────
s = new_slide("Existing Work and the Gap", 3,
  "~40 s. Spam filters (Almeida), phishing surveys (Khonji) and reputation services (VirusTotal, Safe Browsing) exist. "
  "None gives offline, explained verdicts for India-specific scam scripts. Say 'to our knowledge'.")
table(s, 1.4, 3.8, 31.1, [6.6, 12.0, 12.5], [
    ["Work", "What it shows", "Limit for our problem"],
    ["Almeida et al., 2011^{[2]}", "SMS spam collection; SVM best baseline", "English spam, not India-specific fraud"],
    ["Khonji et al., 2013^{[3]}", "Survey of phishing detection", "Email / web pages; no on-phone explained verdict"],
    ["Reputation services^{[4]}", "VirusTotal, Safe Browsing flag known bad links", "Brand-new scam texts may not be listed"],
], 24, row_h=2.5)
card(s, 1.4, 14.6, 31.1, 3.4, "FFF4E0", "E3B25C")
text(s, 1.8, 14.8, 30.3, 3.0, "**Gap (to our knowledge):** offline, explained verdicts for India-specific scam scripts, "
     "evaluated openly, including in Indian languages.", 26, anchor=MSO_ANCHOR.MIDDLE)

# ───────────────────────── 4. Solution (screenshots) ─────────────────────────
s = new_slide("Our Solution: Check, Understand, Act", 4,
  "~45 s. Paste or scan a message, link, QR, number or file. The verdict comes with reasons in plain words, then a safe "
  "next step: call 1930, warn family, report. Mention it never says 'safe' when it does not know.")
ph_h = 9.6; ph_w = ph_h * 1179 / 1700; gapx = 2.4
x0 = (W - (3 * ph_w + 2 * gapx)) / 2
for i, (name, cap) in enumerate(zip(["shot_home.png", "shot_scan.png", "shot_simple.png"],
                                    ["1  Paste or scan", "2  Verdict + reasons", "3  Next safe step"])):
    x = x0 + i * (ph_w + gapx)
    rect(s, x - 0.15, 3.65, ph_w + 0.3, ph_h + 0.3, "FFFFFF", NAVY, 3, MSO_SHAPE.ROUNDED_RECTANGLE, 0.06)
    pic(s, name, x, 3.8, ph_h)
    text(s, x - 0.6, 13.65, ph_w + 1.2, 1.0, cap, 22, NAVY, True, PP_ALIGN.CENTER)
    if i < 2:
        a = rect(s, x + ph_w + 0.45, 7.6, gapx - 0.9, 1.5, BLUE, None, 1, MSO_SHAPE.RIGHT_ARROW)
chips = ["Never says “safe” when unsure", "Explains why", "Private by default", "Works on weak network", "Simple Mode"]
cwid = (W - 2.8 - 4 * 0.4) / 5
for i, t in enumerate(chips):
    x = 1.4 + i * (cwid + 0.4)
    rect(s, x, 15.4, cwid, 2.5, "E8EEFC", "9FB3E8", 1.5, MSO_SHAPE.ROUNDED_RECTANGLE, 0.15)
    text(s, x, 15.4, cwid, 2.5, t, 20, NAVY, True, PP_ALIGN.CENTER, MSO_ANCHOR.MIDDLE, gap=0)

# ───────────────────────── 5. Methodology flow chart ─────────────────────────
s = new_slide("Methodology: Three Layers", 5,
  "~50 s. Layer 1: rules on the phone, always works. Layer 2: the server runs the same rules plus link checks. "
  "Layer 3: the AI chain (Groq, NVIDIA, Cerebras, Gemini) runs ONLY if the score is under 65. "
  "If the server is asleep we show the phone verdict.")
def node(x, y, w, h, title, sub, fill, line, tcolor=TEXT):
    sh = rect(s, x, y, w, h, fill, line, 2.5, MSO_SHAPE.ROUNDED_RECTANGLE, 0.12)
    tf = sh.text_frame; tf.word_wrap = True; tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    tf.margin_left = tf.margin_right = Cm(0.15); tf.margin_top = tf.margin_bottom = Cm(0.05)
    p = tf.paragraphs[0]; p.alignment = PP_ALIGN.CENTER; runs(p, title, 20, tcolor, True)
    if sub:
        p2 = tf.add_paragraph(); p2.alignment = PP_ALIGN.CENTER; runs(p2, sub, 18, tcolor)
def diamond(cx, cy, w, h, label):
    sh = rect(s, cx - w / 2, cy - h / 2, w, h, "FFF7E0", AMBER, 2.5, MSO_SHAPE.DIAMOND)
    tf = sh.text_frame; tf.word_wrap = True; tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    tf.margin_left = tf.margin_right = Cm(0.0)
    tb = s.shapes.add_textbox(Cm(cx - w / 2), Cm(cy - 0.7), Cm(w), Cm(1.4))
    t2 = tb.text_frame; t2.word_wrap = False; t2.vertical_anchor = MSO_ANCHOR.MIDDLE
    t2.margin_left = t2.margin_right = 0
    p = t2.paragraphs[0]; p.alignment = PP_ALIGN.CENTER; runs(p, label, 19, "5D3300", True)
def label(x, y, t):
    text(s, x, y, 1.8, 0.9, t, 20, "334155", True, PP_ALIGN.CENTER, margin=0)
CY, NH = 7.4, 3.4
wP, wD1, wS, wD2, wA = 5.0, 5.0, 5.2, 4.8, 5.0
xP = 1.6; xD1 = xP + wP + 0.9; xS = xD1 + wD1 + 1.5; xD2 = xS + wS + 0.9; xA = xD2 + wD2 + 1.5
node(xP, CY - NH / 2, wP, NH, "1 Phone rules", "offline, instant", "E8EEFC", BLUE)
diamond(xD1 + wD1 / 2, CY, wD1, 4.4, "Server up?")
node(xS, CY - NH / 2, wS, NH, "2 Server", "same rules + link checks", "E8EEFC", BLUE)
diamond(xD2 + wD2 / 2, CY, wD2, 4.4, "Score ≥ 65?")
node(xA, CY - NH / 2, wA, NH, "3 AI chain", "only if unsure", "FFF4E5", AMBER)
for a_, b_ in [(xP + wP, xD1), (xD1 + wD1, xS), (xS + wS, xD2), (xD2 + wD2, xA)]:
    arrow(s, a_, CY, b_, CY)
def label2(x, y, t): text(s, x, y, 1.5, 0.9, t, 18, "334155", True, PP_ALIGN.CENTER, margin=0)
label2(xD1 + wD1, CY - 1.1, "Yes"); label2(xD2 + wD2, CY - 1.1, "No")
text(s, xP - 0.3, 3.45, 10, 0.9, "Input: text, link, QR, number", 18, MUTE, True, PP_ALIGN.LEFT, margin=0)
arrow(s, xP + wP / 2, 4.5, xP + wP / 2, CY - NH / 2, MUTE, 2)
R2 = 11.6; NH2 = 3.0
c1 = xD1 + wD1 / 2; c2 = xD2 + wD2 / 2
node(c1 - 3.4, R2, 6.8, NH2, "Phone verdict", "works with no internet", "EEF7EF", GREEN)
arrow(s, c1, CY + 2.2, c1, R2); label2(c1 + 0.1, CY + 2.3, "No")
node(c2 - 3.4, R2, 6.8, NH2, "Scam: AI skipped", "saves free-tier quota", "FDEAEA", RED)
arrow(s, c2, CY + 2.2, c2, R2); label2(c2 + 0.1, CY + 2.3, "Yes")
VY, VH = 15.6, 2.2
rect(s, 1.2, VY, W - 2.4, VH, NAVY, None, 1, MSO_SHAPE.ROUNDED_RECTANGLE, 0.15)
text(s, 1.2, VY, W - 2.4, VH, "Verdict: Safe / Suspicious / Scam + reasons", 26, "FFFFFF", True, PP_ALIGN.CENTER, MSO_ANCHOR.MIDDLE)
arrow(s, c1, R2 + NH2, c1, VY); arrow(s, c2, R2 + NH2, c2, VY)
arrow(s, xA + wA / 2, CY + NH / 2, xA + wA / 2, VY)

# ───────────────────────── 6. Experiment and results ─────────────────────────
s = new_slide("Experiment and Results", 6,
  "~60 s. We froze the rules, then wrote NEW messages: 59 English and 20 Hindi/Marathi/Hinglish. English: server rules "
  "flagged 24 of 29 scams, phone rules 22 of 29. No genuine message was flagged (0 of 38). Hindi/Marathi is weak: 4 of 12. "
  "Say plainly: self-written, small sets, no AI used in this test, and detection outside English is our main open problem.")
for i, (big, cap, col) in enumerate([("0 / 38", "false alarms on genuine messages", GREEN),
                                     ("82.8%", "English scams flagged (server rules)", BLUE),
                                     ("33.3%", "Hindi / Marathi scams flagged", RED)]):
    x = 1.4 + i * 10.55
    rect(s, x, 3.9, 10.0, 4.2, col, None, 1, MSO_SHAPE.ROUNDED_RECTANGLE, 0.08)
    text(s, x, 4.0, 10.0, 2.4, big, 52, "FFFFFF", True, PP_ALIGN.CENTER, MSO_ANCHOR.MIDDLE, gap=0)
    text(s, x + 0.2, 6.3, 9.6, 1.6, cap, 18, "FFFFFF", False, PP_ALIGN.CENTER, gap=0)
cd = CategoryChartData()
cd.categories = ["English · server (24/29)", "English · phone (22/29)", "Hindi/Marathi · server (4/12)", "Hindi/Marathi · phone (4/12)"]
cd.add_series("Scams flagged (%)", (82.8, 75.9, 33.3, 33.3))
card(s, 1.4, 8.5, 20.2, 9.4)
gf = s.shapes.add_chart(XL_CHART_TYPE.BAR_CLUSTERED, Cm(1.6), Cm(8.7), Cm(19.8), Cm(7.6), cd)
ch = gf.chart; ch.has_legend = False; ch.has_title = False
ch.font.size = Pt(18); ch.font.name = FONT
ca, va = ch.category_axis, ch.value_axis
ca.reverse_order = True; ca.format.line.color.rgb = rgb(LINE)
va.maximum_scale = 100; va.minimum_scale = 0; va.has_major_gridlines = False; va.visible = False
pl = ch.plots[0]; pl.gap_width = 40; pl.has_data_labels = True
dl = pl.data_labels; dl.number_format = '0.0"%"'; dl.number_format_is_linked = False
dl.position = XL_LABEL_POSITION.OUTSIDE_END; dl.font.size = Pt(20); dl.font.bold = True
for i, col in enumerate([BLUE, "4A6FD1", RED, "D95D5D"]):
    pt = pl.series[0].points[i]; pt.format.fill.solid(); pt.format.fill.fore_color.rgb = rgb(col)
text(s, 1.8, 16.4, 19.4, 1.4, "Scams flagged (Suspicious or Scam), held-out messages.", 16, MUTE)
card(s, 22.2, 8.5, 10.3, 9.4, accent=AMBER)
text(s, 22.8, 8.7, 9.5, 1.2, "How we tested", 24, AMBER, True)
text(s, 22.8, 10.0, 9.5, 7.8, ["59 English + 20 Hindi / Marathi / Hinglish messages",
     "Written **after** the rules were frozen", "Rules only, no AI; ≈ 0.5 ms each",
     "**Self-written, small sets**"], 18, bullets=True, gap=8)

# ───────────────────────── 7. Key features ─────────────────────────
s = new_slide("What Makes It Different", 7,
  "~45 s. Demo two things: Simple Mode read-aloud and Warn my family. Mention look-alike link detection (micrisoft.com) "
  "and that 'no reports found' never means 'safe'. Say the features were tested on a physical Android phone.")
ph_h = 12.4; ph_w = ph_h * 1179 / 1700
for x, name, cap in [(1.5, "shot_number.png", "Check a phone number"), (1.5 + ph_w + 1.0, "shot_vault.png", "Safe Vault")]:
    rect(s, x - 0.15, 3.65, ph_w + 0.3, ph_h + 0.3, "FFFFFF", NAVY, 3, MSO_SHAPE.ROUNDED_RECTANGLE, 0.06)
    pic(s, name, x, 3.8, ph_h)
    text(s, x - 0.6, 16.5, ph_w + 1.2, 1.0, cap, 20, NAVY, True, PP_ALIGN.CENTER)
fx = 1.5 + 2 * (ph_w + 1.0) + 0.5
feats = [("**Offline-first**, AI only when unsure", "1", BLUE), ("**Look-alike links** (micrisoft.com) caught", "2", BLUE),
         ("**Simple Mode**: one button + read aloud", "3", BLUE), ("**Warn my family**: one tap, data masked", "4", BLUE),
         ("**Safe Vault**: PIN, fingerprint, auto-lock", "5", BLUE)]
for i, (t, n_, c_) in enumerate(feats):
    row(s, fx, 3.8 + i * 2.35, W - fx - 1.4, 2.1, t, n_, c_, 22)
rect(s, fx, 15.7, W - fx - 1.4, 2.2, NAVY, None, 1, MSO_SHAPE.ROUNDED_RECTANGLE, 0.12)
text(s, fx + 0.2, 15.7, W - fx - 1.8, 2.2, "“No reports found” never means “safe”.", 22, GOLD, True, anchor=MSO_ANCHOR.MIDDLE)

# ───────────────────────── 8. Limitations, conclusion, future ─────────────────────────
s = new_slide("Limitations, Conclusion and Future Work", 8,
  "~40 s. Be honest about limits: small self-written sets, weak Hindi/Marathi detection, tested on one physical phone, "
  "free server sleeps when idle. Close: instant, explained verdicts, no false alarms on our held-out messages, 1930 one tap away.")
cols = [("Limitations", RED, ["Small, self-written test sets", "Hindi / Marathi detection weak (33%)",
                              "Tested on one physical phone; no user study yet", "Free server sleeps when idle"]),
        ("Conclusion", BLUE, ["Instant, explained verdicts on the phone", "0 false alarms on 38 held-out genuine messages",
                              "English recall 76–83%", "Free, private, and 1930 is one tap away"]),
        ("Future work", GREEN, ["Indian-language rules + labelled test set", "One shared rule set for phone and server",
                                "WhatsApp / notification screening", "More devices, a user study, iOS"])]
cw = 10.0
for i, (ttl, col, items) in enumerate(cols):
    x = 1.4 + i * (cw + 0.55)
    card(s, x, 3.8, cw, 13.8, "FFFFFF", col)
    rect(s, x, 3.8, cw, 1.7, col, None, 1, MSO_SHAPE.RECTANGLE)
    text(s, x + 0.2, 3.8, cw - 0.4, 1.7, ttl, 28, "FFFFFF", True, anchor=MSO_ANCHOR.MIDDLE)
    text(s, x + 0.3, 6.1, cw - 0.6, 11.4, items, 22, bullets=True, gap=14)

# ───────────────────────── 9. References ─────────────────────────
s = new_slide("References", 9, "Keep only if time allows. Do not read these out.")
refs = [
 "[1] “Indians lost Rs 22,845 crore to cyber fraud in 2024, a 206% rise,” Scroll.in, Jul. 2025 (MHA reply, Lok Sabha).",
 "[2] T. A. Almeida et al., “Contributions to the study of SMS spam filtering,” ACM DocEng, 2011, pp. 259–262.",
 "[3] M. Khonji, Y. Iraqi, A. Jones, “Phishing detection: a literature survey,” IEEE Commun. Surveys & Tutorials, 15(4), 2013.",
 "[4] VirusTotal API v3 and Google Safe Browsing API documentation.",
 "[5] Digital Personal Data Protection Act, 2023 (India).",
 "[6] National Cybercrime Reporting Portal, cybercrime.gov.in; helpline 1930 (I4C, MHA).",
 "[7] F. Stajano, P. Wilson, “Understanding scam victims,” Commun. ACM, 54(3), 2011, pp. 70–75.",
 "[8] M. Whitty, “The scammers persuasive techniques model,” British J. of Criminology, 53(4), 2013.",
 "[9] S. Sheng et al., “Who falls for phish?,” ACM CHI, 2010, pp. 373–382.",
 "[10] S. Egelman, L. Cranor, J. Hong, “You’ve been warned,” ACM CHI, 2008, pp. 1065–1074.",
 "[11] M. Sahami et al., “A Bayesian approach to filtering junk e-mail,” AAAI-98 Workshop, 1998.",
 "[12] T. Joachims, “Text categorization with support vector machines,” ECML, 1998, pp. 137–142.",
 "[13] F. Sebastiani, “Machine learning in automated text categorization,” ACM Comput. Surv., 34(1), 2002.",
]
text(s, 1.4, 3.6, 15.6, 14.4, refs[:6], 18, gap=9)
text(s, 17.4, 3.6, 15.2, 14.4, refs[6:], 18, gap=9)

out = os.path.join(HERE, "ScamShield_Aavishkar_Presentation_v2.pptx")
prs.save(out); print("saved", out)
