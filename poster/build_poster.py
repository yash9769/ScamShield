"""Builds poster.html, poster.pdf (100 x 100 cm) and poster_preview.png.

Run:  python3 build_poster.py
Put the allotted Slot Number in TEAM["slot"] and run it again. No names/college on the poster (Aavishkar rules).
Numbers come from eval/RESULTS.md (held-out set, rules frozen before running).
"""
import base64, io, os, sys
import qrcode
from qrcode.image.svg import SvgPathImage

HERE = os.path.dirname(os.path.abspath(__file__))

# ── Fill these in ────────────────────────────────────────────────────────────
TEAM = {"slot": "S1051235"}  # Rules 13.1.v: show ONLY the Slot Number, no names/guide/college.
# ─────────────────────────────────────────────────────────────────────────────

def b64(path):
    with open(os.path.join(HERE, path), "rb") as f:
        return base64.b64encode(f.read()).decode()

def qr_svg(url):
    img = qrcode.make(url, image_factory=SvgPathImage, box_size=10, border=1)
    buf = io.BytesIO(); img.save(buf)
    return buf.getvalue().decode()

FONT = os.path.abspath(os.path.join(HERE, "..", "assets", "fonts"))

def ph(img, cap):
    return f'''<figure class="phone"><div class="screen"><img src="data:image/png;base64,{b64("assets/"+img+".png")}"></div><figcaption>{cap}</figcaption></figure>'''

CSS = f"""
@font-face {{ font-family:'Plex'; src:url('file://{FONT}/IBMPlexSans-Regular.ttf'); font-weight:400; }}
@font-face {{ font-family:'Plex'; src:url('file://{FONT}/IBMPlexSans-Medium.ttf'); font-weight:500; }}
@font-face {{ font-family:'Plex'; src:url('file://{FONT}/IBMPlexSans-SemiBold.ttf'); font-weight:600; }}
@font-face {{ font-family:'Plex'; src:url('file://{FONT}/IBMPlexSans-Bold.ttf'); font-weight:700; }}
@font-face {{ font-family:'PlexDev'; src:url('file://{FONT}/IBMPlexSansDevanagari-Regular.ttf'); }}
:root {{ --navy:#0f1f3d; --blue:#1e45b4; --blue2:#e8eefc; --red:#c62828; --amber:#9a5200; --green:#1b6b3a; --ink:#16213a; --mute:#55627a; --line:#d6ddeb; --bg:#f3f5fa; }}
* {{ box-sizing:border-box; margin:0; padding:0; }}
@page {{ size:1000mm 1000mm; margin:0; }}
html,body {{ width:3780px; height:3780px; background:var(--bg); font-family:'Plex','PlexDev',sans-serif; color:var(--ink); }}
.poster {{ width:3780px; height:3780px; padding:60px 70px 56px; display:grid; grid-template-rows:auto 1fr auto; gap:44px; }}
header {{ background:var(--navy); color:#fff; border-radius:36px; padding:30px 56px; display:grid; grid-template-columns:auto 1fr auto; gap:56px; align-items:center; }}
header img.logo {{ width:210px; height:210px; border-radius:44px; background:#fff; padding:8px; }}
header h1 {{ font-size:96px; line-height:1.05; font-weight:700; letter-spacing:-1px; }}
header h1 span {{ color:#8fb0ff; }}
header .sub {{ font-size:46px; margin-top:16px; color:#d5e0fb; font-weight:400; }}
header .team {{ margin-top:22px; font-size:42px; color:#fff; font-weight:500; }}
header .team em {{ font-style:normal; color:#ffd88a; }}
.meta {{ text-align:right; font-size:42px; line-height:1.4; min-width:900px; }}
.meta b {{ font-size:54px; display:block; color:#ffd88a; }}
.meta .tags {{ margin-top:14px; display:flex; gap:14px; justify-content:flex-end; flex-wrap:wrap; }}
.tag {{ border:3px solid #8fb0ff; border-radius:18px; padding:6px 22px; font-size:40px; }}
main {{ display:grid; grid-template-columns:1fr 1fr 1fr; gap:44px; min-height:0; }}
.col {{ display:flex; flex-direction:column; gap:30px; min-height:0; }}
section {{ background:#fff; border:3px solid var(--line); border-radius:30px; overflow:hidden; flex:none; }}
section > h2 {{ font-size:58px; font-weight:700; padding:10px 34px; background:var(--blue); color:#fff; letter-spacing:.2px; }}
section > h2 small {{ font-size:42px; font-weight:500; opacity:.85; margin-left:14px; }}
.body {{ padding:16px 34px 20px; font-size:37px; line-height:1.28; }}
.body p + p {{ margin-top:12px; }}
.body ul {{ padding-left:46px; }}
.body li {{ margin:6px 0; }}
.big {{ font-size:36px; }}
.hl {{ background:var(--blue2); border-left:10px solid var(--blue); padding:12px 22px; border-radius:12px; margin:12px 0; font-size:37px; }}
.hl b.num {{ font-size:68px; color:var(--blue); line-height:1; display:block; }}
.warn {{ background:#fff4e5; border-left:10px solid var(--amber); }}
.red {{ color:var(--red); font-weight:600; }}
table {{ width:100%; border-collapse:collapse; font-size:33px; line-height:1.24; margin:6px 0; }}
th {{ background:var(--blue2); text-align:left; padding:8px 12px; font-weight:600; border-bottom:3px solid var(--line); }}
td {{ padding:8px 12px; border-bottom:2px solid var(--line); vertical-align:top; }}
td.n, th.n {{ text-align:right; white-space:nowrap; }}
.k {{ font-weight:600; }}
.cite {{ color:var(--blue); font-weight:600; font-size:.8em; vertical-align:super; }}
.flow svg {{ width:100%; height:auto; display:block; margin:0 auto; }}
.chart svg {{ width:100%; height:auto; display:block; }}
.bottom {{ display:grid; grid-template-columns:auto 1fr; gap:44px; }}
.shots {{ background:#fff; border:3px solid var(--line); border-radius:30px; padding:26px 36px 24px; }}
.shots h2 {{ font-size:54px; margin-bottom:12px; }}
.phones {{ display:grid; grid-template-columns:repeat(5,380px); gap:24px; }}
figure.phone {{ text-align:center; }}
.screen {{ border:9px solid #111; border-radius:40px; overflow:hidden; background:#111; max-height:470px; }}
.screen img {{ width:100%; display:block; }}
figcaption {{ font-size:34px; margin-top:12px; font-weight:600; line-height:1.25; }}
.side {{ display:grid; grid-template-rows:1fr; gap:26px; }}
.qrs {{ background:#fff; border:3px solid var(--line); border-radius:30px; padding:20px 30px; display:grid; grid-template-columns:1fr 1fr; gap:26px; text-align:center; }}
.qrs svg {{ width:62%; height:auto; display:block; margin:0 auto 12px; }}
.qrs div {{ font-size:28px; font-weight:600; line-height:1.25; }}
.refs {{ background:#fff; border:3px solid var(--line); border-radius:30px; padding:16px 30px; font-size:30px; line-height:1.24; }}
.refs h3 {{ font-size:46px; margin-bottom:8px; }}
.refs p {{ margin:4px 0; }}
.pill {{ display:inline-block; padding:3px 18px; border-radius:30px; font-weight:600; color:#fff; font-size:.9em; }}
"""

# ── Flowchart (SVG) ──────────────────────────────────────────────────────────
def node(x, y, w, h, title, sub, fill, stroke, tc="#16213a"):
    t = f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="20" fill="{fill}" stroke="{stroke}" stroke-width="5"/>'
    if sub:
        t += f'<text x="{x+w/2}" y="{y+h*0.44}" text-anchor="middle" font-size="37" font-weight="700" fill="{tc}">{title}</text>'
        t += f'<text x="{x+w/2}" y="{y+h*0.80}" text-anchor="middle" font-size="30" fill="{tc}">{sub}</text>'
    else:
        t += f'<text x="{x+w/2}" y="{y+h/2+13}" text-anchor="middle" font-size="37" font-weight="700" fill="{tc}">{title}</text>'
    return t

def diamond(cx, cy, w, h, label):
    pts = f"{cx},{cy-h/2} {cx+w/2},{cy} {cx},{cy+h/2} {cx-w/2},{cy}"
    return (f'<polygon points="{pts}" fill="#fff7e0" stroke="#9a5200" stroke-width="5"/>'
            f'<text x="{cx}" y="{cy+12}" text-anchor="middle" font-size="35" font-weight="700" fill="#5d3300">{label}</text>')

def arrow(x1, y1, x2, y2, label=""):
    s = f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="#334" stroke-width="5" marker-end="url(#ah)"/>'
    if label:
        if y1 == y2:   # sideways arrow: label above the line
            s += f'<text x="{(x1+x2)/2-34}" y="{y1-14}" text-anchor="middle" font-size="33" font-weight="700" fill="#334">{label}</text>'
        else:          # downward arrow: label to the right of the line
            s += f'<text x="{x1+34}" y="{(y1+y2)/2+11}" font-size="33" font-weight="700" fill="#334">{label}</text>'
    return s

CX = 350
flow = f'''<svg viewBox="0 0 1100 1010" xmlns="http://www.w3.org/2000/svg" font-family="Plex, sans-serif">
<defs><marker id="ah" markerWidth="10" markerHeight="10" refX="8" refY="5" orient="auto"><path d="M0,0 L10,5 L0,10 z" fill="#334"/></marker></defs>
{node(20,0,660,86,"Input","message · link · QR · number · APK","#eef2f7","#7a869c")}
{arrow(CX,86,CX,118)}
{node(20,118,660,110,"1  PHONE: rule engine","offline · instant score + reasons","#e8eefc","#1e45b4")}
{arrow(CX,228,CX,262)}
{diamond(CX,332,500,140,"Server reachable?")}
{arrow(CX+250,332,730,332,"No")}
{node(730,276,350,112,"Phone verdict","works with no internet","#eef7ef","#1b6b3a")}
{arrow(CX,402,CX,438,"Yes")}
{node(20,438,660,110,"2  SERVER: same rules","+ link reputation checks","#e8eefc","#1e45b4")}
{arrow(CX,548,CX,582)}
{diamond(CX,652,500,140,"Score ≥ 65 ?")}
{arrow(CX+250,652,730,652,"Yes")}
{node(730,596,350,112,"Scam: AI skipped","saves free-tier quota","#fdeaea","#c62828")}
{arrow(CX,722,CX,758,"No")}
{node(20,758,660,110,"3  AI chain (only if unsure)","Groq → NVIDIA → Cerebras → Gemini","#fff4e5","#9a5200")}
{arrow(CX,868,CX,900)}
{node(20,900,1060,110,"Verdict: Safe / Suspicious / Scam + reasons","next step: call 1930 · warn family · report","#0f1f3d","#0f1f3d","#ffffff")}
</svg>'''
# the bar at the bottom is slim; make it taller via a second svg-less approach
# ── Bar chart (SVG) ──────────────────────────────────────────────────────────
def bar(y, label, value, color, n):
    w = 860 * value / 100
    return (f'<text x="0" y="{y+6}" font-size="35" font-weight="600" fill="#16213a">{label}</text>'
            f'<rect x="0" y="{y+22}" width="860" height="54" rx="12" fill="#e8ecf4"/>'
            f'<rect x="0" y="{y+22}" width="{w}" height="54" rx="12" fill="{color}"/>'
            f'<text x="{min(w-14,840)}" y="{y+62}" text-anchor="end" font-size="38" font-weight="700" fill="#fff">{value:.1f}%</text>'
            f'<text x="885" y="{y+62}" font-size="33" fill="#55627a">{n}</text>')
chart = f'''<svg viewBox="0 0 1100 620" xmlns="http://www.w3.org/2000/svg" font-family="Plex, sans-serif">
{bar(34,"English: server rules", 82.8, "#1e45b4", "24/29")}
{bar(150,"English: phone rules", 75.9, "#4a6fd1", "22/29")}
{bar(266,"Hindi / Marathi / Hinglish: server", 33.3, "#c62828", "4/12")}
{bar(382,"Hindi / Marathi / Hinglish: phone", 33.3, "#d95d5d", "4/12")}
<text x="0" y="540" font-size="31" fill="#55627a">Share of scam messages flagged (Suspicious or Scam).</text>
<text x="0" y="580" font-size="31" fill="#55627a">Held-out messages, written after the rules were frozen.</text>
</svg>'''

def qr(url, cap):
    return f'<div>{qr_svg(url)}{cap}</div>'

HTML = f"""<!doctype html><html><head><meta charset="utf-8"><title>ScamShield poster</title><style>{CSS}</style></head><body>
<div class="poster">
<header>
  <img class="logo" src="data:image/png;base64,{b64('assets/logo.png')}">
  <div>
    <h1>ScamShield<span>:</span> Offline-First, Explainable<br>Scam Checking for Indian Users</h1>
    <div class="sub">A rule engine on the phone; server and AI help only when the rules are unsure</div>
  </div>
  <div class="meta"><b>Aavishkar 2026–27</b>University of Mumbai<br>Inter-Collegiate / Institute / Department<br>Research Convention
    <div class="tags"><span class="tag">Category: Engineering and Technology</span><span class="tag">Level: UG</span><span class="tag">Slot No.: {TEAM['slot'] or '________'}</span></div></div>
</header>

<main>
<div class="col">
  <section><h2>Abstract</h2><div class="body">
   <p>Scam texts, fake KYC / UPI links, “digital arrest” calls and bad apps cost India crores. <b>ScamShield</b> is an Android app (Flutter) with a FastAPI server. A rule engine on the phone gives an instant <b>Safe / Suspicious / Scam</b> verdict with reasons, offline.</p>
   <p>On 59 held-out English messages the server rules flagged <b>82.8%</b> of scams (phone 75.9%) with <b>0 false alarms</b>. On 20 Hindi / Marathi / Hinglish messages: only <b>33.3%</b>.</p>
  </div></section>

  <section><h2>Introduction</h2><div class="body">
   <div class="hl"><b class="num">₹22,495 crore</b>lost to cyber fraud in India in 2025, over 28 lakh complaints (provisional, MHA data)<span class="cite">[1]</span></div>
   <ul>
    <li>Scammers chat with victims and pose as family or officials<span class="cite">[2]</span>; “digital arrest” cost <b>₹1,935 crore</b> in 2024<span class="cite">[11]</span>.</li>
    <li>57% of urban internet users prefer Indian-language content<span class="cite">[7]</span>.</li>
    <li>Explained warnings help people spot scams<span class="cite">[8]–[10]</span>; call <b>1930</b><span class="cite">[6]</span>.</li>
   </ul>
  </div></section>

  <section><h2>Objective</h2><div class="body"><ol style="padding-left:50px">
    <li>Give a clear verdict <b>with reasons</b>, on the phone, offline.</li>
    <li>Use the server and AI only when the rules are unsure.</li>
    <li>Measure honestly on held-out messages, including non-English.</li>
    <li>Guide the next step: call 1930, warn family, report.</li>
  </ol></div></section>

  <section><h2>Literature Survey</h2><div class="body">
   <table>
    <tr><th>Work</th><th>What it shows</th><th>Limit for us</th></tr>
    <tr><td class="k">Agarwal et al., 2025<span class="cite">[2]</span></td><td>“Hi Mum and Dad” SMS scams that chat</td><td>UK; no on-phone reasons</td></tr>
    <tr><td class="k">Chen et al., 2025<span class="cite">[3]</span></td><td>SoK: LLM-written phishing, defences</td><td>Not offline or Indian</td></tr>
    <tr><td class="k">Roy et al., 2025<span class="cite">[8]</span>; Cau et al., 2025<span class="cite">[9]</span></td><td>Explained warnings help users</td><td>Web / email, not Indian SMS</td></tr>
    <tr><td class="k">Reputation services<span class="cite">[4]</span></td><td>VirusTotal, Safe Browsing flag known bad links</td><td>New scams may not be listed yet</td></tr>
   </table>
   <div class="hl warn"><b>Gap (to our knowledge):</b> offline, explained verdicts for India-specific scam scripts, tested openly, including Indian languages.</div>
  </div></section>
</div>

<div class="col">
  <section><h2>Methodology <small>3-layer pipeline</small></h2><div class="body flow">{flow}</div></section>

  <section><h2>Methodology: Rule Engine</h2><div class="body"><ul>
   <li><b>20+ rule families</b> score a message 0–100: urgency, OTP requests, impersonation, <b>look-alike links</b> (micrisoft.com), <b>“digital arrest”</b>, advance fees, .apk files, family emergencies.</li>
   <li><b>Thresholds:</b> 0–29 <span class="pill" style="background:var(--green)">Safe</span> 30–64 <span class="pill" style="background:var(--amber)">Suspicious</span> 65+ <span class="pill" style="background:var(--red)">Scam</span>. Every reason is shown.</li>
   <li><b>Privacy:</b> history and Safe Vault stay on the phone; DPDP Act 2023<span class="cite">[5]</span>.</li>
  </ul></div></section>

  <section><h2>Experimental Details</h2><div class="body">
   <table>
    <tr><th>Set</th><th>Messages</th><th>Role</th></tr>
    <tr><td class="k">Development</td><td>71 (41 scam, 30 genuine)</td><td>Tuning the rules</td></tr>
    <tr><td class="k">Held-out, English</td><td>59 (29 scam, 30 genuine)</td><td>Written after rules froze</td></tr>
    <tr><td class="k">Held-out, Hindi / Marathi / Hinglish</td><td>20 (12 scam, 8 genuine)</td><td>Written after rules froze</td></tr>
   </table>
   <ul>
    <li>Rules only, no AI: phone (Dart) and server (Python). Messages written by the team, not real victims.</li>
   </ul>
  </div></section>
</div>

<div class="col">
  <section><h2>Results</h2><div class="body">
   <div class="chart">{chart}</div>
   <table>
    <tr><th>Measure</th><th class="n">Result</th></tr>
    <tr><td>False alarms (38 genuine, held-out)</td><td class="n k">0 / 38</td></tr>
    <tr><td>Speed of server rules, per message</td><td class="n k">≈ 0.5 ms</td></tr>
    <tr><td>Dev-set misses after new rules (tuning only)</td><td class="n k">14 → 0 / 12 → 0</td></tr>
   </table>
  </div></section>

  <section><h2>Research Outcome</h2><div class="body"><ul>
    <li><b>No genuine message flagged</b> in 38 held-out messages (small sample).</li>
    <li><b>Recall depends on language:</b> 76–83% in English, 33% in Hindi / Marathi. The 6-language <i>interface</i> is not multilingual detection.</li>
    <li><b>Phone and server rules differ</b> on 2 English messages: a parity bug to fix.</li>
  </ul></div></section>

  <section><h2>Limitations</h2><div class="body"><ul>
    <li>Small, self-written test sets; no real-victim data or user study yet.</li>
    <li>Android only. <b>Tested on a physical Android phone</b>, one device.</li>
    <li>SMS auto-check runs only while the app is open; WhatsApp is not built. The free server sleeps when idle.</li>
  </ul></div></section>

  <section><h2>Conclusion</h2><div class="body">
   <p>An on-phone rule engine gives instant, explained verdicts with no false alarms on our held-out messages, but recall is 76–83% in English and 33% in Hindi / Marathi.</p>
   <p><b>Next:</b> Indian-language rules and test set, more devices, a user study, one shared rule set, WhatsApp screening.</p>
  </div></section>
</div>
</main>

<div class="bottom">
  <div class="shots"><h2>The app (real screenshots)</h2><div class="phones">
    {ph('shot_home','Home: check a message, app, QR or file')}
    {ph('shot_scan','Scam verdict with reasons, Warn my family')}
    {ph('shot_simple','Simple Mode: read aloud, 6 languages')}
    {ph('shot_number','Check a phone number: warnings, never “safe”')}
    {ph('shot_vault','Safe Vault: PIN, fingerprint, auto-lock')}
  </div></div>
  <div class="side">
    <div class="refs"><h3>References</h3>
     <p>[1] “Cybercrime saw 24% spike in 2025, Indians lost Rs 22,495 crore, mainly in investment scams,” ThePrint, Feb. 2026 (provisional MHA/I4C figures; 2024: Rs 22,845 crore).</p>
     <p>[2] S. Agarwal, E. Harvey, E. Mariconti, G. Suarez-Tangil, M. Vasek, “‘Hey mum, I dropped my phone down the toilet’: Investigating Hi Mum and Dad SMS scams in the United Kingdom,” USENIX Security, 2025.</p>
     <p>[3] F. Chen, T. Wu, V. Nguyen, C. Rudolph, “SoK: Systematizing generation, characteristics, and defenses in LLM-generated phishing,” arXiv:2508.21457, 2025.</p>
     <p>[4] VirusTotal API v3 and Google Safe Browsing API documentation, accessed 2026.</p>
     <p>[5] Digital Personal Data Protection Act, 2023, and DPDP Rules, 2025 (MeitY, Nov. 2025).</p>
     <p>[6] National Cybercrime Reporting Portal, cybercrime.gov.in; helpline 1930 (I4C, MHA), accessed 2026.</p>
     <p>[7] Kantar and IAMAI, “Internet in India 2024,” 2025.</p>
     <p>[8] S. S. Roy, C. Torres, S. Nilizadeh, “‘Explain, Don’t Just Warn!’ A real-time framework for generating phishing warnings with contextual cues,” arXiv:2505.06836, 2025.</p>
     <p>[9] F. M. Cau, G. Desolda, F. Greco, L. D. Spano, L. Viganò, “Can large language models automate phishing warning explanations? A controlled experiment on effectiveness and user perception,” arXiv:2507.07916, 2025.</p>
     <p>[10] F. Sharevski, J. Vander Loop, B. Evans, A. Ponticello, “(Blind) users really do heed aural telephone scam warnings,” arXiv:2412.04014, 2024.</p>
     <p>[11] “Indians lost INR 1,935 Cr to digital arrest scams in 2024: Govt,” Inc42, 2025 (MHA data).</p></div>
  </div>
</div>
</div></body></html>"""

out = os.path.join(HERE, "poster.html")
open(out, "w", encoding="utf-8").write(HTML)

print("poster.html written; now run: node render.js")
