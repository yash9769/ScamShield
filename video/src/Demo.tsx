import React, {useEffect, useState} from 'react';
import {AbsoluteFill, Easing, continueRender, delayRender, interpolate, staticFile, useCurrentFrame, useVideoConfig, spring} from 'remotion';
import {loadFont} from '@remotion/fonts';
import {TransitionSeries, linearTiming} from '@remotion/transitions';
import {fade} from '@remotion/transitions/fade';
import {slide} from '@remotion/transitions/slide';
import {Backdrop, C, Chip, FONT, H1, Logo, P, Phone, Reveal, clampMap, useIn} from './ui';

const T = 15; // transition frames
const D = {hook: 135, sms: 255, gap: 165, pivot: 105, solve1: 255, solve2: 195, how: 225, more: 195, proof: 195, end: 165};
export const DEMO_FRAMES = Object.values(D).reduce((a, b) => a + b, 0) - T * (Object.keys(D).length - 1);

/* 1 ─ hook */
const Hook: React.FC = () => {
  const f = useCurrentFrame();
  const n = Math.round(interpolate(f, [8, 70], [0, 22845], {extrapolateRight: 'clamp', easing: Easing.out(Easing.cubic)}));
  return (
    <AbsoluteFill>
      <Backdrop tint={C.red} />
      <AbsoluteFill style={{justifyContent: 'center', padding: '0 160px'}}>
        <Reveal><P size={44} color={C.mute}>In India, in 2024, people lost</P></Reveal>
        <div style={{fontFamily: FONT, fontWeight: 700, fontSize: 230, letterSpacing: -6, color: C.gold, lineHeight: 1.05, marginTop: 10}}>₹{n.toLocaleString('en-IN')} crore</div>
        <Reveal delay={40}><H1 size={72}>to cyber fraud.</H1></Reveal>
        <Reveal delay={70}><div style={{marginTop: 36}}><P size={34} color={C.mute} weight={400}>Ministry of Home Affairs, reply in the Lok Sabha, July 2025 (206% more than 2023)</P></div></Reveal>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/* 2 ─ the problem: one scam message */
const MSG = 'Dear customer, your KYC will expire today. Click http://bit.ly/kyc-upd8 and share the OTP to avoid account block.';
const Sms: React.FC = () => {
  const f = useCurrentFrame();
  const chars = Math.floor(clampMap(f, [30, 120], [0, MSG.length]));
  const shown = MSG.slice(0, chars);
  const mark = (needle: string, label: string, at: number) => ({needle, label, at});
  const marks = [mark('KYC will expire today', 'Fake urgency', 130), mark('http://bit.ly/kyc-upd8', 'Hidden link', 160), mark('share the OTP', 'Asks for your OTP', 190)];
  const renderText = () => {
    let out: React.ReactNode[] = []; let rest = shown; let key = 0;
    // highlight each needle once it is fully typed and its mark time has come
    const ranges = marks.map((m) => ({...m, s: MSG.indexOf(m.needle), e: MSG.indexOf(m.needle) + m.needle.length})).sort((a, b) => a.s - b.s);
    let cur = 0;
    for (const r of ranges) {
      if (r.s >= shown.length) break;
      out.push(<span key={key++}>{MSG.slice(cur, r.s).slice(0, Math.max(0, shown.length - cur))}</span>);
      const part = MSG.slice(r.s, Math.min(r.e, shown.length));
      const on = f >= r.at;
      out.push(<span key={key++} style={{background: on ? `${C.red}44` : 'transparent', borderBottom: on ? `5px solid ${C.red}` : '5px solid transparent', borderRadius: 6, padding: '0 4px', transition: 'none'}}>{part}</span>);
      cur = r.e;
    }
    if (cur < shown.length) out.push(<span key={key++}>{MSG.slice(cur, shown.length)}</span>);
    return out;
  };
  const cardIn = useIn(4);
  return (
    <AbsoluteFill>
      <Backdrop tint={C.red} />
      <AbsoluteFill style={{padding: '110px 150px', flexDirection: 'row', gap: 90, alignItems: 'center'}}>
        <div style={{flex: 1.25}}>
          <Reveal><P size={40} color={C.red} weight={600}>THE PROBLEM</P></Reveal>
          <Reveal delay={8}><H1 size={88}>It looks like your bank.</H1></Reveal>
          <Reveal delay={20}><div style={{marginTop: 26}}><P size={46}>You have seconds to decide.</P></div></Reveal>
          <div style={{display: 'flex', flexDirection: 'column', gap: 22, marginTop: 56, alignItems: 'flex-start'}}>
            {marks.map((m, i) => (f >= m.at ? <Chip key={i} label={m.label} color={C.red} delay={m.at} /> : <div key={i} style={{height: 80}} />))}
          </div>
        </div>
        <div style={{flex: 1, opacity: cardIn, transform: `translateY(${(1 - cardIn) * 40}px)`}}>
          <div style={{fontFamily: FONT, color: C.mute, fontSize: 32, fontWeight: 500, marginBottom: 16, letterSpacing: 1}}>VM-KYCBNK · now</div>
          <div style={{background: '#fff', borderRadius: 38, borderTopLeftRadius: 8, padding: '46px 48px', minHeight: 420, fontFamily: FONT, fontSize: 48, lineHeight: 1.38, color: '#16213a', fontWeight: 500, boxShadow: '0 40px 100px rgba(0,0,0,.5)'}}>{renderText()}<span style={{opacity: chars < MSG.length ? 1 : 0}}>▌</span></div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/* 3 ─ the problem is bigger than one message */
const Gap: React.FC = () => {
  const items = ['“Digital arrest” calls', 'Fake KYC and UPI links', 'Malicious .apk files'];
  return (
    <AbsoluteFill>
      <Backdrop tint={C.red} />
      <AbsoluteFill style={{padding: '120px 160px', justifyContent: 'center'}}>
        <Reveal><P size={40} color={C.red} weight={600}>AND THE SCRIPTS KEEP CHANGING</P></Reveal>
        <div style={{display: 'flex', gap: 34, marginTop: 50}}>
          {items.map((t, i) => (
            <Reveal key={t} delay={10 + i * 12} style={{flex: 1}}>
              <div style={{background: C.card, border: `2px solid ${C.line}`, borderRadius: 36, padding: '54px 44px', height: 250, display: 'flex', alignItems: 'center'}}>
                <div style={{fontFamily: FONT, fontWeight: 600, fontSize: 52, lineHeight: 1.15, color: C.ink}}>{t}</div>
              </div>
            </Reveal>
          ))}
        </div>
        <Reveal delay={62}><div style={{marginTop: 70, maxWidth: 1500}}><H1 size={70}>Tools that only match known bad links miss a brand-new scam. And they rarely say <span style={{color: C.gold}}>why</span>.</H1></div></Reveal>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/* 4 ─ pivot */
const Pivot: React.FC = () => {
  const p = useIn(8);
  return (
    <AbsoluteFill>
      <Backdrop />
      <AbsoluteFill style={{alignItems: 'center', justifyContent: 'center', gap: 36}}>
        <div style={{transform: `scale(${0.7 + p * 0.3})`, opacity: p}}><Logo size={220} /></div>
        <Reveal delay={22}><H1 size={110}>So we built ScamShield.</H1></Reveal>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/* 5 ─ solution: paste → verdict with reasons */
const Solve1: React.FC = () => {
  const f = useCurrentFrame();
  const swap = clampMap(f, [95, 115], [0, 1]);
  const pIn = useIn(4);
  return (
    <AbsoluteFill>
      <Backdrop />
      <AbsoluteFill style={{padding: '0 170px', flexDirection: 'row', alignItems: 'center', gap: 110}}>
        <div style={{flex: 1}}>
          <Reveal><P size={40} color={C.green} weight={600}>THE SOLUTION</P></Reveal>
          <Reveal delay={8}><H1 size={96}>Paste it.<br />Get a verdict.</H1></Reveal>
          <Reveal delay={22}><div style={{marginTop: 24}}><H1 size={96} color={C.gold}>With reasons.</H1></div></Reveal>
          <div style={{display: 'flex', flexDirection: 'column', gap: 22, marginTop: 56, alignItems: 'flex-start'}}>
            <Chip label="Safe / Suspicious / Scam" color={C.green} delay={120} />
            <Chip label="Reasons in plain words" color={C.blue} delay={140} />
            <Chip label="Works on your phone" color={C.amber} delay={160} />
          </div>
        </div>
        <div style={{opacity: pIn, transform: `translateY(${(1 - pIn) * 60}px) rotate(${(1 - pIn) * 2}deg)`, position: 'relative', width: 590, height: 908}}>
          <div style={{position: 'absolute', inset: 0, opacity: 1 - swap}}><Phone src="img/shot_home.png" /></div>
          <div style={{position: 'absolute', inset: 0, opacity: swap}}><Phone src="img/shot_scan.png" /></div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/* 6 ─ solution: next safe step */
const Solve2: React.FC = () => {
  const pIn = useIn(4);
  return (
    <AbsoluteFill>
      <Backdrop />
      <AbsoluteFill style={{padding: '0 170px', flexDirection: 'row-reverse', alignItems: 'center', gap: 110}}>
        <div style={{opacity: pIn, transform: `translateY(${(1 - pIn) * 60}px)`}}><Phone src="img/shot_simple.png" /></div>
        <div style={{flex: 1}}>
          <Reveal><P size={40} color={C.green} weight={600}>THEN, THE NEXT SAFE STEP</P></Reveal>
          <Reveal delay={8}><H1 size={90}>Not just a score.<br />What to do next.</H1></Reveal>
          <div style={{display: 'flex', flexDirection: 'column', gap: 24, marginTop: 56, alignItems: 'flex-start'}}>
            <Chip label="Read it aloud, in 6 languages" color={C.blue} delay={40} />
            <Chip label="Warn my family, in one tap" color={C.green} delay={60} />
            <Chip label="Call 1930, the cybercrime helpline" color={C.gold} delay={80} />
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/* 7 ─ how it works */
const Node: React.FC<{n: string; title: string; sub: string; color: string; delay: number}> = ({n, title, sub, color, delay}) => (
  <Reveal delay={delay} style={{flex: 1}}>
    <div style={{background: C.card, border: `2px solid ${color}`, borderRadius: 38, padding: '48px 40px', height: 360}}>
      <div style={{width: 78, height: 78, borderRadius: 39, background: color, color: '#0A1430', fontFamily: FONT, fontWeight: 700, fontSize: 46, display: 'flex', alignItems: 'center', justifyContent: 'center'}}>{n}</div>
      <div style={{fontFamily: FONT, fontWeight: 700, fontSize: 58, color: C.ink, marginTop: 30}}>{title}</div>
      <div style={{fontFamily: FONT, fontWeight: 500, fontSize: 38, color: C.mute, marginTop: 10, lineHeight: 1.25}}>{sub}</div>
    </div>
  </Reveal>
);
const Arrow: React.FC<{delay: number}> = ({delay}) => {
  const p = useIn(delay);
  return <div style={{width: 90, display: 'flex', alignItems: 'center', justifyContent: 'center', opacity: p, color: C.mute, fontSize: 80, fontFamily: FONT}}>→</div>;
};
const How: React.FC = () => (
  <AbsoluteFill>
    <Backdrop />
    <AbsoluteFill style={{padding: '110px 150px', justifyContent: 'center'}}>
      <Reveal><P size={40} color={C.blue} weight={600}>HOW IT DECIDES</P></Reveal>
      <Reveal delay={6}><H1 size={84}>Three layers, in order.</H1></Reveal>
      <div style={{display: 'flex', alignItems: 'center', marginTop: 56}}>
        <Node n="1" title="Phone rules" sub="Offline. Instant. Always works." color={C.green} delay={24} />
        <Arrow delay={44} />
        <Node n="2" title="Server" sub="Same rules, plus link checks." color={C.blue} delay={48} />
        <Arrow delay={68} />
        <Node n="3" title="AI chain" sub="Only when the rules are unsure." color={C.amber} delay={72} />
      </div>
      <Reveal delay={110}><div style={{marginTop: 46}}><P size={44}>Clear scam? AI is skipped. No internet? You still get a verdict.</P></div></Reveal>
    </AbsoluteFill>
  </AbsoluteFill>
);

/* 8 ─ more */
const More: React.FC = () => {
  const a = useIn(6), b = useIn(22);
  return (
    <AbsoluteFill>
      <Backdrop />
      <AbsoluteFill style={{padding: '0 150px', flexDirection: 'row', alignItems: 'center', gap: 90}}>
        <div style={{flex: 1}}>
          <Reveal><P size={40} color={C.blue} weight={600}>BUILT FOR REAL LIFE</P></Reveal>
          <Reveal delay={8}><H1 size={72}>Check a number.<br />Keep it private.</H1></Reveal>
          <div style={{display: 'flex', flexDirection: 'column', gap: 24, marginTop: 50, alignItems: 'flex-start'}}>
            <Chip label="Look-alike links, like micrisoft.com" color={C.red} delay={44} />
            <Chip label="Unknown number? Never called “safe”" color={C.amber} delay={62} />
            <Chip label="Safe Vault: PIN, fingerprint, auto-lock" color={C.green} delay={80} />
          </div>
        </div>
        <div style={{display: 'flex', gap: 44}}>
          <div style={{opacity: a, transform: `translateY(${(1 - a) * 70}px)`}}><Phone src="img/shot_number.png" height={700} /></div>
          <div style={{opacity: b, transform: `translateY(${(1 - b) * 70 + 50}px)`}}><Phone src="img/shot_vault.png" height={700} /></div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/* 9 ─ evidence, stated honestly */
const Tile: React.FC<{big: string; cap: string; color: string; delay: number}> = ({big, cap, color, delay}) => (
  <Reveal delay={delay} style={{flex: 1}}>
    <div style={{background: `${color}1f`, border: `2px solid ${color}`, borderRadius: 40, padding: '56px 40px', textAlign: 'center', height: 400, display: 'flex', flexDirection: 'column', justifyContent: 'center'}}>
      <div style={{fontFamily: FONT, fontWeight: 700, fontSize: 150, letterSpacing: -4, color, lineHeight: 1}}>{big}</div>
      <div style={{fontFamily: FONT, fontWeight: 500, fontSize: 40, color: C.ink, marginTop: 24, lineHeight: 1.25}}>{cap}</div>
    </div>
  </Reveal>
);
const Proof: React.FC = () => {
  const f = useCurrentFrame();
  const en = clampMap(f, [20, 70], [0, 82.8]); const hi = clampMap(f, [30, 80], [0, 33.3]);
  return (
    <AbsoluteFill>
      <Backdrop />
      <AbsoluteFill style={{padding: '110px 150px', justifyContent: 'center'}}>
        <Reveal><P size={40} color={C.green} weight={600}>TESTED ON MESSAGES WRITTEN AFTER THE RULES WERE FROZEN</P></Reveal>
        <div style={{display: 'flex', gap: 34, marginTop: 50}}>
          <Tile big="0 / 38" cap="false alarms on genuine messages" color={C.green} delay={10} />
          <Tile big={`${en.toFixed(1)}%`} cap="of English scams flagged" color={C.blue} delay={20} />
          <Tile big={`${hi.toFixed(1)}%`} cap="of Hindi / Marathi scams flagged. Our next focus." color={C.amber} delay={30} />
        </div>
        <Reveal delay={60}><div style={{marginTop: 46}}><P size={36} color={C.mute} weight={400}>59 English + 20 Hindi / Marathi / Hinglish messages, written by us. Small sets; rules only, no AI.</P></div></Reveal>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

/* 10 ─ end */
const End: React.FC = () => {
  const p = useIn(6);
  return (
    <AbsoluteFill>
      <Backdrop />
      <AbsoluteFill style={{alignItems: 'center', justifyContent: 'center', gap: 28}}>
        <div style={{opacity: p, transform: `scale(${0.85 + p * 0.15})`}}><Logo size={190} /></div>
        <Reveal delay={14}><div style={{fontFamily: FONT, fontWeight: 700, fontSize: 150, letterSpacing: -4, color: C.ink}}>ScamShield</div></Reveal>
        <Reveal delay={28}><H1 size={72} color={C.gold}>Check before you tap.</H1></Reveal>
        <Reveal delay={46}><P size={46}>Scammed? Call the cybercrime helpline: <span style={{color: C.ink, fontWeight: 700}}>1930</span></P></Reveal>
        <Reveal delay={64}><P size={34} color={C.mute} weight={400}>Free · Android · works offline</P></Reveal>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

export const Demo: React.FC = () => {
  const [handle] = useState(() => delayRender('fonts'));
  useEffect(() => {
    Promise.all([400, 500, 600, 700].map((w, i) =>
      loadFont({family: 'Plex', url: staticFile(`fonts/IBMPlexSans-${['Regular', 'Medium', 'SemiBold', 'Bold'][i]}.ttf`), weight: String(w)}),
    )).then(() => continueRender(handle)).catch(() => continueRender(handle));
  }, [handle]);
  const t = linearTiming({durationInFrames: T});
  const S = TransitionSeries.Sequence; const Tr = TransitionSeries.Transition;
  return (
    <AbsoluteFill style={{background: C.bg1}}>
      <TransitionSeries>
        <S durationInFrames={D.hook}><Hook /></S><Tr presentation={fade()} timing={t} />
        <S durationInFrames={D.sms}><Sms /></S><Tr presentation={fade()} timing={t} />
        <S durationInFrames={D.gap}><Gap /></S><Tr presentation={fade()} timing={t} />
        <S durationInFrames={D.pivot}><Pivot /></S><Tr presentation={fade()} timing={t} />
        <S durationInFrames={D.solve1}><Solve1 /></S><Tr presentation={slide({direction: 'from-right'})} timing={t} />
        <S durationInFrames={D.solve2}><Solve2 /></S><Tr presentation={slide({direction: 'from-right'})} timing={t} />
        <S durationInFrames={D.how}><How /></S><Tr presentation={fade()} timing={t} />
        <S durationInFrames={D.more}><More /></S><Tr presentation={fade()} timing={t} />
        <S durationInFrames={D.proof}><Proof /></S><Tr presentation={fade()} timing={t} />
        <S durationInFrames={D.end}><End /></S>
      </TransitionSeries>
    </AbsoluteFill>
  );
};
