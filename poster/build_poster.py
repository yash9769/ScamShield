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
header .team {{ margin-top:22px; font-size:38px; color:#fff; font-weight:500; }}
header .team em {{ font-style:normal; color:#ffd88a; }}
.meta {{ text-align:right; font-size:38px; line-height:1.4; min-width:900px; }}
.meta b {{ font-size:48px; display:block; color:#ffd88a; }}
.meta .tags {{ margin-top:14px; display:flex; gap:14px; justify-content:flex-end; flex-wrap:wrap; }}
.tag {{ border:3px solid #8fb0ff; border-radius:18px; padding:6px 22px; font-size:36px; }}
main {{ display:grid; grid-template-columns:1fr 1fr 1fr; gap:44px; min-height:0; }}
.col {{ display:flex; flex-direction:column; gap:30px; min-height:0; }}
section {{ background:#fff; border:3px solid var(--line); border-radius:30px; overflow:hidden; flex:none; }}
section > h2 {{ font-size:48px; font-weight:700; padding:11px 34px; background:var(--blue); color:#fff; letter-spacing:.2px; }}
section > h2 small {{ font-size:34px; font-weight:500; opacity:.85; margin-left:14px; }}
.body {{ padding:18px 34px 22px; font-size:30px; line-height:1.34; }}
.body p + p {{ margin-top:14px; }}
.body ul {{ padding-left:42px; }}
.body li {{ margin:5px 0; }}
.big {{ font-size:36px; }}
.hl {{ background:var(--blue2); border-left:10px solid var(--blue); padding:12px 22px; border-radius:12px; margin:12px 0; font-size:30px; }}
.hl b.num {{ font-size:54px; color:var(--blue); line-height:1; display:block; }}
.warn {{ background:#fff4e5; border-left:10px solid var(--amber); }}
.red {{ color:var(--red); font-weight:600; }}
table {{ width:100%; border-collapse:collapse; font-size:27px; line-height:1.28; margin:6px 0; }}
th {{ background:var(--blue2); text-align:left; padding:9px 12px; font-weight:600; border-bottom:3px solid var(--line); }}
td {{ padding:9px 12px; border-bottom:2px solid var(--line); vertical-align:top; }}
td.n, th.n {{ text-align:right; white-space:nowrap; }}
.k {{ font-weight:600; }}
.cite {{ color:var(--blue); font-weight:600; font-size:.8em; vertical-align:super; }}
.flow svg {{ width:90%; height:auto; display:block; margin:0 auto; }}
.chart svg {{ width:100%; height:auto; display:block; }}
.bottom {{ display:grid; grid-template-columns:auto 1fr; gap:44px; }}
.shots {{ background:#fff; border:3px solid var(--line); border-radius:30px; padding:26px 36px 24px; }}
.shots h2 {{ font-size:46px; margin-bottom:12px; }}
.phones {{ display:grid; grid-template-columns:repeat(5,440px); gap:28px; }}
figure.phone {{ text-align:center; }}
.screen {{ border:9px solid #111; border-radius:40px; overflow:hidden; background:#111; }}
.screen img {{ width:100%; display:block; }}
figcaption {{ font-size:29px; margin-top:12px; font-weight:600; line-height:1.25; }}
.side {{ display:grid; grid-template-rows:1fr; gap:26px; }}
.qrs {{ background:#fff; border:3px solid var(--line); border-radius:30px; padding:20px 30px; display:grid; grid-template-columns:1fr 1fr; gap:26px; text-align:center; }}
.qrs svg {{ width:62%; height:auto; display:block; margin:0 auto 12px; }}
.qrs div {{ font-size:28px; font-weight:600; line-height:1.25; }}
.refs {{ background:#fff; border:3px solid var(--line); border-radius:30px; padding:16px 28px; font-size:24px; line-height:1.25; }}
.refs h3 {{ font-size:36px; margin-bottom:8px; }}
.refs p {{ margin:5px 0; }}
.pill {{ display:inline-block; padding:3px 18px; border-radius:30px; font-weight:600; color:#fff; font-size:.9em; }}
"""

# ── Flowchart (SVG) ──────────────────────────────────────────────────────────
def node(x, y, w, h, title, sub, fill, stroke, tc="#16213a"):
    t = f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="18" fill="{fill}" stroke="{stroke}" stroke-width="4"/>'
    t += f'<text x="{x+w/2}" y="{y+(h/2 if not sub else h/2-12)+10}" text-anchor="middle" font-size="31" font-weight="700" fill="{tc}">{title}</text>'
    if sub:
        t += f'<text x="{x+w/2}" y="{y+h/2+30}" text-anchor="middle" font-size="25" fill="{tc}">{sub}</text>'
    return t

def diamond(cx, cy, w, h, label):
    pts = f"{cx},{cy-h/2} {cx+w/2},{cy} {cx},{cy+h/2} {cx-w/2},{cy}"
    return (f'<polygon points="{pts}" fill="#fff7e0" stroke="#9a5200" stroke-width="4"/>'
            f'<text x="{cx}" y="{cy+10}" text-anchor="middle" font-size="28" font-weight="700" fill="#5d3300">{label}</text>')

def arrow(x1, y1, x2, y2, label=""):
    s = f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="#334" stroke-width="4" marker-end="url(#ah)"/>'
    if label:
        if y1 == y2:   # sideways arrow: label above the line
            s += f'<text x="{(x1+x2)/2}" y="{y1-12}" text-anchor="middle" font-size="26" font-weight="700" fill="#334">{label}</text>'
        else:          # downward arrow: label to the right of the line
            s += f'<text x="{x1+14}" y="{(y1+y2)/2+9}" font-size="26" font-weight="700" fill="#334">{label}</text>'
    return s

CX = 330
flow = f'''<svg viewBox="0 0 1100 900" xmlns="http://www.w3.org/2000/svg" font-family="Plex, sans-serif">
<defs><marker id="ah" markerWidth="10" markerHeight="10" refX="8" refY="5" orient="auto"><path d="M0,0 L10,5 L0,10 z" fill="#334"/></marker></defs>
{node(50,0,560,70,"Input","message · link · QR · number · APK","#eef2f7","#7a869c")}
{arrow(CX,70,CX,100)}
{node(50,100,560,96,"1  PHONE: rule engine","offline · instant score + reasons","#e8eefc","#1e45b4")}
{arrow(CX,196,CX,232)}
{diamond(CX,292,420,120,"Server reachable?")}
{arrow(CX+210,292,700,292,"No")}
{node(700,244,380,96,"Show phone verdict","works with no internet","#eef7ef","#1b6b3a")}
{arrow(CX,352,CX,386,"Yes")}
{node(50,386,560,100,"2  SERVER: same rules","+ link reputation checks","#e8eefc","#1e45b4")}
{arrow(CX,486,CX,520)}
{diamond(CX,580,420,120,"Score ≥ 65 ?")}
{arrow(CX+210,580,700,580,"Yes")}
{node(700,532,380,96,"Scam: AI skipped","saves free-tier quota","#fdeaea","#c62828")}
{arrow(CX,640,CX,674,"No")}
{node(50,674,560,100,"3  AI chain (only if unsure)","Groq → NVIDIA → Cerebras → Gemini","#fff4e5","#9a5200")}
{arrow(CX,774,CX,806)}
{node(50,806,1030,90,"Verdict: Safe / Suspicious / Scam + reasons","next step: call 1930 · warn family · report","#0f1f3d","#0f1f3d","#ffffff")}
</svg>'''
# the bar at the bottom is slim; make it taller via a second svg-less approach
# ── Bar chart (SVG) ──────────────────────────────────────────────────────────
def bar(y, label, value, color, n):
    w = 900 * value / 100
    return (f'<text x="0" y="{y+6}" font-size="28" font-weight="600" fill="#16213a">{label}</text>'
            f'<rect x="0" y="{y+18}" width="900" height="44" rx="10" fill="#e8ecf4"/>'
            f'<rect x="0" y="{y+18}" width="{w}" height="44" rx="10" fill="{color}"/>'
            f'<text x="{min(w-12,880)}" y="{y+51}" text-anchor="end" font-size="30" font-weight="700" fill="#fff">{value:.1f}%</text>'
            f'<text x="920" y="{y+51}" font-size="26" fill="#55627a">{n}</text>')
chart = f'''<svg viewBox="0 0 1100 540" xmlns="http://www.w3.org/2000/svg" font-family="Plex, sans-serif">
{bar(34,"English: server rules", 82.8, "#1e45b4", "24/29")}
{bar(142,"English: phone rules", 75.9, "#4a6fd1", "22/29")}
{bar(250,"Hindi / Marathi / Hinglish: server rules", 33.3, "#c62828", "4/12")}
{bar(358,"Hindi / Marathi / Hinglish: phone rules", 33.3, "#d95d5d", "4/12")}
<text x="0" y="490" font-size="27" fill="#55627a">Share of scam messages flagged (Suspicious or Scam). Held-out messages,</text>
<text x="0" y="524" font-size="27" fill="#55627a">written after the rules were frozen. AI not used.</text>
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
   <p>Scam texts, fake KYC and UPI links, “digital arrest” calls and malicious apps cause large losses in India. We built <b>ScamShield</b>, an Android app (Flutter) with a FastAPI server. A rule engine on the phone gives an instant <b>Safe / Suspicious / Scam</b> verdict with reasons and works offline. The server adds link checks and a chain of free AI models only when the rules are unsure.</p>
   <p>On 59 English messages written <i>after</i> the rules were frozen, the server rules flagged <b>82.8%</b> of scams (phone: 75.9%) with <b>0 false alarms</b> on 30 genuine messages. On 20 Hindi / Marathi / Hinglish messages they flagged only <b>33.3%</b> of scams: detection outside English is the main open problem.</p>
  </div></section>

  <section><h2>Introduction</h2><div class="body">
   <div class="hl"><b class="num">₹22,845 crore</b>lost to cyber fraud in India in 2024, about 206% more than in 2023 (Ministry of Home Affairs, Lok Sabha reply, July 2025)<span class="cite">[1]</span></div>
   <ul>
    <li>Victims have only seconds to decide, under pressure from a caller or message<span class="cite">[7],[8]</span>.</li>
    <li>Scripts keep changing: digital arrest, KYC expiry, task-and-deposit jobs, “sent by mistake”, fake courier fees.</li>
    <li>Many users are older or more comfortable in Hindi, Marathi or another Indian language than in English<span class="cite">[9]</span>.</li>
    <li>A person who is told <i>why</i> a message is risky, and what to do next (call <b>1930</b>)<span class="cite">[6]</span>, is more likely to stop<span class="cite">[10]</span>.</li>
   </ul>
  </div></section>

  <section><h2>Objective</h2><div class="body"><ol style="padding-left:44px">
    <li>Give a clear verdict <b>with reasons</b>, on the phone, without internet.</li>
    <li>Ask the server and AI only when the rules are unsure.</li>
    <li>Measure honestly on held-out messages, including non-English ones.</li>
    <li>Guide the next step: call 1930, warn family, report.</li>
  </ol></div></section>

  <section><h2>Literature Survey</h2><div class="body">
   <table>
    <tr><th>Work</th><th>What it shows</th><th>Limit for our problem</th></tr>
    <tr><td class="k">Almeida et al., 2011<span class="cite">[2]</span></td><td>Public SMS Spam Collection (5,574 messages, 13.4% spam); SVM was the best baseline<span class="cite">[11]–[13]</span>.</td><td>English spam vs. normal text, not India-specific fraud scripts.</td></tr>
    <tr><td class="k">Khonji et al., 2013<span class="cite">[3]</span></td><td>Survey of phishing detection and mitigation techniques.</td><td>Phishing in email and on web pages; not on-phone, explained verdicts.</td></tr>
    <tr><td class="k">Reputation services<span class="cite">[4]</span></td><td>VirusTotal and Google Safe Browsing flag known bad links and files.</td><td>Match known threats; a brand-new scam text may not be listed yet.</td></tr>
   </table>
   <div class="hl warn"><b>Gap (to our knowledge):</b> offline, explained verdicts for India-specific scam scripts, evaluated openly, including in Indian languages.</div>
  </div></section>
</div>

<div class="col">
  <section><h2>Methodology <small>3-layer pipeline</small></h2><div class="body flow">{flow}</div></section>

  <section><h2>Methodology: Rule Engine</h2><div class="body">
   <p>More than 20 rule families add points to a 0–100 score: financial and prize words, urgency, impersonation, shortened and <b>look-alike links</b> (micrisoft.com), OTP requests, disconnection threats, <b>“digital arrest”</b>, advance fees, task-and-deposit jobs, “sent by mistake”, .apk and remote-access apps, crypto, family emergencies, refund links.</p>
   <p><b>Thresholds:</b> 0–29 <span class="pill" style="background:var(--green)">Safe</span> &nbsp;30–64 <span class="pill" style="background:var(--amber)">Suspicious</span> &nbsp;65+ <span class="pill" style="background:var(--red)">Scam</span>. A genuine OTP with “do not share” stays Safe. Every reason is shown.</p>
   <p><b>Privacy:</b> history and Safe Vault stay on the phone; reports are redacted; consent and erasure follow the DPDP Act 2023<span class="cite">[5]</span>.</p>
  </div></section>

  <section><h2>Experimental Details</h2><div class="body">
   <table>
    <tr><th>Set</th><th>Messages</th><th>Role</th></tr>
    <tr><td class="k">Development</td><td>71 (41 scam, 30 genuine)</td><td>Used while writing rules</td></tr>
    <tr><td class="k">Held-out, English</td><td>59 (29 scam, 30 genuine)</td><td>Written after rules were frozen</td></tr>
    <tr><td class="k">Held-out, Hindi / Marathi / Hinglish</td><td>20 (12 scam, 8 genuine)</td><td>Written after rules were frozen</td></tr>
   </table>
   <ul>
    <li><b>Engines:</b> phone (Dart) and server (Python), rules only, no AI. <b>Metrics:</b> scams flagged (Suspicious or Scam) and genuine messages falsely flagged.</li>
    <li><b>Software checks (secondary):</b> 404 app and 319 server tests.</li>
    <li>All messages are <b>written by the team</b> from common scam patterns; none are real victim messages.</li>
   </ul>
  </div></section>
</div>

<div class="col">
  <section><h2>Results</h2><div class="body">
   <div class="chart">{chart}</div>
   <table>
    <tr><th>Measure</th><th class="n">Result</th></tr>
    <tr><td>False alarms, all held-out genuine (38 messages)</td><td class="n k">0 / 38</td></tr>
    <tr><td>Speed of server rules (per message)</td><td class="n k">≈ 0.5 ms</td></tr>
    <tr><td>Development set misses, before → after new rules (phone / server)</td><td class="n k">14 → 0 / 12 → 0</td></tr>
   </table>
   <p style="font-size:27px;color:var(--mute)">The development set was used for tuning, so its 0 misses are not evidence of accuracy.</p>
  </div></section>

  <section><h2>Research Outcome</h2><div class="body"><ul>
    <li><b>No genuine message was flagged</b> in 38 held-out messages (small sample).</li>
    <li><b>Recall depends on language:</b> 76–83% in English, 33% in Hindi / Marathi. The title promises a multilingual <i>interface</i> (6 languages), not multilingual detection.</li>
    <li><b>Phone and server rules still differ</b> on 2 English messages, which is a parity bug to fix.</li>
    <li><b>Misses</b> are scripts with no matching pattern yet (pay-per-hour “like posts” jobs, fake customs courier, Hindi “digital arrest”).</li>
  </ul></div></section>

  <section><h2>Limitations</h2><div class="body"><ul>
    <li>Small, self-written test sets; no real-victim data and no user study yet.</li>
    <li>Android only. The app was <b>tested on a physical Android phone</b>, but on one device and without a formal user study.</li>
    <li>SMS auto-check works only while the app is running; WhatsApp screening is not built.</li>
    <li>The free server sleeps when idle; community reports are not stored permanently.</li>
  </ul></div></section>

  <section><h2>Conclusion</h2><div class="body">
   <p>An on-phone rule engine can give instant, explained verdicts with no false alarms on our held-out messages, but recall is 76–83% in English and 33% in Hindi / Marathi.</p>
   <p><b>Next:</b> Indian-language rules with a labelled test set, testing on more devices, a user study, one shared rule set for phone and server, WhatsApp / notification screening.</p>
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
     <p>[1] “Indians lost Rs 22,845 crore to cyber fraud in 2024, a 206% rise from previous year: Centre,” Scroll.in, Jul. 2025 (MHA reply to Lok Sabha).</p>
     <p>[2] T. A. Almeida, J. M. Gómez Hidalgo, A. Yamakami, “Contributions to the study of SMS spam filtering: new collection and results,” ACM DocEng, 2011, pp. 259–262.</p>
     <p>[3] M. Khonji, Y. Iraqi, A. Jones, “Phishing detection: a literature survey,” IEEE Commun. Surveys &amp; Tutorials, 15(4), 2013, pp. 2091–2121.</p>
     <p>[4] VirusTotal API v3 and Google Safe Browsing API documentation.</p>
     <p>[5] Digital Personal Data Protection Act, 2023 (India).</p>
     <p>[6] National Cybercrime Reporting Portal, cybercrime.gov.in; helpline 1930 (I4C, MHA).</p>
     <p>[7] F. Stajano and P. Wilson, “Understanding scam victims: seven principles for systems security,” Commun. ACM, 54(3), 2011, pp. 70–75.</p>
     <p>[8] M. Whitty, “The scammers persuasive techniques model,” British J. of Criminology, 53(4), 2013, pp. 665–684.</p>
     <p>[9] S. Sheng et al., “Who falls for phish? A demographic analysis of phishing susceptibility and effectiveness of interventions,” ACM CHI, 2010, pp. 373–382.</p>
     <p>[10] S. Egelman, L. F. Cranor, J. Hong, “You’ve been warned: an empirical study of the effectiveness of web browser phishing warnings,” ACM CHI, 2008, pp. 1065–1074.</p>
     <p>[11] M. Sahami et al., “A Bayesian approach to filtering junk e-mail,” AAAI-98 Workshop on Learning for Text Categorization, 1998.</p>
     <p>[12] T. Joachims, “Text categorization with support vector machines: learning with many relevant features,” ECML, 1998, pp. 137–142.</p>
     <p>[13] F. Sebastiani, “Machine learning in automated text categorization,” ACM Computing Surveys, 34(1), 2002, pp. 1–47.</p></div>
  </div>
</div>
</div></body></html>"""

out = os.path.join(HERE, "poster.html")
open(out, "w", encoding="utf-8").write(HTML)

print("poster.html written; now run: node render.js")
