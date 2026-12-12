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
SLOT = "5154"            # <- put the allotted Slot Number here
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

# ───────────────────────── 1. Introduction ─────────────────────────
s = new_slide("Introduction", 1,
  "~45 s. Say: Rs 22,495 crore was lost to cyber fraud in India in 2025 (provisional). Victims have only seconds, scripts keep changing, "
  "and many people are more comfortable in Hindi or Marathi. ScamShield is a phone app: paste or scan a message, link, QR, "
  "number or file, get a Safe / Suspicious / Scam verdict with reasons, then a next safe step such as calling 1930. "
  "Say the features were tested on a physical Android phone.")
rect(s, 1.4, 3.9, 14.6, 5.4, NAVY, None, 1, MSO_SHAPE.ROUNDED_RECTANGLE, 0.05)
text(s, 1.8, 4.1, 13.8, 2.6, "₹22,495 crore", 58, GOLD, True)
text(s, 1.8, 6.7, 13.8, 2.4, "lost to cyber fraud in India in 2025, over 28 lakh complaints (provisional)^{[1]}", 24, "FFFFFF")
text(s, 1.4, 9.7, 14.6, 1.2, "The problem", 28, BLUE, True)
for i, t in enumerate(["Scammers chat with victims, pose as family or officials^{[2]}",
                       "Scripts keep changing: digital arrest, KYC, fake jobs",
                       "57% of urban internet users prefer Indian languages^{[7]}"]):
    row(s, 1.4, 11.1 + i * 2.3, 14.6, 2.0, t, str(i + 1), RED, 22)
text(s, 16.6, 3.9, 15.9, 1.2, "Our answer: ScamShield", 28, BLUE, True)
ph_h = 10.4; ph_w = ph_h * 1179 / 1700
for i, (name, cap) in enumerate([("shot_home.png", "Paste or scan"), ("shot_scan.png", "Verdict + reasons")]):
    x = 17.2 + i * (ph_w + 1.0)
    rect(s, x - 0.15, 5.2, ph_w + 0.3, ph_h + 0.3, "FFFFFF", NAVY, 3, MSO_SHAPE.ROUNDED_RECTANGLE, 0.06)
    pic(s, name, x, 5.35, ph_h)
    text(s, x - 0.4, 16.2, ph_w + 0.8, 1.0, cap, 20, NAVY, True, PP_ALIGN.CENTER)
text(s, 16.6, 17.1, 15.9, 1.0, "then a next safe step: call 1930, warn family", 18, MUTE, True, PP_ALIGN.CENTER)

# ───────────────────────── 2. Aims and objectives ─────────────────────────
s = new_slide("Aims and Objectives", 2,
  "~40 s. Our aim: help an ordinary Indian user decide in seconds whether a message, link, QR, number or file is a scam, "
  "with reasons, even without internet. Five objectives. The three measures on the right are exactly what we report on the "
  "Results slide, including the weak one: Hindi and Marathi.")
rect(s, 1.4, 3.8, W - 2.8, 3.6, NAVY, None, 1, MSO_SHAPE.ROUNDED_RECTANGLE, 0.08)
text(s, 2.0, 3.8, W - 4.0, 3.6, "**Aim:** help an ordinary Indian user decide in seconds if a message, link, QR, number or file is a scam, "
     "with reasons, even offline.", 26, "FFFFFF", anchor=MSO_ANCHOR.MIDDLE)
text(s, 1.4, 7.9, 19.0, 1.2, "Objectives", 28, BLUE, True)
for i, t in enumerate(["Verdict **Safe / Suspicious / Scam** + **reasons**", "Works on the phone, **offline first**",
                       "Server and AI **only when rules are unsure**", "Measure honestly, **incl. non-English**",
                       "Next safe step: **call 1930**, warn family"]):
    row(s, 1.4, 9.2 + i * 1.75, 19.0, 1.55, t, "✓", GREEN, 20)
card(s, 21.2, 7.9, 11.3, 9.9, accent=AMBER)
text(s, 21.8, 8.1, 10.4, 1.2, "How we will know", 26, AMBER, True)
text(s, 21.8, 9.5, 10.4, 8.0, ["**No false alarms** on genuine messages", "**How many scams** it catches in English",
     "**An honest result** for Hindi / Marathi", "**Speed** on the phone"], 22, bullets=True, gap=14)

# ───────────────────────── 3. Existing work and gap ─────────────────────────
s = new_slide("Literature Review", 3,
  "~40 s. Recent work: Agarwal 2025 on Hi Mum and Dad SMS scams, Chen 2025 on LLM-written phishing, Roy and Cau 2025 on explained phishing warnings, and reputation services (VirusTotal, Safe Browsing). "
  "None gives offline, explained verdicts for India-specific scam scripts. Say 'to our knowledge'.")
table(s, 1.4, 3.8, 31.1, [6.6, 12.0, 12.5], [
    ["Work", "What it shows", "Limit for our problem"],
    ["Agarwal et al., 2025^{[2]}", "“Hi Mum and Dad” SMS scams: scammers chat, not just send a link", "UK messages; no on-phone explained verdict"],
    ["Chen et al., 2025^{[3]}", "SoK on LLM-written phishing and its defences", "Not offline, not India-specific"],
    ["Roy et al., 2025^{[8]}; Cau et al., 2025^{[9]}", "Explained warnings help users spot phishing", "Web / email warnings, not Indian-language SMS"],
    ["Reputation services^{[4]}", "VirusTotal, Safe Browsing flag known bad links", "Brand-new scam texts may not be listed"],
], 20, row_h=2.2)
card(s, 1.4, 15.3, 31.1, 2.9, "FFF4E0", "E3B25C")
text(s, 1.8, 15.4, 30.3, 2.7, "**Gap (to our knowledge):** offline, explained verdicts for India-specific scam scripts, "
     "evaluated openly, including in Indian languages.", 26, anchor=MSO_ANCHOR.MIDDLE)

# ───────────────────────── 5. Methodology flow chart ─────────────────────────
s = new_slide("Methodology: Three Layers", 4,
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

# ───────────────────────── 5. Results ─────────────────────────
s = new_slide("Results", 5,
  "~75 s. We added shared English, Hindi, Marathi and Hinglish rules, then wrote 80 NEW scams (20 per language) after the "
  "rules were done and scored them once. Server rules flagged 76% (before 41%): English 85%, Hindi 70%, Marathi 65%, "
  "Hinglish 85%. Over 300 unseen scams: 30% to 73%. Say plainly: first-pass false alarms were 3.9% before fixes; popups "
  "are strict, 0 false popups, but only about half of scams trigger one. Public sets: 9,636 genuine, 6 flagged, none popped. Rules only, one phone."
  )
for i, (big, cap, col) in enumerate([("0", "false popups on 10,217 genuine messages", GREEN),
                                     ("73%", "300 unseen scams flagged (was 30%)", BLUE),
                                     ("25% → 70%", "Hindi scams flagged, before → after", AMBER)]):
    x = 1.4 + i * 10.55
    rect(s, x, 3.7, 10.0, 3.6, col, None, 1, MSO_SHAPE.ROUNDED_RECTANGLE, 0.08)
    text(s, x, 3.75, 10.0, 2.1, big, 48, "FFFFFF", True, PP_ALIGN.CENTER, MSO_ANCHOR.MIDDLE, gap=0)
    text(s, x + 0.2, 5.7, 9.6, 1.4, cap, 18, "FFFFFF", False, PP_ALIGN.CENTER, gap=0)
cd = CategoryChartData()
cd.categories = ["English (17/20)", "Hindi (14/20)", "Marathi (13/20)", "Hinglish (17/20)"]
cd.add_series("Scams flagged (%)", (85, 70, 65, 85))
card(s, 1.4, 7.7, 20.2, 6.9)
gf = s.shapes.add_chart(XL_CHART_TYPE.BAR_CLUSTERED, Cm(1.6), Cm(7.8), Cm(19.8), Cm(5.6), cd)
ch = gf.chart; ch.has_legend = False; ch.has_title = False
ch.font.size = Pt(16); ch.font.name = FONT
ca, va = ch.category_axis, ch.value_axis
ca.reverse_order = True; ca.format.line.color.rgb = rgb(LINE)
va.maximum_scale = 100; va.minimum_scale = 0; va.has_major_gridlines = False; va.visible = False
pl = ch.plots[0]; pl.gap_width = 40; pl.has_data_labels = True
dl = pl.data_labels; dl.number_format = '0"%"'; dl.number_format_is_linked = False
dl.position = XL_LABEL_POSITION.OUTSIDE_END; dl.font.size = Pt(18); dl.font.bold = True
for i, col in enumerate([BLUE, "4A6FD1", "4A6FD1", BLUE]):
    pt = pl.series[0].points[i]; pt.format.fill.solid(); pt.format.fill.fore_color.rgb = rgb(col)
text(s, 1.8, 13.4, 19.4, 1.1, "Scams flagged, never-seen set, first pass. Before: 65%, 25%, 25%, 50%.", 15, MUTE)
card(s, 22.2, 7.7, 10.3, 6.9, accent=AMBER)
text(s, 22.8, 7.85, 9.5, 1.1, "How we tested", 22, AMBER, True)
text(s, 22.8, 9.0, 9.5, 5.5, ["12,300+ messages: 1,159 own, 11,160 public",
     "Last set written **after** the rules", "Rules only, no AI; ≈ 1.6 ms each",
     "**Self-written, small sets**"], 16, bullets=True, gap=6)
card(s, 1.4, 15.0, 15.4, 3.2, "FFFFFF", RED)
text(s, 1.8, 15.05, 14.7, 3.1, "**Limits:** self-written sets; about a quarter of unseen scams missed; one physical phone, no user study; free server sleeps.",
     16, anchor=MSO_ANCHOR.MIDDLE, gap=0)
card(s, 17.1, 15.0, 15.4, 3.2, "FFFFFF", GREEN)
text(s, 17.5, 15.05, 14.7, 3.1, "**Conclusion:** instant, explained verdicts; unseen-scam recall 30% to 73%; 0 false popups; 1930 one tap away. **Next:** real messages, user study.",
     16, anchor=MSO_ANCHOR.MIDDLE, gap=0)

# ───────────────────────── 9. References ─────────────────────────
s = new_slide("References", 6, "Keep only if time allows. Do not read these out.")
refs = [
 "[1] “Cybercrime saw 24% spike in 2025, Indians lost Rs 22,495 crore, mainly in investment scams,” ThePrint, Feb. 2026 (provisional MHA/I4C figures; 2024: Rs 22,845 crore).",
 "[2] S. Agarwal, E. Harvey, E. Mariconti, G. Suarez-Tangil, M. Vasek, “‘Hey mum, I dropped my phone down the toilet’: Investigating Hi Mum and Dad SMS scams in the United Kingdom,” USENIX Security, 2025.",
 "[3] F. Chen, T. Wu, V. Nguyen, C. Rudolph, “SoK: Systematizing generation, characteristics, and defenses in LLM-generated phishing,” arXiv:2508.21457, 2025.",
 "[4] VirusTotal API v3 and Google Safe Browsing API documentation, accessed 2026.",
 "[5] Digital Personal Data Protection Act, 2023, and DPDP Rules, 2025 (MeitY, Nov. 2025).",
 "[6] National Cybercrime Reporting Portal, cybercrime.gov.in; helpline 1930 (I4C, MHA), accessed 2026.",
 "[7] Kantar and IAMAI, “Internet in India 2024,” 2025.",
 "[8] S. S. Roy, C. Torres, S. Nilizadeh, “‘Explain, Don’t Just Warn!’ A real-time framework for generating phishing warnings with contextual cues,” arXiv:2505.06836, 2025.",
 "[9] F. M. Cau, G. Desolda, F. Greco, L. D. Spano, L. Viganò, “Can large language models automate phishing warning explanations? A controlled experiment on effectiveness and user perception,” arXiv:2507.07916, 2025.",
 "[10] F. Sharevski, J. Vander Loop, B. Evans, A. Ponticello, “(Blind) users really do heed aural telephone scam warnings,” arXiv:2412.04014, 2024.",
 "[11] “After 465% spike in 2024, MHA data shows digital arrest scams are on a decline in India,” ThePrint, 2026 (Rs 644 crore in 2025; provisional).",
]
text(s, 1.4, 3.6, 15.6, 14.4, refs[:6], 17, gap=9)
text(s, 17.4, 3.6, 15.2, 14.4, refs[6:], 17, gap=9)

out = os.path.join(HERE, "ScamShield_Aavishkar_Presentation_v2.pptx")
prs.save(out); print("saved", out)
