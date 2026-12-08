"""Generates the HyperFrames scenes. Run: python3 build_scenes.py  (then: npx hyperframes check && npm run render)"""
import os, json
os.makedirs("compositions", exist_ok=True)
FADE = 0.35  # crossfade between scenes
SCENES = [("hook", 6.2), ("sms", 10.5), ("gap", 7.6), ("pivot", 3.6), ("solve", 11.0), ("more", 8.4), ("how", 8.6), ("proof", 7.6), ("end", 5.4)]

CSS = """
@font-face{font-family:'Plex';font-weight:400;src:url('assets/fonts/IBMPlexSans-Regular.ttf')}
@font-face{font-family:'Plex';font-weight:500;src:url('assets/fonts/IBMPlexSans-Medium.ttf')}
@font-face{font-family:'Plex';font-weight:600;src:url('assets/fonts/IBMPlexSans-SemiBold.ttf')}
@font-face{font-family:'Plex';font-weight:700;src:url('assets/fonts/IBMPlexSans-Bold.ttf')}
#root{position:absolute;inset:0;overflow:hidden;font-family:'Plex',sans-serif;color:#F4F7FF;
  background:radial-gradient(1300px 800px at 28% 18%, var(--tint,#1E45B455), transparent 60%),linear-gradient(160deg,#101F45,#0A1430 62%)}
#root .grid{position:absolute;inset:0;opacity:.35;background-image:linear-gradient(rgba(255,255,255,.12) 1px,transparent 1px),linear-gradient(90deg,rgba(255,255,255,.12) 1px,transparent 1px);background-size:96px 96px;
  -webkit-mask-image:radial-gradient(ellipse at 50% 40%,#000 20%,transparent 75%);mask-image:radial-gradient(ellipse at 50% 40%,#000 20%,transparent 75%)}
.eyebrow{font-weight:600;font-size:34px;letter-spacing:3px;text-transform:uppercase}
.h1{font-weight:700;font-size:92px;line-height:1.06;letter-spacing:-2px}
.p{font-weight:500;font-size:44px;line-height:1.3;color:#9FB0D6}
.chip{display:inline-flex;align-items:center;gap:18px;padding:16px 28px;border-radius:999px;font-weight:600;font-size:38px;border:2px solid var(--c);background:color-mix(in srgb,var(--c) 14%,transparent)}
.chip i{width:16px;height:16px;border-radius:8px;background:var(--c);display:block}
.red{--c:#FF5A5F;color:#FF5A5F}.green{--c:#34C38F;color:#34C38F}.blue{--c:#4A7BFF;color:#6C96FF}.amber{--c:#FFB547;color:#FFB547}.gold{--c:#FFD88A;color:#FFD88A}
.chip{color:#F4F7FF}
.phone{position:absolute;border-radius:70px;background:#05070D;padding:16px;box-shadow:0 60px 140px rgba(0,0,0,.6),0 0 0 2px #26324f}
.phone .scr{position:relative;width:100%;height:100%;border-radius:54px;overflow:hidden;background:#fff}
.phone img{position:absolute;left:0;top:0;width:100%;height:100%;object-fit:cover;display:block}
.cursor{position:absolute;left:0;top:0;width:84px;height:84px;z-index:50;filter:drop-shadow(0 8px 14px rgba(0,0,0,.45))}
.ring{position:absolute;left:0;top:0;width:90px;height:90px;border-radius:50%;border:5px solid #fff;z-index:49;opacity:0}
"""
GRID = '<div class="grid"></div>'
CUR = '<svg class="cursor" viewBox="0 0 24 24"><path d="M3 2l7.5 19 2.6-8.1L21 10.3z" fill="#fff" stroke="#0A1430" stroke-width="1.4" stroke-linejoin="round"/></svg>'

def scene(name, dur, body, js, tint=None):
    st = f"#root{{--tint:{tint}55}}" if tint else ""
    body = body.replace('<div class="clip"', f'<div id="{name}-body" class="clip"', 1)
    html = f"""<template>
<style>{CSS}{st}</style>
<div id="root" data-composition-id="{name}" data-width="1920" data-height="1080">
{GRID}
{body}
</div>
<script>
const tl = gsap.timeline({{ paused: true }});
{"" if name=="hook" else f'tl.fromTo("#root", {{ opacity: 0 }}, {{ opacity: 1, duration: {FADE}, ease: "power1.out" }}, 0);'}
tl.to("#root", {{ opacity: 0, duration: {FADE}, ease: "power1.in" }}, {dur - FADE});
{js}
window.__timelines["{name}"] = tl;
</script>
</template>
"""
    open(f"compositions/{name}.html", "w").write(html)

def rise(sel, at, y=40, d=0.7):
    return f'tl.fromTo("{sel}", {{opacity:0, y:{y}}}, {{opacity:1, y:0, duration:{d}, ease:"power3.out"}}, {at});\n'

# ───────── 1 hook
scene("hook", 6.2, """
<div class="clip" data-start="0" data-duration="6.2" style="position:absolute;left:150px;top:230px;right:150px">
  <div id="hk-a" class="p" style="font-size:46px">In India, in 2024, people lost</div>
  <div id="hk-n" style="font-weight:700;font-size:240px;letter-spacing:-7px;color:#FFD88A;line-height:1.05;margin-top:8px">₹0 crore</div>
  <div id="hk-b" class="h1" style="font-size:80px">to cyber fraud.</div>
  <div id="hk-s" class="p" style="font-size:32px;font-weight:400;margin-top:44px">Ministry of Home Affairs, reply in the Lok Sabha, July 2025 (206% more than 2023)</div>
</div>""", "" + """
const o = {v:0};
tl.to(o, {v:22845, duration:1.9, ease:"power3.out", onUpdate(){ document.querySelector("#hk-n").textContent = "₹" + Math.round(o.v).toLocaleString("en-IN") + " crore"; }}, 0.5);
""" + rise("#hk-b", 1.4) + rise("#hk-s", 1.8, 20) + 'tl.fromTo("#hk-n", {scale:1, transformOrigin:"0% 50%"}, {scale:1.05, duration:3.6, ease:"sine.inOut"}, 2.4);\n', tint="#FF5A5F")

# ───────── 2 sms
MSG = "Dear customer, your KYC will expire today. Click http://bit.ly/kyc-upd8 and share the OTP to avoid account block."
parts = [("Dear customer, your ", None), ("KYC will expire today", "m1"), (". Click ", None), ("http://bit.ly/kyc-upd8", "m2"), (" and ", None), ("share the OTP", "m3"), (" to avoid account block.", None)]
chars = ""
for txt, m in parts:
    inner = "".join(f'<span class="ch">{c}</span>' for c in txt)
    chars += f'<span class="{m}" style="border-radius:6px;padding:0 3px;border-bottom:5px solid transparent;white-space:pre-wrap">{inner}</span>' if m else inner
scene("sms", 10.5, f"""
<div class="clip" data-start="0" data-duration="10.5">
 <div style="position:absolute;left:130px;top:170px;width:760px">
  <div id="sm-e" class="eyebrow red">The problem</div>
  <div id="sm-h" class="h1" style="margin-top:14px">It looks like<br>your bank.</div>
  <div id="sm-p" class="p" style="margin-top:22px">You have seconds to decide.</div>
 </div>
 <div style="position:absolute;left:130px;top:640px;display:flex;flex-direction:column;gap:22px">
  <div id="sm-c1" class="chip red"><i></i>Fake urgency</div>
  <div id="sm-c2" class="chip red"><i></i>A hidden link</div>
  <div id="sm-c3" class="chip red"><i></i>Asks for your OTP</div>
 </div>
 <div style="position:absolute;left:990px;top:210px;width:800px">
  <div id="sm-from" style="font-weight:500;font-size:30px;color:#9FB0D6;letter-spacing:1px;margin-bottom:14px">VM-KYCBNK · now</div>
  <div id="sm-card" style="background:#fff;color:#16213a;white-space:pre-wrap;border-radius:38px;border-top-left-radius:8px;padding:50px 52px;font-weight:500;font-size:48px;line-height:1.4;min-height:520px;box-shadow:0 40px 100px rgba(0,0,0,.5)">{chars}</div>
 </div>
</div>""", rise("#sm-e", .4) + rise("#sm-h", .55) + rise("#sm-p", 1.0, 24) + rise("#sm-from", .7, 24) + rise("#sm-card", .8, 50) + """
gsap.set(".ch", {opacity:0});
tl.to(".ch", {opacity:1, duration:.01, stagger:.045, ease:"none"}, 1.6);
function mark(sel, at, cs){ tl.to(sel, {backgroundColor:"rgba(255,90,95,.28)", borderBottomColor:"#FF5A5F", duration:.35, ease:"power2.out"}, at); tl.fromTo(cs, {opacity:0, x:-40}, {opacity:1, x:0, duration:.5, ease:"power3.out"}, at); }
mark(".m1", 5.2, "#sm-c1"); mark(".m2", 6.6, "#sm-c2"); mark(".m3", 8.0, "#sm-c3");
""", tint="#FF5A5F")

# ───────── 3 gap
cards = ["“Digital arrest” calls", "Fake KYC and UPI links", "Malicious .apk files"]
cardhtml = "".join(f'<div class="gp-c" style="flex:1;background:rgba(255,255,255,.06);border:2px solid rgba(255,255,255,.14);border-radius:36px;padding:56px 44px;height:240px;display:flex;align-items:center;font-weight:600;font-size:52px;line-height:1.15">{c}</div>' for c in cards)
scene("gap", 7.6, f"""
<div class="clip" data-start="0" data-duration="7.6" style="position:absolute;left:140px;right:140px;top:190px">
 <div id="gp-e" class="eyebrow red">And the scripts keep changing</div>
 <div style="display:flex;gap:34px;margin-top:48px">{cardhtml}</div>
 <div id="gp-h" class="h1" style="font-size:66px;margin-top:70px;max-width:1500px">Tools that only match known bad links miss a brand-new scam. And they rarely say <span class="gold">why</span>.</div>
</div>""", rise("#gp-e", .3) + """
tl.fromTo(".gp-c", {opacity:0, y:50}, {opacity:1, y:0, duration:.6, ease:"power3.out", stagger:.18}, .7);
""" + rise("#gp-h", 2.4) + 'tl.to(".gp-c", {y:-14, duration:3.6, ease:"sine.inOut", stagger:.12}, 3.4);\n', tint="#FF5A5F")

# ───────── 4 pivot
scene("pivot", 3.6, """
<div class="clip" data-start="0" data-duration="3.6" style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:40px">
  <img id="pv-l" src="assets/img/logo.png" style="width:230px;height:230px;border-radius:50px;box-shadow:0 24px 70px rgba(74,123,255,.5)">
  <div id="pv-h" class="h1" style="font-size:108px">So we built ScamShield.</div>
</div>""", """
tl.fromTo("#pv-l", {opacity:0, scale:.7}, {opacity:1, scale:1, duration:.8, ease:"back.out(1.6)"}, .3);
""" + rise("#pv-h", 1.0))

# ───────── 5 solve: paste -> click -> verdict (cursor causes the change)
PW, PH = 560, 807            # phone screen size
PX, PY = 1180, 110           # phone left/top (outer includes 16px bezel)
bx, by = PX + 16 + 590/1179*PW, PY + 16 + 762/1700*PH  # "Check a message" centre
scene("solve", 11.0, f"""
<div class="clip" data-start="0" data-duration="11" >
 <div style="position:absolute;left:130px;top:150px;width:900px">
  <div id="sv-e" class="eyebrow green">The solution</div>
  <div id="sv-h1" class="h1" style="margin-top:14px;font-size:100px">Paste it.<br>Get a verdict.</div>
  <div id="sv-h2" class="h1 gold" style="font-size:100px;margin-top:22px">With reasons.</div>
 </div>
 <div style="position:absolute;left:130px;top:640px;display:flex;flex-direction:column;gap:22px">
  <div id="sv-c1" class="chip green"><i></i>Safe / Suspicious / Scam</div>
  <div id="sv-c2" class="chip blue"><i></i>Reasons in plain words</div>
  <div id="sv-c3" class="chip amber"><i></i>Works on your phone</div>
 </div>
 <div id="sv-ph" class="phone" style="left:{PX}px;top:{PY}px;width:{PW+32}px;height:{PH+32}px">
  <div class="scr"><img id="sv-home" src="assets/img/shot_home.png"><img id="sv-scan" src="assets/img/shot_scan.png" style="opacity:0"></div>
 </div>
 <div id="sv-ring" class="ring"></div>
 {CUR}
</div>""", rise("#sv-e", .4) + rise("#sv-h1", .55) + rise("#sv-h2", 1.2) + """
tl.fromTo("#sv-ph", {opacity:0, y:80}, {opacity:1, y:0, duration:.9, ease:"power3.out"}, .5);
""" + f"""
gsap.set(".cursor", {{x:{PX+PW+120}, y:{PY+PH+80}, opacity:0}});
gsap.set("#sv-ring", {{x:{bx-45}, y:{by-45}}});
tl.to(".cursor", {{opacity:1, duration:.3}}, 2.0);
tl.to(".cursor", {{x:{bx-14}, y:{by-10}, duration:1.1, ease:"power2.inOut"}}, 2.0);
tl.to(".cursor", {{scale:.86, duration:.1, ease:"power1.in", transformOrigin:"14px 10px"}}, 3.2);
tl.to(".cursor", {{scale:1, duration:.15, ease:"power1.out", transformOrigin:"14px 10px"}}, 3.3);
tl.fromTo("#sv-ring", {{opacity:.9, scale:.4}}, {{opacity:0, scale:1.5, duration:.55, ease:"power2.out"}}, 3.2);
tl.set("#sv-ring", {{opacity:0}}, 0);
tl.to("#sv-home", {{opacity:0, duration:.25}}, 3.3);
tl.to("#sv-scan", {{opacity:1, duration:.25}}, 3.3);
tl.to(".cursor", {{opacity:0, duration:.3}}, 3.7);
tl.fromTo("#sv-c1", {{opacity:0, x:-40}}, {{opacity:1, x:0, duration:.5, ease:"power3.out"}}, 4.0);
tl.fromTo("#sv-c2", {{opacity:0, x:-40}}, {{opacity:1, x:0, duration:.5, ease:"power3.out"}}, 5.2);
tl.fromTo("#sv-c3", {{opacity:0, x:-40}}, {{opacity:1, x:0, duration:.5, ease:"power3.out"}}, 6.4);
tl.to("#sv-ph", {{x:-40, scale:1.12, transformOrigin:"50% 0%", duration:1.4, ease:"power2.inOut"}}, 7.4);
""")

# ───────── 6 more: one big phone, three real screens, chips follow it
scene("more", 8.4, f"""
<div class="clip" data-start="0" data-duration="8.4">
 <div style="position:absolute;left:130px;top:150px;width:900px">
  <div id="mr-e" class="eyebrow blue">Built for real life</div>
  <div id="mr-h" class="h1" style="margin-top:14px;font-size:84px">Not just a score.<br>What to do next.</div>
 </div>
 <div style="position:absolute;left:130px;top:560px;display:flex;flex-direction:column;gap:22px">
  <div id="mr-c1" class="chip blue"><i></i>Read it aloud, in 6 languages</div>
  <div id="mr-c2" class="chip green"><i></i>Warn my family, in one tap</div>
  <div id="mr-c3" class="chip gold"><i></i>Call 1930, the helpline</div>
  <div id="mr-c4" class="chip amber"><i></i>Unknown number? Never called “safe”</div>
  <div id="mr-c5" class="chip green"><i></i>Safe Vault: PIN, fingerprint, auto-lock</div>
 </div>
 <div id="mr-ph" class="phone" style="left:1180px;top:110px;width:592px;height:839px">
  <div class="scr"><img id="mr-s1" src="assets/img/shot_simple.png"><img id="mr-s2" src="assets/img/shot_number.png" style="opacity:0"><img id="mr-s3" src="assets/img/shot_vault.png" style="opacity:0"></div>
 </div>
</div>""", rise("#mr-e", .4) + rise("#mr-h", .55) + """
tl.fromTo("#mr-ph", {opacity:0, y:80}, {opacity:1, y:0, duration:.9, ease:"power3.out"}, .6);
[1.6, 2.4, 3.2].forEach((t, i) => tl.fromTo("#mr-c" + (i+1), {opacity:0, x:-40}, {opacity:1, x:0, duration:.5, ease:"power3.out"}, t));
tl.to("#mr-s1", {opacity:0, duration:.35}, 4.3); tl.to("#mr-s2", {opacity:1, duration:.35}, 4.3);
tl.fromTo("#mr-c4", {opacity:0, x:-40}, {opacity:1, x:0, duration:.5, ease:"power3.out"}, 4.5);
tl.to("#mr-s2", {opacity:0, duration:.35}, 6.2); tl.to("#mr-s3", {opacity:1, duration:.35}, 6.2);
tl.fromTo("#mr-c5", {opacity:0, x:-40}, {opacity:1, x:0, duration:.5, ease:"power3.out"}, 6.4);
""")

# ───────── 7 how
def node(i, n, title, sub, col, left):
    return f'<div id="hw-n{i}" style="position:absolute;left:{left}px;top:430px;width:480px;height:360px;border-radius:38px;border:2px solid var(--c);background:rgba(255,255,255,.06);padding:46px 40px" class="{col}"><div style="width:78px;height:78px;border-radius:39px;background:var(--c);color:#0A1430;font-weight:700;font-size:46px;display:flex;align-items:center;justify-content:center">{n}</div><div style="font-weight:700;font-size:58px;color:#F4F7FF;margin-top:28px">{title}</div><div style="font-weight:500;font-size:36px;color:#9FB0D6;margin-top:10px;line-height:1.25">{sub}</div></div>'
scene("how", 8.6, f"""
<div class="clip" data-start="0" data-duration="8.6">
 <div style="position:absolute;left:150px;top:150px">
  <div id="hw-e" class="eyebrow blue">How it decides</div>
  <div id="hw-h" class="h1" style="margin-top:14px;font-size:84px">Three layers, in order.</div>
 </div>
 {node(1,"1","Phone rules","Offline. Instant. Always works.","green",150)}
 {node(2,"2","Server","Same rules, plus link checks.","blue",720)}
 {node(3,"3","AI chain","Only when the rules are unsure.","amber",1290)}
 <svg style="position:absolute;left:0;top:0" width="1920" height="1080" viewBox="0 0 1920 1080">
  <path id="hw-a1" d="M640 610 H712" stroke="#9FB0D6" stroke-width="5" fill="none" stroke-linecap="round" stroke-dasharray="80" stroke-dashoffset="80"/>
  <path id="hw-a2" d="M1210 610 H1282" stroke="#9FB0D6" stroke-width="5" fill="none" stroke-linecap="round" stroke-dasharray="80" stroke-dashoffset="80"/>
 </svg>
 <div id="hw-f" class="p" style="position:absolute;left:150px;top:870px;font-size:44px">Clear scam? AI is skipped. No internet? You still get a verdict.</div>
</div>""", rise("#hw-e", .4) + rise("#hw-h", .55) + """
tl.fromTo("#hw-n1", {opacity:0, y:50}, {opacity:1, y:0, duration:.7, ease:"power3.out"}, 1.2);
tl.to("#hw-a1", {strokeDashoffset:0, duration:.5, ease:"power2.out"}, 2.2);
tl.fromTo("#hw-n2", {opacity:0, y:50}, {opacity:1, y:0, duration:.7, ease:"power3.out"}, 2.5);
tl.to("#hw-a2", {strokeDashoffset:0, duration:.5, ease:"power2.out"}, 3.5);
tl.fromTo("#hw-n3", {opacity:0, y:50}, {opacity:1, y:0, duration:.7, ease:"power3.out"}, 3.8);
""" + rise("#hw-f", 4.8, 24))

# ───────── 8 proof
def tile(i, big, cap, col, left):
    return f'<div id="pf-t{i}" class="{col}" style="position:absolute;left:{left}px;top:330px;width:540px;height:400px;border-radius:40px;border:2px solid var(--c);background:color-mix(in srgb,var(--c) 12%,transparent);text-align:center;padding-top:62px"><div id="pf-v{i}" style="font-weight:700;font-size:150px;letter-spacing:-4px;line-height:1;color:var(--c)">{big}</div><div style="font-weight:500;font-size:40px;color:#F4F7FF;margin:26px 36px 0;line-height:1.25">{cap}</div></div>'
scene("proof", 7.6, f"""
<div class="clip" data-start="0" data-duration="7.6">
 <div id="pf-e" class="eyebrow green" style="position:absolute;left:140px;top:170px;font-size:32px">Tested on messages written after the rules were frozen</div>
 {tile(1,"0 / 38","false alarms on genuine messages","green",140)}
 {tile(2,"0%","of English scams flagged","blue",720)}
 {tile(3,"0%","of Hindi / Marathi scams flagged. Our next focus.","amber",1300)}
 <div id="pf-f" class="p" style="position:absolute;left:140px;top:810px;font-size:34px;font-weight:400">59 English + 20 Hindi / Marathi / Hinglish messages, written by us. Small sets; rules only, no AI.</div>
</div>""", rise("#pf-e", .4, 20) + """
tl.fromTo("#pf-t1", {opacity:0, y:50}, {opacity:1, y:0, duration:.6, ease:"power3.out"}, .8);
tl.fromTo("#pf-t2", {opacity:0, y:50}, {opacity:1, y:0, duration:.6, ease:"power3.out"}, 1.0);
tl.fromTo("#pf-t3", {opacity:0, y:50}, {opacity:1, y:0, duration:.6, ease:"power3.out"}, 1.2);
const a = {v:0}, b = {v:0};
tl.to(a, {v:82.8, duration:1.6, ease:"power2.out", onUpdate(){ document.querySelector("#pf-v2").textContent = a.v.toFixed(1) + "%"; }}, 1.3);
tl.to(b, {v:33.3, duration:1.6, ease:"power2.out", onUpdate(){ document.querySelector("#pf-v3").textContent = b.v.toFixed(1) + "%"; }}, 1.5);
""" + rise("#pf-f", 2.8, 20))

# ───────── 9 end
scene("end", 5.4, """
<div class="clip" data-start="0" data-duration="5.4" style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:26px">
  <img id="en-l" src="assets/img/logo.png" style="width:200px;height:200px;border-radius:44px;box-shadow:0 24px 70px rgba(74,123,255,.5)">
  <div id="en-w" style="font-weight:700;font-size:150px;letter-spacing:-4px">ScamShield</div>
  <div id="en-t" class="h1 gold" style="font-size:74px">Check before you tap.</div>
  <div id="en-h" class="p">Scammed? Call the cybercrime helpline: <b style="color:#F4F7FF">1930</b></div>
  <div id="en-f" class="p" style="font-size:34px;font-weight:400">Free · Android · works offline</div>
</div>""", """
tl.fromTo("#en-l", {opacity:0, scale:.8}, {opacity:1, scale:1, duration:.7, ease:"back.out(1.5)"}, .3);
""" + rise("#en-w", .8) + rise("#en-t", 1.4) + rise("#en-h", 2.0, 24) + rise("#en-f", 2.5, 20))

# ───────── root
t = 0.0; hosts = ""; total = 0; starts = []
for i, (n, d) in enumerate(SCENES):
    hosts += f'  <div id="{n}" data-composition-id="{n}" data-composition-src="compositions/{n}.html" data-start="{t:.2f}" data-duration="{d}" data-track-index="{1 + i % 2}" data-track-kind="graphics" data-width="1920" data-height="1080"></div>\n'
    total = t + d
    starts.append(t)
    t += d - FADE
aud = ""
for i, st in enumerate(starts[1:], 1):
    aud += f'  <audio id="sfx-whoosh-{i}" src="assets/audio/whoosh.wav" data-start="{st - 0.1:.2f}" data-duration="0.7" data-track-index="3" data-volume="0.35"></audio>\n'
solve_at = starts[[n for n, _ in SCENES].index("solve")] + 3.2
aud += f'  <audio id="sfx-click" src="assets/audio/click.wav" data-start="{solve_at:.2f}" data-duration="0.06" data-track-index="4" data-volume="0.8"></audio>\n'
sms_at = starts[[n for n, _ in SCENES].index("sms")]
for k, off in enumerate([5.2, 6.6, 8.0]):
    aud += f'  <audio id="sfx-tick-{k}" src="assets/audio/tick.wav" data-start="{sms_at + off:.2f}" data-duration="0.05" data-track-index="5" data-volume="0.6"></audio>\n'
root = f"""<!doctype html>
<html lang="en" data-resolution="landscape">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=1920, height=1080" />
    <script src="assets/gsap.min.js"></script>
    <style>
      * {{ margin: 0; padding: 0; box-sizing: border-box; }}
      html, body {{ margin: 0; width: 1920px; height: 1080px; overflow: hidden; background: #0A1430; }}
    </style>
  </head>
  <body>
    <div id="root" data-composition-id="main" data-start="0" data-duration="{total:.2f}" data-width="1920" data-height="1080">
{hosts}{aud}    </div>
    <script>
      const tl = gsap.timeline({{ paused: true }});
      window.__timelines["main"] = tl;
      tl.seek(0);
    </script>
  </body>
</html>
"""
open("index.html", "w").write(root)
print("total seconds", round(total, 2))
