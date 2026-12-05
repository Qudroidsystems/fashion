{{-- Motion and editorial styles for the house website (collection, style pages, lookbook, video).
     Everything respects prefers-reduced-motion. Colours follow the house colour (--primary). --}}
<style>
    /* ---------- reveal on scroll ---------- */
    .js [data-reveal] { opacity: 0; transform: translateY(28px); transition: opacity .8s cubic-bezier(.2,.65,.3,1), transform .8s cubic-bezier(.2,.65,.3,1); transition-delay: var(--d, 0s); }
    .js [data-reveal="fade"] { transform: none; }
    .js [data-reveal="zoom"] { transform: scale(.96); }
    .js [data-reveal="left"] { transform: translateX(-36px); }
    .js [data-reveal="right"] { transform: translateX(36px); }
    .js [data-reveal].is-in { opacity: 1; transform: none; }

    /* ---------- shared bits ---------- */
    .cx-eyebrow { display: inline-flex; align-items: center; gap: 10px; font-size: 12px; letter-spacing: .22em; text-transform: uppercase; font-weight: 600; }
    .cx-eyebrow::before { content: ""; width: 28px; height: 1px; background: currentColor; opacity: .7; }
    .cx-title { font-size: clamp(34px, 5.2vw, 72px); line-height: 1.02; letter-spacing: -.02em; font-weight: 500; margin: 14px 0 16px; }
    .cx-h2 { font-size: clamp(28px, 3.4vw, 44px); line-height: 1.1; letter-spacing: -.01em; font-weight: 500; margin: 10px 0 0; }
    .cx-lead { font-size: 17px; line-height: 1.65; max-width: 560px; }
    .cx-btn { display: inline-flex; align-items: center; gap: 10px; padding: 15px 26px; border-radius: 999px; font-weight: 600; font-size: 15px; text-decoration: none; border: 1px solid transparent; transition: transform .25s, background-color .25s, color .25s, box-shadow .25s; }
    .cx-btn:hover { transform: translateY(-2px); }
    .cx-btn-primary { background: var(--primary); color: #fff; box-shadow: 0 12px 30px -12px var(--primary); }
    .cx-btn-primary:hover { color: #fff; box-shadow: 0 18px 40px -14px var(--primary); }
    .cx-btn-light { background: #fff; color: #111; }
    .cx-btn-light:hover { color: #111; }
    .cx-btn-ghost { border-color: rgba(255,255,255,.55); color: #fff; backdrop-filter: blur(6px); background: rgba(255,255,255,.06); }
    .cx-btn-ghost:hover { background: rgba(255,255,255,.16); color: #fff; }
    .cx-btn-outline { border-color: var(--main, #111); color: var(--main, #111); }
    .cx-btn-outline:hover { background: var(--main, #111); color: #fff; }
    .cx-btn .arrow { transition: transform .25s; }
    .cx-btn:hover .arrow { transform: translateX(4px); }
    .cx-section { padding: clamp(64px, 8vw, 120px) 0; }
    .cx-section-head { display: flex; align-items: flex-end; justify-content: space-between; gap: 24px; flex-wrap: wrap; margin-bottom: 40px; }
    .cx-muted { color: #6b6b6b; }

    /* ---------- video / image hero ---------- */
    .cx-hero { position: relative; min-height: min(88vh, 820px); display: flex; align-items: flex-end; overflow: hidden; color: #fff; background: #111; isolation: isolate; }
    .cx-hero-media, .cx-hero-media video, .cx-hero-media img { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; }
    .cx-hero-media { z-index: -2; transform: scale(1.08); animation: cx-kenburns 18s ease-out forwards; }
    .cx-hero::after { content: ""; position: absolute; inset: 0; z-index: -1; background: linear-gradient(180deg, rgba(0,0,0,.15) 0%, rgba(0,0,0,.05) 35%, rgba(0,0,0,.72) 100%); }
    .cx-hero-inner { padding: 0 0 clamp(48px, 8vw, 96px); width: 100%; }
    .cx-hero .cx-lead { color: rgba(255,255,255,.86); }
    .cx-hero h1, .cx-hero h2, .cx-band h2, .cx-cta h2, .cx-hero .cx-eyebrow, .cx-band .cx-eyebrow, .cx-cta .cx-eyebrow { color: #fff; }
    .cx-hero-actions { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 28px; }
    .cx-hero-line > * { display: block; overflow: hidden; }
    .cx-hero-line > * > span { display: inline-block; transform: translateY(105%); animation: cx-rise 1s cubic-bezier(.2,.65,.3,1) forwards; animation-delay: var(--d, .2s); }
    .cx-hero-fade { opacity: 0; animation: cx-fadein 1s ease forwards; animation-delay: var(--d, .6s); }
    .cx-scroll { position: absolute; left: 50%; bottom: 22px; transform: translateX(-50%); width: 26px; height: 42px; border: 1.5px solid rgba(255,255,255,.7); border-radius: 14px; }
    .cx-scroll::after { content: ""; position: absolute; left: 50%; top: 8px; width: 3px; height: 8px; margin-left: -1.5px; border-radius: 2px; background: #fff; animation: cx-scrolldot 1.8s infinite; }
    .cx-sound { position: absolute; right: 22px; bottom: 22px; width: 44px; height: 44px; border-radius: 50%; border: 1px solid rgba(255,255,255,.5); background: rgba(0,0,0,.25); color: #fff; display: grid; place-items: center; cursor: pointer; backdrop-filter: blur(6px); }
    @media (max-width: 767px) { .cx-sound { top: 16px; bottom: auto; right: 16px; width: 40px; height: 40px; } .cx-card-badge { font-size: 11px; padding: 5px 9px; left: 10px; top: 10px; } .cx-card-name { font-size: 16px; } }
    @keyframes cx-kenburns { to { transform: scale(1); } }
    @keyframes cx-rise { to { transform: translateY(0); } }
    @keyframes cx-fadein { to { opacity: 1; } }
    @keyframes cx-scrolldot { 0% { opacity: 0; transform: translateY(0); } 30% { opacity: 1; } 100% { opacity: 0; transform: translateY(14px); } }

    /* ---------- stats strip ---------- */
    .cx-stats { display: grid; grid-template-columns: repeat(4, 1fr); border-bottom: 1px solid #ececec; }
    .cx-stat { padding: 34px 20px; text-align: center; border-right: 1px solid #ececec; }
    .cx-stat:last-child { border-right: 0; }
    .cx-stat b { display: block; font-size: clamp(26px, 3vw, 38px); font-weight: 500; letter-spacing: -.02em; color: var(--primary); }
    .cx-stat > span { font-size: 13px; letter-spacing: .08em; text-transform: uppercase; color: #6b6b6b; }
    .cx-stat b em { font-style: normal; }
    @media (max-width: 767px) { .cx-stats { grid-template-columns: repeat(2, 1fr); } .cx-stat:nth-child(2) { border-right: 0; } .cx-stat:nth-child(-n+2) { border-bottom: 1px solid #ececec; } }

    /* ---------- filter chips ---------- */
    .cx-filters { position: sticky; top: 0; z-index: 20; background: rgba(255,255,255,.92); backdrop-filter: blur(10px); padding: 14px 0; margin-bottom: 34px; border-bottom: 1px solid #f0f0f0; }
    .cx-chips { display: flex; gap: 10px; overflow-x: auto; scrollbar-width: none; padding-bottom: 2px; }
    .cx-chips::-webkit-scrollbar { display: none; }
    .cx-chip { flex: 0 0 auto; border: 1px solid #e2e2e2; background: #fff; color: #222; border-radius: 999px; padding: 10px 18px; font-size: 14px; font-weight: 500; cursor: pointer; transition: all .25s; }
    .cx-chip small { opacity: .55; margin-left: 4px; }
    .cx-chip:hover { border-color: #222; }
    .cx-chip.is-active { background: #111; border-color: #111; color: #fff; }

    /* ---------- editorial style cards ---------- */
    .cx-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 34px 26px; }
    .cx-grid.cols-4 { grid-template-columns: repeat(4, 1fr); }
    @media (max-width: 1199px) { .cx-grid.cols-4 { grid-template-columns: repeat(3, 1fr); } }
    @media (max-width: 991px) { .cx-grid, .cx-grid.cols-4 { grid-template-columns: repeat(2, 1fr); gap: 26px 16px; } }
    .cx-grid > .is-hidden { display: none; }
    .cx-grid > .is-leaving { opacity: 0 !important; transform: scale(.96) !important; transition: opacity .25s, transform .25s; }
    .cx-card { display: block; color: inherit; text-decoration: none; }
    .cx-card:hover { color: inherit; }
    .cx-card-media { position: relative; aspect-ratio: 3 / 4; border-radius: 18px; overflow: hidden; background: #f3f1ee; }
    .cx-card-media img, .cx-card-media .ph { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; transition: opacity .7s ease, transform 1.2s cubic-bezier(.2,.65,.3,1); }
    .cx-card-media .alt { opacity: 0; }
    .cx-card:hover .cx-card-media img { transform: scale(1.06); }
    .cx-card:hover .cx-card-media .alt { opacity: 1; }
    .cx-card:hover .cx-card-media.has-alt .main { opacity: 0; }
    .cx-card-badge { position: absolute; left: 14px; top: 14px; z-index: 2; background: rgba(255,255,255,.92); color: #111; border-radius: 999px; font-size: 12px; font-weight: 600; padding: 6px 12px; backdrop-filter: blur(4px); }
    .cx-card-cta { position: absolute; left: 14px; right: 14px; bottom: 14px; z-index: 2; display: flex; align-items: center; justify-content: center; gap: 8px; background: #fff; color: #111; border-radius: 999px; padding: 12px; font-weight: 600; font-size: 14px; transform: translateY(130%); opacity: 0; transition: transform .45s cubic-bezier(.2,.65,.3,1), opacity .45s; }
    .cx-card:hover .cx-card-cta, .cx-card:focus-visible .cx-card-cta { transform: none; opacity: 1; }
    @media (hover: none) { .cx-card-cta { display: none; } }
    .cx-card-meta { padding-top: 16px; }
    .cx-card-cat { font-size: 12px; letter-spacing: .14em; text-transform: uppercase; color: #8a8a8a; }
    .cx-card-name { font-size: 19px; font-weight: 500; margin: 4px 0 2px; }
    .cx-card-price { color: #555; font-size: 15px; }

    /* ---------- made-to-measure steps ---------- */
    .cx-steps { display: grid; grid-template-columns: repeat(4, 1fr); gap: 22px; counter-reset: step; }
    @media (max-width: 991px) { .cx-steps { grid-template-columns: repeat(2, 1fr); } }
    @media (max-width: 575px) { .cx-steps { grid-template-columns: 1fr; } }
    .cx-step { position: relative; background: #fff; border-radius: 20px; padding: 30px 26px; border: 1px solid #eee; transition: transform .35s, box-shadow .35s; }
    .cx-step:hover { transform: translateY(-6px); box-shadow: 0 24px 50px -30px rgba(0,0,0,.35); }
    .cx-step::before { counter-increment: step; content: "0" counter(step); font-size: 44px; font-weight: 500; letter-spacing: -.03em; color: var(--primary); opacity: .9; display: block; margin-bottom: 18px; }
    .cx-step h6 { font-size: 18px; margin-bottom: 8px; }
    .cx-step p { color: #666; margin: 0; font-size: 15px; line-height: 1.6; }

    /* ---------- lookbook (masonry) ---------- */
    .cx-lookbook { columns: 4 260px; column-gap: 16px; }
    .cx-look { display: block; position: relative; margin: 0 0 16px; break-inside: avoid; border-radius: 16px; overflow: hidden; cursor: zoom-in; background: #f3f1ee; }
    .cx-look img, .cx-look video { width: 100%; display: block; transition: transform 1.1s cubic-bezier(.2,.65,.3,1), filter .6s; }
    .cx-look:hover img, .cx-look:hover video { transform: scale(1.05); }
    .cx-look::after { content: "+"; position: absolute; right: 12px; bottom: 12px; width: 38px; height: 38px; border-radius: 50%; background: rgba(255,255,255,.92); color: #111; font-size: 22px; line-height: 38px; text-align: center; opacity: 0; transform: scale(.7); transition: all .35s; }
    .cx-look:hover::after { opacity: 1; transform: none; }
    .cx-look.is-video::after { content: "▶"; font-size: 13px; opacity: 1; transform: none; }

    /* ---------- video band ---------- */
    .cx-band { position: relative; overflow: hidden; color: #fff; border-radius: 28px; min-height: 520px; display: flex; align-items: center; isolation: isolate; background: #111; }
    .cx-band video, .cx-band img.bg { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; z-index: -2; }
    .cx-band::after { content: ""; position: absolute; inset: 0; z-index: -1; background: linear-gradient(90deg, rgba(0,0,0,.72) 0%, rgba(0,0,0,.25) 65%, rgba(0,0,0,.1) 100%); }
    .cx-band-inner { padding: clamp(36px, 6vw, 80px); max-width: 640px; }
    .cx-band .cx-lead { color: rgba(255,255,255,.85); }
    .cx-play { width: 74px; height: 74px; border-radius: 50%; background: rgba(255,255,255,.95); color: #111; display: inline-grid; place-items: center; border: 0; cursor: pointer; position: relative; margin-bottom: 22px; }
    .cx-play::before { content: ""; position: absolute; inset: -8px; border-radius: 50%; border: 1px solid rgba(255,255,255,.6); animation: cx-pulse 2.2s infinite; }
    @keyframes cx-pulse { 0% { transform: scale(.9); opacity: 1; } 100% { transform: scale(1.35); opacity: 0; } }

    /* ---------- style page gallery ---------- */
    .cx-gal { position: relative; }
    .cx-gal-track { display: flex; overflow-x: auto; scroll-snap-type: x mandatory; scroll-behavior: smooth; border-radius: 22px; scrollbar-width: none; background: #f3f1ee; }
    .cx-gal-track::-webkit-scrollbar { display: none; }
    .cx-gal-slide { flex: 0 0 100%; scroll-snap-align: start; aspect-ratio: 4 / 5; position: relative; overflow: hidden; cursor: zoom-in; }
    .cx-gal-slide img { width: 100%; height: 100%; object-fit: cover; transition: transform .25s ease-out; transform-origin: var(--zx, 50%) var(--zy, 50%); }
    .cx-gal-slide.is-zoom img { transform: scale(1.8); }
    .cx-gal-nav { position: absolute; top: 50%; transform: translateY(-50%); width: 46px; height: 46px; border-radius: 50%; border: 0; background: rgba(255,255,255,.92); color: #111; display: grid; place-items: center; z-index: 3; cursor: pointer; box-shadow: 0 8px 24px -12px rgba(0,0,0,.4); transition: transform .2s; }
    .cx-gal-nav:hover { transform: translateY(-50%) scale(1.08); }
    .cx-gal-nav.prev { left: 14px; } .cx-gal-nav.next { right: 14px; }
    .cx-gal-count { position: absolute; right: 16px; bottom: 16px; z-index: 3; background: rgba(0,0,0,.55); color: #fff; font-size: 12px; padding: 5px 11px; border-radius: 999px; }
    .cx-gal-thumbs { display: flex; gap: 10px; margin-top: 12px; overflow-x: auto; scrollbar-width: none; }
    .cx-gal-thumb { flex: 0 0 76px; aspect-ratio: 4 / 5; border-radius: 12px; overflow: hidden; border: 2px solid transparent; padding: 0; background: #f3f1ee; opacity: .6; transition: all .25s; cursor: pointer; }
    .cx-gal-thumb img { width: 100%; height: 100%; object-fit: cover; }
    .cx-gal-thumb.is-active { border-color: #111; opacity: 1; }
    .cx-info { position: sticky; top: 110px; }
    .cx-chiprow { display: flex; flex-wrap: wrap; gap: 8px; margin: 18px 0 22px; }
    .cx-pill { display: inline-flex; align-items: center; gap: 6px; background: var(--rgba-primary, #f6f0f3); color: var(--primary); border-radius: 999px; font-size: 13px; font-weight: 600; padding: 7px 13px; }
    .cx-mini-steps { list-style: none; padding: 0; margin: 26px 0 0; border-top: 1px solid #eee; }
    .cx-mini-steps li { display: flex; gap: 14px; padding: 14px 0; border-bottom: 1px solid #eee; font-size: 15px; color: #444; }
    .cx-mini-steps b { color: var(--primary); min-width: 26px; }
    .cx-share { background: none; border: 0; padding: 0; color: #555; font-size: 14px; text-decoration: underline; text-underline-offset: 3px; cursor: pointer; }

    /* ---------- lightbox ---------- */
    .cx-lb { position: fixed; inset: 0; z-index: 3000; background: rgba(10,10,10,.94); display: flex; align-items: center; justify-content: center; opacity: 0; visibility: hidden; transition: opacity .35s, visibility .35s; }
    .cx-lb.is-open { opacity: 1; visibility: visible; }
    .cx-lb-stage { max-width: min(92vw, 1200px); max-height: 86vh; display: flex; align-items: center; justify-content: center; }
    .cx-lb-stage img, .cx-lb-stage video { max-width: 100%; max-height: 86vh; border-radius: 10px; transform: scale(.96); opacity: 0; transition: transform .45s cubic-bezier(.2,.65,.3,1), opacity .35s; }
    .cx-lb-stage .is-ready { transform: none; opacity: 1; }
    .cx-lb button { position: absolute; border: 0; background: rgba(255,255,255,.12); color: #fff; width: 52px; height: 52px; border-radius: 50%; display: grid; place-items: center; cursor: pointer; font-size: 22px; transition: background .2s; }
    .cx-lb button:hover { background: rgba(255,255,255,.25); }
    .cx-lb .lb-close { top: 18px; right: 18px; }
    .cx-lb .lb-prev { left: 18px; top: 50%; transform: translateY(-50%); }
    .cx-lb .lb-next { right: 18px; top: 50%; transform: translateY(-50%); }
    .cx-lb .lb-meta { position: absolute; left: 0; right: 0; bottom: 18px; text-align: center; color: rgba(255,255,255,.8); font-size: 14px; }
    @media (max-width: 575px) { .cx-lb .lb-prev, .cx-lb .lb-next { display: none; } }

    /* ---------- closing call to action ---------- */
    .cx-cta { position: relative; overflow: hidden; border-radius: 28px; padding: clamp(48px, 7vw, 96px) clamp(28px, 6vw, 80px); background: #121212; color: #fff; isolation: isolate; text-align: center; }
    .cx-cta img.bg { position: absolute; left: 0; width: 100%; height: 150%; top: -25%; object-fit: cover; z-index: -2; opacity: .45; will-change: transform; }
    .cx-cta::after { content: ""; position: absolute; inset: 0; z-index: -1; background: radial-gradient(ellipse at center, rgba(0,0,0,.25), rgba(0,0,0,.75)); }
    .cx-cta .cx-lead { color: rgba(255,255,255,.85); margin: 0 auto; }

    @media (prefers-reduced-motion: reduce) {
        .js [data-reveal] { opacity: 1 !important; transform: none !important; transition: none !important; }
        .cx-hero-media, .cx-hero-line > * > span, .cx-hero-fade, .cx-play::before, .cx-scroll::after { animation: none !important; transform: none !important; opacity: 1 !important; }
    }
</style>
<script>document.documentElement.classList.add('js');</script>
