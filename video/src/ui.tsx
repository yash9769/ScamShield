import React from 'react';
import {AbsoluteFill, Img, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig} from 'remotion';

export const C = {
  bg1: '#0A1430', bg2: '#101F45', ink: '#F4F7FF', mute: '#9FB0D6', blue: '#4A7BFF', blueD: '#1E45B4',
  gold: '#FFD88A', red: '#FF5A5F', green: '#34C38F', amber: '#FFB547', card: 'rgba(255,255,255,0.06)', line: 'rgba(255,255,255,0.14)',
};
export const FONT = 'Plex, "IBM Plex Sans", Arial, sans-serif';

export const Backdrop: React.FC<{tint?: string}> = ({tint = C.blueD}) => {
  const f = useCurrentFrame();
  const drift = Math.sin(f / 90) * 40;
  return (
    <AbsoluteFill style={{background: `radial-gradient(1200px 800px at ${30 + drift / 8}% 20%, ${tint}55, transparent 60%), linear-gradient(160deg, ${C.bg2}, ${C.bg1} 60%)`}}>
      <AbsoluteFill style={{opacity: 0.5, backgroundImage: `linear-gradient(${C.line} 1px, transparent 1px), linear-gradient(90deg, ${C.line} 1px, transparent 1px)`, backgroundSize: '96px 96px', maskImage: 'radial-gradient(ellipse at 50% 40%, #000 20%, transparent 75%)', WebkitMaskImage: 'radial-gradient(ellipse at 50% 40%, #000 20%, transparent 75%)'}} />
    </AbsoluteFill>
  );
};

/** fade + rise, springy */
export const Reveal: React.FC<{delay?: number; y?: number; children: React.ReactNode; style?: React.CSSProperties}> = ({delay = 0, y = 36, children, style}) => {
  const f = useCurrentFrame(); const {fps} = useVideoConfig();
  const p = spring({frame: f - delay, fps, config: {damping: 200, stiffness: 120}});
  return <div style={{opacity: p, transform: `translateY(${(1 - p) * y}px)`, ...style}}>{children}</div>;
};

export const H1: React.FC<{children: React.ReactNode; size?: number; color?: string}> = ({children, size = 104, color = C.ink}) => (
  <div style={{fontFamily: FONT, fontWeight: 700, fontSize: size, lineHeight: 1.06, letterSpacing: -2, color}}>{children}</div>
);
export const P: React.FC<{children: React.ReactNode; size?: number; color?: string; weight?: number}> = ({children, size = 46, color = C.mute, weight = 500}) => (
  <div style={{fontFamily: FONT, fontWeight: weight, fontSize: size, lineHeight: 1.3, color}}>{children}</div>
);

export const Chip: React.FC<{label: string; color: string; delay: number; icon?: string}> = ({label, color, delay, icon}) => (
  <Reveal delay={delay} y={24}>
    <div style={{display: 'inline-flex', alignItems: 'center', gap: 18, padding: '18px 30px', borderRadius: 999, background: `${color}22`, border: `2px solid ${color}`, fontFamily: FONT, fontWeight: 600, fontSize: 40, color: C.ink}}>
      <span style={{width: 18, height: 18, borderRadius: 9, background: color, display: 'inline-block'}} />{icon}{label}
    </div>
  </Reveal>
);

/** phone showing a real app screenshot */
export const Phone: React.FC<{src: string; height?: number; shadow?: boolean}> = ({src, height = 880, shadow = true}) => {
  const w = (height * 1179) / 1700;
  return (
    <div style={{width: w + 28, height: height + 28, borderRadius: 64, background: '#05070D', padding: 14, boxShadow: shadow ? '0 50px 120px rgba(0,0,0,.55), 0 0 0 2px #26324f' : undefined}}>
      <div style={{width: w, height, borderRadius: 50, overflow: 'hidden', background: '#fff'}}>
        <Img src={staticFile(src)} style={{width: w, height, objectFit: 'cover', display: 'block'}} />
      </div>
    </div>
  );
};

export const Logo: React.FC<{size?: number}> = ({size = 160}) => (
  <Img src={staticFile('img/logo.png')} style={{width: size, height: size, borderRadius: size * 0.22, boxShadow: '0 20px 60px rgba(74,123,255,.45)'}} />
);

export const useIn = (delay: number, damping = 200) => {
  const f = useCurrentFrame(); const {fps} = useVideoConfig();
  return spring({frame: f - delay, fps, config: {damping, stiffness: 110}});
};
export const clampMap = (f: number, a: number[], b: number[]) => interpolate(f, a, b, {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'});
