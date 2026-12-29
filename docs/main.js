// روابط المتاجر: حط الرابط هنا أول ما ينزل التطبيق، والزر يتفعّل لحاله.
// روابط النسخة التجريبية (APK والمتصفح) موجودة في index.html
const LINKS = {
  ios: '',      // https://apps.apple.com/app/...
  android: ''   // https://play.google.com/store/apps/details?id=...
};

const $ = (q, r = document) => r.querySelector(q), $$ = (q, r = document) => [...r.querySelectorAll(q)];
const clamp = x => Math.max(0, Math.min(1, x)), mix = (a, b, p) => a + (b - a) * p;
const seg = (t, a, b) => clamp((t - a) / (b - a));
const io = x => x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2, out = x => 1 - Math.pow(1 - x, 4);
const still = matchMedia('(prefers-reduced-motion: reduce)');
document.documentElement.classList.add('js');

$$('[data-store]').forEach(el => {
  const url = LINKS[el.dataset.store];
  if (!url) return;
  const a = document.createElement('a');
  a.className = 'store'; a.href = url; a.innerHTML = el.innerHTML;
  $('small', a).textContent = 'حمّله من';
  el.replaceWith(a);
});

// مقاس الجوال حسب الشاشة
function fit() {
  const small = innerWidth <= 820;
  const s = small ? Math.min(.86, (innerWidth - 90) / 390) : Math.max(.56, Math.min(.98, (innerHeight - 120) / 868, innerWidth * .34 / 390));
  document.documentElement.style.setProperty('--s', s.toFixed(4));
}
fit(); addEventListener('resize', fit);

const seen = (el, fn, at = .45) => {
  const o = new IntersectionObserver(es => { if (es.some(e => e.isIntersecting)) { o.disconnect(); fn(); } }, { threshold: at });
  o.observe(el);
};

// البطل: السرب يتجمع، وأفراد العيلة يمشون على الخريطة
const hero = $('.hero'), birds = $$('.fb'), ways = $$('.way'), walkers = $$('.walker');
const lens = ways.map(w => w.getTotalLength());
const span = [[.05, .5], [.36, .48], [.28, .45], [.32, .42]];
const V = [[0, 0], [-1, -.8], [1, -.8], [-2, -1.6], [2, -1.6]];
const from = [[-.1, 1.1], [1.1, .9], [-.2, .2], [1.2, .3], [.5, -.3]];
const t0 = performance.now();
let heroOn = true;
new IntersectionObserver(e => { heroOn = e[0].isIntersecting; if (heroOn && !still.matches) requestAnimationFrame(frame); }).observe(hero);
const pin0 = () => $('.hero-pin svg').getBoundingClientRect();
function drawHero(t) {
  const W = hero.clientWidth, H = hero.clientHeight, small = W <= 820, gap = small ? 44 : W * .055;
  const gone = clamp(scrollY / H), g = small ? Math.min(17, pin0().left / 5) : gap * .8;
  const pin = pin0(), top = hero.getBoundingClientRect().top;
  const X = small ? pin.left / 2 + 6 : pin.right + g * 2.3, Y = pin.top - top + (small ? 60 : 50);
  birds.forEach((b, i) => {
    const p = out(seg(t, .2 + i * .14, 2 + i * .14));
    const x = mix(from[i][0] * W, X + V[i][0] * g, p) + Math.sin(t * .9 + i) * 6;
    const y = mix(from[i][1] * H, Y + V[i][1] * g, p) + Math.cos(t * 1.1 + i * 1.4) * 9 + gone * gone * H * 1.6;
    const r = (1 - p) * (i % 2 ? -150 : 150), f = .86 + .14 * Math.sin(t * 7 + i);
    b.style.transform = `translate(${x}px,${y}px) translate(-50%,-50%) rotate(${r}deg) scaleX(${f}) scale(${small ? .5 : 1})`;
  });
  walkers.forEach((g, i) => {
    const k = .5 - .5 * Math.cos(t * (.16 + i * .03) + i * 1.3), q = ways[i].getPointAtLength(lens[i] * mix(...span[i], k));
    g.setAttribute('transform', `translate(${q.x - 60} ${q.y - 165}) scale(.6)`);
  });
}
function frame(now) { if (still.matches) return drawHero(9); drawHero((now - t0) / 1000); if (heroOn) requestAnimationFrame(frame); }
frame(t0);
still.addEventListener('change', () => requestAnimationFrame(frame));

// وينكم؟
const ask = $('.ask');
$('#askbtn').addEventListener('click', () => {
  ask.classList.remove('asked'); void ask.offsetWidth;
  setTimeout(() => ask.classList.add('asked'), still.matches ? 0 : 350);
});
seen($('.phone', ask), () => setTimeout(() => ask.classList.add('asked'), 1500), .5);

// الطريق للبيت
const eta = $('[data-screen="eta"]'), R = $('path[d^="M905"]', eta), RL = R.getTotalLength(), pin = $('.fit > div > div', eta);
const num = $$('span', eta).find(s => s.textContent.trim() === '12'), bar = $('div[style*="width: 54%"]', eta), km = $$('span', eta).find(s => s.textContent === 'باقي 8 كم');
function drive(k) {
  const q = R.getPointAtLength(RL * k * .985);
  pin.style.left = (q.x - 240) * .5417 - 60 + 'px'; pin.style.top = (q.y - 530) * .5417 - 91 + 'px';
  R.style.strokeDasharray = RL; R.style.strokeDashoffset = -RL * k;
  num.textContent = Math.max(1, Math.round(12 * (1 - k))); bar.style.width = 54 + 45 * k + '%';
  km.textContent = `باقي ${Math.max(1, Math.round(8 * (1 - k)))} كم`;
}
seen(eta, () => {
  const done = () => eta.parentNode.classList.add('arrived');
  if (still.matches) { drive(1); return done(); }
  const s = performance.now() + 500;
  requestAnimationFrame(function go(n) { const p = clamp((n - s) / 3600); drive(io(p)); p < 1 ? requestAnimationFrame(go) : done(); });
});

// النجدة: ضغط مطوّل 3 ثواني
const sos = $('.sos'), sb = $('[data-sos]'), ring = $('[data-ring]'), live = $('.sos-live');
let held = 0, down = false, last = 0;
const paint = () => { ring.style.strokeDasharray = `${held * 100} 200`; ring.style.opacity = held > .005 ? 1 : 0; };
paint();
function hold(n) {
  const d = Math.min(.05, (n - last) / 1000); last = n;
  held = clamp(held + (down ? d / 3 : -d * 1.6)); paint();
  if (held >= 1 && down) { down = false; sos.classList.remove('holding'); sos.classList.add('sent'); live.textContent = 'كذا ينرسل النداء. هذي تجربة، وما انرسل شي.'; return; }
  if (down || held > 0) requestAnimationFrame(hold);
}
function press(e) { if (down) return; e.preventDefault(); if (sos.classList.contains('sent')) { sos.classList.remove('sent'); held = 0; } down = true; live.textContent = 'كمّل، لا تشيل إصبعك'; sos.classList.add('holding'); last = performance.now(); if (e.pointerId !== undefined) sb.setPointerCapture(e.pointerId); requestAnimationFrame(hold); }
function lift() { if (!down) return; down = false; sos.classList.remove('holding'); live.textContent = 'شلتها بدري. لازم 3 ثواني عشان ما ترسل بالغلط.'; }
sb.addEventListener('pointerdown', press); ['pointerup', 'pointercancel', 'blur'].forEach(x => sb.addEventListener(x, lift));
sb.addEventListener('contextmenu', e => e.preventDefault());
sb.addEventListener('keydown', e => { if ((e.key === ' ' || e.key === 'Enter') && !e.repeat) press(e); else if (e.key === ' ' || e.key === 'Enter') e.preventDefault(); });
sb.addEventListener('keyup', lift);

// الخصوصية: وقّف المشاركة والطير يطلع من الدبوس
const priv = $('.privacy'), sw = $('#share');
sw.addEventListener('click', () => {
  const off = priv.classList.toggle('off'); sw.setAttribute('aria-checked', !off);
  $('.state', priv).textContent = off ? 'وقّفت المشاركة، ومكانك اختفى عن السرب.' : 'السرب يشوف مكانك.';
});

// كلهم وصلوا البيت: يمشي مع السكرول
const home = $('.home'), stick = $('.stick'), hp = $$('.hp'), flood = $('.flood'), house = $('.house'), ht = $('h2', home);
function gather() {
  const r = home.getBoundingClientRect(); if (r.bottom < 0 || r.top > innerHeight) return;
  const p = still.matches ? 1 : clamp(-r.top / (r.height - innerHeight)), W = stick.clientWidth, H = stick.clientHeight, w = hp[0].clientWidth, h = w * 1.37;
  const cx = W / 2, cy = H * .62, dx = Math.min(W * .32, 260), dy = Math.min(H * .2, 170);
  const A = [[-.1, .1], [1.05, .2], [1.1, 1.1], [-.15, .95]], D = [[-dx, -dy * .55], [dx, -dy * .55], [dx * .82, dy], [-dx * .82, dy]];
  hp.forEach((e, i) => { const k = io(seg(p, .02 + i * .05, .5 + i * .05)); e.style.transform = `translate(${mix(A[i][0] * W, cx + D[i][0], k) - w / 2}px,${mix(A[i][1] * H, cy + D[i][1], k) - h * .6}px)`; });
  const f = io(seg(p, .6, .86)); flood.style.transform = `scale(${f * Math.hypot(W, H) / 5})`;
  house.style.transform = `scale(${1 + .16 * Math.sin(seg(p, .58, .74) * Math.PI)})`;
  const o = out(seg(p, .74, .92)); ht.style.opacity = o; ht.style.transform = `translateY(${(1 - o) * 60}px)`;
}
addEventListener('scroll', () => requestAnimationFrame(gather), { passive: true }); addEventListener('resize', gather); gather();

seen($('.cut'), () => $('.get').classList.add('landed'), .6);
