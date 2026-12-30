// روابط المتاجر: حط الرابط هنا أول ما ينزل التطبيق، والاسم يصير رابط لحاله.
// Store links: fill these in at launch and the names become links.
const LINKS = {
  ios: '',      // https://apps.apple.com/app/...
  android: ''   // https://play.google.com/store/apps/details?id=...
};

const $ = (q, r = document) => r.querySelector(q), $$ = (q, r = document) => [...r.querySelectorAll(q)];
const clamp = x => Math.max(0, Math.min(1, x)), mix = (a, b, p) => a + (b - a) * p, seg = (t, a, b) => clamp((t - a) / (b - a));
const io = x => x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2, out = x => 1 - Math.pow(1 - x, 4);
const still = matchMedia('(prefers-reduced-motion: reduce)'), NS = 'http://www.w3.org/2000/svg';
document.documentElement.classList.add('js');

$$('[data-store]').forEach(el => {
  const url = LINKS[el.dataset.store]; if (!url) return;
  const a = document.createElement('a'); a.href = url; a.textContent = el.textContent; el.replaceChildren(a);
});
const seen = (el, fn, at = .5) => { const o = new IntersectionObserver(e => { if (e.some(x => x.isIntersecting)) { o.disconnect(); fn(); } }, { threshold: at }); o.observe(el); };

/* The journey: the bird leaves the hero emblem, follows the line, and lands in the logo. */
const main = $('main'), trail = $('#trail'), lead = $('#lead'), emblem = $('.emblem'), slot = $('.slot'), get = $('.get'), mark = $('.mark'), cutter = $('.cutter');
let segs = [], narrow = false, end = null, startBox = null;
const box = el => { const r = el.getBoundingClientRect(), m = main.getBoundingClientRect(); return { x: r.left - m.left + r.width / 2, t: r.top - m.top, b: r.bottom - m.top, w: r.width, h: r.height, y: r.top - m.top + r.height / 2 }; };
function layout() {
  narrow = innerWidth <= 860;
  const s = narrow ? Math.min(.84, (innerWidth - 76) / 390) : Math.max(.6, Math.min(.86, (innerHeight - 110) / 780));
  document.documentElement.style.setProperty('--s', s.toFixed(4));
  trail.replaceChildren(); segs = [];
  if (narrow) return;
  const stops = [...$$('.phone'), $('.me'), $('.cage')].map(box), hero = box(emblem), home = box($('.home')), g = box(get);
  const cage = stops.at(-1); { const k = cage.h / 400; cage.t += 110 * k; cage.b = cage.t + 275 * k; cage.x -= 5 * k; }
  slot.style.transform = ''; startBox = box(slot);
  const c = cutter.getBoundingClientRect(), m = main.getBoundingClientRect();
  end = { x: c.left - m.left + c.width / 2, y: c.top - m.top + c.height / 2, w: c.width };
  const add = (x1, y1, x2, y2, tone) => {
    const p = document.createElementNS(NS, 'path'), h = (y2 - y1) * .55;
    p.setAttribute('d', `M${x1} ${y1}C${x1} ${y1 + h} ${x2} ${y2 - h} ${x2} ${y2}`); p.style.stroke = tone; trail.append(p);
    const len = p.getTotalLength(); p.style.strokeDasharray = len; segs.push({ p, len, y1, y2 });
  };
  const gap = 14, T = '#7CC7C0', W = '#5FC3BB';
  add(hero.x, hero.b + gap, stops[0].x, stops[0].t - gap, T);
  // from stop to stop, in a lighter line where it meets the night
  for (let i = 1; i < stops.length; i++) add(stops[i - 1].x, stops[i - 1].b + gap, stops[i].x, stops[i].t - gap, i === 3 || i === 4 ? W : T);
  add(g.x, g.t + 4, end.x, box(mark).t - 22, T);
  at = null; fly();
}
const atY = (s, y) => { let a = 0, b = s.len; for (let i = 0; i < 18; i++) { const m = (a + b) / 2; s.p.getPointAtLength(m).y < y ? a = m : b = m; } return a; };
let at = null, raf = 0;
const bands = () => $$('main > section').map(s => [s.offsetTop, s.classList.contains('mist') ? '#0A8F86' : '#FFFFFF', s]);
function fly() {
  raf = 0; if (narrow) return;
  const goal = scrollY + innerHeight * mix(.5, .62, clamp(scrollY / innerHeight));
  if (at === null || still.matches) at = still.matches ? 1e9 : goal; else at += (goal - at) * .14;
  const s0 = segs[0], leave = clamp(scrollY / (innerHeight * .22));
  let x = startBox.x, y = startBox.y, r = 0, w = startBox.w, vis = 0, col = '#fff';
  for (const s of segs) {
    const l = at <= s.y1 ? 0 : at >= s.y2 ? s.len : atY(s, at); s.p.style.strokeDashoffset = s.len - l;
    if (at > s.y1 && at < s.y2) { const p = s.p.getPointAtLength(l), q = s.p.getPointAtLength(Math.min(s.len, l + 6)), o = s.p.getPointAtLength(Math.max(0, l - 6)); x = p.x; y = p.y; r = Math.atan2(q.y - o.y, q.x - o.x) * 57.3 - 90; w = 62; vis = Math.min(1, (at - s.y1) / 40, (s.y2 - at) / 40); }
  }
  const last = segs.at(-1), landing = seg(at, last.y2, last.y2 + 130);
  if (landing > 0) { const p = last.p.getPointAtLength(last.len); const k = io(landing); x = mix(p.x, end.x, k); y = mix(p.y, end.y, k); r = 0; w = mix(62, end.w, k); vis = 1; }
  const landed = landing >= 1; get.classList.toggle('landed', landed); if (landed) vis = 0;
  if (landing > .25) col = '#0A8F86'; else { const under = bands().filter(b => b[0] <= y).at(-1); if (under) col = under[1]; }
  // the hero slot lifts out of the pin and drops to the tip before the line begins
  const drop = io(leave), h = emblem.clientHeight / 281; slot.style.transform = `translateY(${drop * 175}px) scale(${mix(1, .3, drop)})`; slot.style.fill = '#0A8F86'; slot.style.opacity = 1 - seg(leave, .85, 1);
  lead.style.opacity = vis; lead.style.width = w + 'px'; lead.firstElementChild.setAttribute('fill', col);
  lead.style.transform = `translate(${x - w / 2}px,${y - w * .36}px) rotate(${r}deg) scaleX(${landing > 0 ? 1 : 1 - .16 * Math.abs(Math.sin(at / 46))})`;
  if (!still.matches && Math.abs(goal - at) > .4) raf = requestAnimationFrame(fly);
}
const kick = () => { if (!raf) raf = requestAnimationFrame(fly); };
addEventListener('scroll', kick, { passive: true });
seen(mark, () => { if (narrow) get.classList.add('landed'); }, .6);

/* Small lights travel the streets inside the emblem. */
const dots = $('#dots'), streets = ['M835 890L855 1010', 'M470 520L680 487', 'M480 1200L520 1410', 'M300 1085L440 1062'];
const tones = ['#12304A', '#0A8F86', '#F2A93B', '#3CC9BC'];
const walk = streets.map((d, i) => { const p = document.createElementNS(NS, 'path'); p.setAttribute('d', d); const c = document.createElementNS(NS, 'circle'); c.setAttribute('r', 30); c.setAttribute('fill', tones[i]); c.setAttribute('stroke', '#fff'); c.setAttribute('stroke-width', 10); dots.append(c); return { p, c, len: p.getTotalLength() }; });
let heroOn = true;
function lights(n) { walk.forEach((w, i) => { const k = .5 - .5 * Math.cos((still.matches ? 9 : n / 1000) * (.3 + i * .05) + i * 1.7), q = w.p.getPointAtLength(w.len * k); w.c.setAttribute('cx', q.x); w.c.setAttribute('cy', q.y); }); if (heroOn && !still.matches) requestAnimationFrame(lights); }
new IntersectionObserver(e => { const was = heroOn; heroOn = e[0].isIntersecting; if (heroOn && !was) requestAnimationFrame(lights); }).observe(emblem); lights(0);

/* Ask the flock */
const answers = $$('.ans').map(a => [a, a.textContent]), ask = $('#ask'); let replies = [];
const answer = () => { replies.forEach(clearTimeout); replies = answers.map(([a], i) => setTimeout(() => { a.textContent = a.dataset.a; a.classList.add('in'); }, still.matches ? 0 : 500 + i * 900)); };
$('#askbtn').addEventListener('click', () => { answers.forEach(([a, wait]) => { a.textContent = wait; a.classList.remove('in'); }); answer(); });
seen($('.phone', ask), () => setTimeout(answer, 500));

/* Dad drives home, then the arrival alert drops in */
const mapS = $('[data-screen="map"]'), route = $('.route', mapS), RL = route.getTotalLength(), dad = $('.dadpin'), state = $('.dadstate');
function drive(k) { const q = route.getPointAtLength(RL * mix(.12, 1, k)); dad.style.transform = `translate(${(q.x - 240) * .5417 - 29}px,${(q.y - 380) * .5417 - 78}px)`; route.style.strokeDasharray = RL; route.style.strokeDashoffset = -RL * mix(.12, 1, k); }
drive(0);
seen(mapS, () => {
  const done = () => { mapS.classList.add('arrived'); state.textContent = state.dataset.home; };
  if (still.matches) { drive(1); return done(); }
  const s = performance.now() + 400; requestAnimationFrame(function go(n) { const p = clamp((n - s) / 3400); drive(io(p)); p < 1 ? requestAnimationFrame(go) : done(); });
});

/* Coming to the meeting, or not */
const way = $('#way'), come = $('#comebtn'), swap = (e, on) => { e.textContent = on ? e.dataset.b : e.dataset.a; };
come.addEventListener('click', () => { const on = way.classList.toggle('coming'); [come, $('.cnt', way), $('.mine', way)].forEach(e => swap(e, on)); });

/* The day: the list, or the way */
const day = $('.s-day'), views = $$('[data-view]');
const look = v => { day.classList.toggle('hist', v === 'hist'); day.classList.toggle('route', v === 'route'); views.forEach(b => b.setAttribute('aria-pressed', b.dataset.view === v)); };
look('hist'); views.forEach(b => b.addEventListener('click', () => look(b.dataset.view)));

/* The widget asks without opening the app */
const wask = $('.wask'), wtext = $('b', wask); let wt = [];
$('#widbtn').addEventListener('click', () => { wt.forEach(clearTimeout); wask.classList.add('tap'); wtext.textContent = wtext.dataset.b; wt = [setTimeout(() => wask.classList.remove('tap'), 180), setTimeout(() => { wtext.textContent = wtext.dataset.c; }, 1100), setTimeout(() => { wtext.textContent = wtext.dataset.a; }, 4200)]; });

/* SOS: hold for three seconds */
const sos = $('#help'), sb = $('[data-sos]'), ring = $('[data-ring]'), live = $('.sos-live');
let held = 0, down = false, last = 0;
const paint = () => { ring.setAttribute('stroke-dasharray', `${held * 100} 200`); ring.style.opacity = held > .005 ? 1 : 0; }; paint();
function hold(n) {
  const d = Math.max(0, Math.min(.05, (n - last) / 1000)); last = n; held = clamp(held + (down ? d / 3 : -d * 1.6)); paint();
  if (held >= 1 && down) { down = false; sos.classList.remove('holding'); sos.classList.add('sent'); live.textContent = live.dataset.done; return; }
  if (down || held > 0) requestAnimationFrame(hold);
}
function press(e) { if (down) return; e.preventDefault(); if (sos.classList.contains('sent')) { sos.classList.remove('sent'); held = 0; } down = true; live.textContent = live.dataset.hold; sos.classList.add('holding'); last = performance.now(); if (e.pointerId !== undefined) sb.setPointerCapture(e.pointerId); requestAnimationFrame(hold); }
function lift() { if (!down) return; down = false; sos.classList.remove('holding'); live.textContent = live.dataset.early; }
sb.addEventListener('pointerdown', press); ['pointerup', 'pointercancel', 'blur', 'keyup'].forEach(x => sb.addEventListener(x, lift));
sb.addEventListener('contextmenu', e => e.preventDefault());
sb.addEventListener('keydown', e => { if (e.key !== ' ' && e.key !== 'Enter') return; e.preventDefault(); if (!e.repeat) press(e); });

/* The chat fills up, and the button turns it into a call */
const talk = $('#talk'), callBtn = $('#callbtn'), callState = $('#callstate');
let ringing = 0, ticking = 0;
seen($('.phone', talk), () => talk.classList.add('chatting'));
callBtn.addEventListener('click', () => {
  const on = talk.classList.toggle('calling');
  clearTimeout(ringing); clearInterval(ticking);
  callBtn.textContent = on ? callBtn.dataset.end : callBtn.dataset.call; callState.textContent = callState.dataset.ring; talk.classList.remove('live');
  if (!on) return;
  ringing = setTimeout(() => {
    let t = 0; const show = () => { callState.textContent = `00:${String(t++ % 60).padStart(2, '0')}`; };
    talk.classList.add('live'); show(); ticking = setInterval(show, 1000);
  }, 2200);
});

/* Dress the pin */
const me = $('.me'), myFace = $('#myface'), myBird = $('#mybird');
const press1 = (group, b) => $$('button', group).forEach(x => x.setAttribute('aria-pressed', x === b));
const pop = () => { me.classList.remove('pop'); void me.offsetWidth; me.classList.add('pop'); };
$$('[data-face]').forEach(b => b.addEventListener('click', () => {
  const bird = b.dataset.face === 'bird'; press1(b.parentNode, b);
  myFace.toggleAttribute('hidden', bird); myBird.toggleAttribute('hidden', !bird);
  if (!bird) myFace.setAttribute('href', '#f-' + b.dataset.face);
  $('#myname').textContent = b.dataset.name; pop();
}));
$$('[data-ink]').forEach(b => b.addEventListener('click', () => { press1(b.parentNode, b); me.style.setProperty('--c', b.dataset.ink); pop(); }));

/* Pause sharing: the bird leaves the pin */
const priv = $('#privacy'), sw = $('#share'), st = $('.state');
sw.addEventListener('click', () => { const off = priv.classList.toggle('off'); sw.setAttribute('aria-checked', !off); st.textContent = off ? st.dataset.off : st.dataset.on; });

/* Everyone comes home, in flock formation */
const home = $('.home'), stick = $('.stick'), hp = $$('.hp'), flood = $('.flood'), house = $('.house'), ht = $('h2', home);
function gather() {
  const r = home.getBoundingClientRect(); if (r.bottom < 0 || r.top > innerHeight) return;
  const p = still.matches ? 1 : clamp(-r.top / (r.height - innerHeight)), W = stick.clientWidth, H = stick.clientHeight, w = hp[0].clientWidth, h = w * 1.37;
  const dx = Math.min(W * .2, 170), dy = Math.min(H * .09, 74), cx = W / 2, cy = H * .72;
  const V = [[-2, -2.6], [2, -2.6], [1, -1.5], [-1, -1.5]].map(([a, b]) => [a * dx * .98, b * dy]), A = [[-.12, .1], [1.1, .16], [1.1, .95], [-.14, .9]];
  hp.forEach((e, i) => { const k = io(seg(p, .02 + i * .05, .5 + i * .05)); e.style.transform = `translate(${mix(A[i][0] * W, cx + V[i][0], k) - w / 2}px,${mix(A[i][1] * H, cy + V[i][1], k) - h / 2}px)`; });
  flood.style.transform = `scale(${io(seg(p, .6, .86)) * Math.hypot(W, H) / 5})`; house.style.transform = `scale(${1 + .1 * Math.sin(seg(p, .58, .74) * Math.PI)})`;
  const o = out(seg(p, .74, .92)); ht.style.opacity = o; ht.style.transform = `translateY(${(1 - o) * 40}px)`;
}
addEventListener('scroll', () => requestAnimationFrame(gather), { passive: true });
const relayout = () => { layout(); gather(); };
addEventListener('resize', relayout); addEventListener('load', relayout); document.fonts.ready.then(relayout); relayout();
