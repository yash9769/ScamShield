// node render.js  -> PDF (100 x 100 cm) + preview PNG from poster.html
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const b = await chromium.launch({ args: ['--allow-file-access-from-files'] });
  const pg = await b.newPage({ viewport: { width: 3780, height: 3780 } });
  await pg.goto('file://' + path.join(__dirname, 'poster.html'));
  await pg.waitForTimeout(800);
  const over = await pg.evaluate(() => {
    const r = [];
    document.querySelectorAll('.col').forEach((c, i) => { let h=0; c.querySelectorAll('section').forEach(s=>h+=s.getBoundingClientRect().height+30); r.push(['col' + (i + 1) + ' need', Math.round(h-30), 'have', c.clientHeight]); });
    
    const p = document.querySelector('.poster'); r.push(['poster', p.scrollHeight, p.clientHeight]);
    const bt = document.querySelector('.bottom').getBoundingClientRect(); r.push(['bottom', Math.round(bt.top), Math.round(bt.bottom)]);
    return r;
  });
  console.log(JSON.stringify(over));
  await pg.pdf({ path: path.join(__dirname, 'ScamShield_Aavishkar_Poster_v2.pdf'), width: '1000mm', height: '1000mm', printBackground: true });
  await pg.screenshot({ path: path.join(__dirname, 'poster_preview.png') });
  // High-resolution raster copy: 7560 x 7560 px = about 190 dpi on the 1 m x 1 m sheet.
  const ctx = await b.newContext({ viewport: { width: 3780, height: 3780 }, deviceScaleFactor: 2 });
  const pg2 = await ctx.newPage();
  await pg2.goto('file://' + path.join(__dirname, 'poster.html'));
  await pg2.waitForTimeout(1200);
  await pg2.screenshot({ path: path.join(__dirname, 'ScamShield_Aavishkar_Poster_v2_7560px.png') });
  await b.close();
})();
