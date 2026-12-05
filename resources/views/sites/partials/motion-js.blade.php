{{-- Scroll reveals, count-ups, filters, lightbox, style gallery, hero/band video controls. No dependencies. --}}
<script>
(function () {
    var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    /* ---------- reveal on scroll (plus a gentle default for home-page sections) ---------- */
    document.querySelectorAll('main .heading-section, main .store-promo, main .store-style-card, main .flat-spacing .tf-grid-layout > *').forEach(function (el) {
        if (!el.hasAttribute('data-reveal') && !el.closest('[data-reveal]') && !el.closest('.swiper')) el.setAttribute('data-reveal', '');
    });
    document.querySelectorAll('[data-reveal-group]').forEach(function (group) {
        var step = parseFloat(group.getAttribute('data-reveal-group')) || 0.08;
        Array.prototype.forEach.call(group.querySelectorAll(':scope > [data-reveal]'), function (el, i) {
            el.style.setProperty('--d', Math.min(i % 6 * step, 0.5) + 's');
        });
    });
    var shown = function (el) {
        el.classList.add('is-in');
        if (el.hasAttribute('data-count')) countUp(el);
        el.querySelectorAll('[data-count]').forEach(countUp);
    };
    if (reduce || !('IntersectionObserver' in window)) {
        document.querySelectorAll('[data-reveal]').forEach(shown);
    } else {
        var io = new IntersectionObserver(function (entries) {
            entries.forEach(function (e) { if (e.isIntersecting) { shown(e.target); io.unobserve(e.target); } });
        }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });
        document.querySelectorAll('[data-reveal]').forEach(function (el) { io.observe(el); });
    }
    function countUp(el) {
        if (el.dataset.counted) return; el.dataset.counted = '1';
        var end = parseFloat(el.getAttribute('data-count')) || 0, start = performance.now(), dur = reduce ? 0 : 1400;
        var tick = function (now) {
            var p = dur ? Math.min((now - start) / dur, 1) : 1;
            el.textContent = Math.round(end * (1 - Math.pow(1 - p, 3))) + (el.getAttribute('data-suffix') || '');
            if (p < 1) requestAnimationFrame(tick);
        };
        requestAnimationFrame(tick);
    }

    /* ---------- filters ---------- */
    document.querySelectorAll('[data-filters]').forEach(function (bar) {
        var grid = document.querySelector(bar.getAttribute('data-filters'));
        if (!grid) return;
        bar.addEventListener('click', function (e) {
            var chip = e.target.closest('[data-filter]');
            if (!chip) return;
            bar.querySelectorAll('[data-filter]').forEach(function (c) { c.classList.toggle('is-active', c === chip); c.setAttribute('aria-pressed', c === chip); });
            var f = chip.getAttribute('data-filter');
            Array.prototype.forEach.call(grid.children, function (card) {
                var match = f === '*' || (' ' + card.getAttribute('data-tags') + ' ').indexOf(' ' + f + ' ') > -1;
                if (match && card.classList.contains('is-hidden')) {
                    card.classList.remove('is-hidden'); card.classList.remove('is-in');
                    requestAnimationFrame(function () { requestAnimationFrame(function () { card.classList.add('is-in'); }); });
                } else if (!match && !card.classList.contains('is-hidden')) {
                    card.classList.add('is-leaving');
                    setTimeout(function () { card.classList.add('is-hidden'); card.classList.remove('is-leaving'); }, reduce ? 0 : 260);
                }
            });
            var empty = document.querySelector(bar.getAttribute('data-filters') + '-empty');
            if (empty) setTimeout(function () { empty.hidden = !!grid.querySelector(':scope > :not(.is-hidden)'); }, 300);
        });
    });

    /* ---------- lightbox: any [data-lightbox="group"] link to an image or video ---------- */
    var lb, stage, meta, items = [], idx = 0, lastFocus;
    function buildLightbox() {
        lb = document.createElement('div');
        lb.className = 'cx-lb'; lb.setAttribute('role', 'dialog'); lb.setAttribute('aria-modal', 'true'); lb.setAttribute('aria-label', 'Gallery');
        lb.innerHTML = '<div class="cx-lb-stage"></div><button class="lb-close" aria-label="Close">✕</button>'
            + '<button class="lb-prev" aria-label="Previous">‹</button><button class="lb-next" aria-label="Next">›</button><div class="lb-meta"></div>';
        document.body.appendChild(lb);
        stage = lb.querySelector('.cx-lb-stage'); meta = lb.querySelector('.lb-meta');
        lb.querySelector('.lb-close').onclick = close;
        lb.querySelector('.lb-prev').onclick = function () { go(-1); };
        lb.querySelector('.lb-next').onclick = function () { go(1); };
        lb.addEventListener('click', function (e) { if (e.target === lb || e.target === stage) close(); });
        var x0 = null;
        lb.addEventListener('touchstart', function (e) { x0 = e.touches[0].clientX; }, { passive: true });
        lb.addEventListener('touchend', function (e) { if (x0 === null) return; var dx = e.changedTouches[0].clientX - x0; if (Math.abs(dx) > 45) go(dx < 0 ? 1 : -1); x0 = null; });
        document.addEventListener('keydown', function (e) {
            if (!lb.classList.contains('is-open')) return;
            if (e.key === 'Escape') close(); else if (e.key === 'ArrowRight') go(1); else if (e.key === 'ArrowLeft') go(-1);
        });
    }
    function show() {
        var it = items[idx], el;
        stage.innerHTML = '';
        if (it.type === 'video') {
            el = document.createElement('video'); el.src = it.src; el.controls = true; el.autoplay = true; el.playsInline = true;
            el.addEventListener('loadeddata', function () { el.classList.add('is-ready'); });
        } else {
            el = new Image(); el.alt = it.caption || ''; el.onload = function () { el.classList.add('is-ready'); }; el.src = it.src;
        }
        stage.appendChild(el);
        meta.textContent = (items.length > 1 ? (idx + 1) + ' / ' + items.length : '') + (it.caption ? (items.length > 1 ? '  ·  ' : '') + it.caption : '');
        lb.querySelector('.lb-prev').style.display = lb.querySelector('.lb-next').style.display = items.length > 1 ? '' : 'none';
    }
    function go(d) { idx = (idx + d + items.length) % items.length; show(); }
    function close() { lb.classList.remove('is-open'); stage.innerHTML = ''; document.documentElement.style.overflow = ''; if (lastFocus) lastFocus.focus(); }
    document.addEventListener('click', function (e) {
        var a = e.target.closest('[data-lightbox]');
        if (!a || e.defaultPrevented) return;
        e.preventDefault();
        if (!lb) buildLightbox();
        var group = a.getAttribute('data-lightbox');
        var links = Array.prototype.slice.call(document.querySelectorAll('[data-lightbox="' + group + '"]'));
        items = links.map(function (l) { return { src: l.getAttribute('href'), type: l.getAttribute('data-type') || 'image', caption: l.getAttribute('data-caption') || '' }; });
        idx = Math.max(0, links.indexOf(a)); lastFocus = a;
        show(); lb.classList.add('is-open'); document.documentElement.style.overflow = 'hidden';
        lb.querySelector('.lb-close').focus();
    });

    /* ---------- style page gallery: arrows, thumbnails, swipe (native scroll-snap), hover zoom ---------- */
    document.querySelectorAll('[data-gallery]').forEach(function (gal) {
        var track = gal.querySelector('.cx-gal-track'), slides = track.children, thumbs = document.querySelectorAll('[data-gallery-thumb="' + gal.id + '"]'), count = gal.querySelector('.cx-gal-count');
        var current = function () { return Math.round(track.scrollLeft / track.clientWidth); };
        var to = function (i) { i = (i + slides.length) % slides.length; track.scrollTo({ left: i * track.clientWidth, behavior: reduce ? 'auto' : 'smooth' }); };
        var sync = function () {
            var i = current();
            thumbs.forEach(function (t, k) { t.classList.toggle('is-active', k === i); });
            if (count) count.textContent = (i + 1) + ' / ' + slides.length;
        };
        track.addEventListener('scroll', function () { clearTimeout(track._t); track._t = setTimeout(sync, 60); }, { passive: true });
        gal.querySelectorAll('[data-go]').forEach(function (b) { b.addEventListener('click', function () { to(current() + parseInt(b.getAttribute('data-go'), 10)); }); });
        thumbs.forEach(function (t, k) { t.addEventListener('click', function () { to(k); }); });
        if (window.matchMedia('(hover: hover)').matches) {
            Array.prototype.forEach.call(slides, function (s) {
                s.addEventListener('mousemove', function (e) {
                    var r = s.getBoundingClientRect();
                    s.style.setProperty('--zx', ((e.clientX - r.left) / r.width * 100) + '%');
                    s.style.setProperty('--zy', ((e.clientY - r.top) / r.height * 100) + '%');
                    s.classList.add('is-zoom');
                });
                s.addEventListener('mouseleave', function () { s.classList.remove('is-zoom'); });
            });
        }
        sync();
    });

    /* ---------- background videos: play only when visible; sound toggle; parallax for CTA images ---------- */
    var vids = document.querySelectorAll('video[data-autoplay]');
    if (reduce) {
        vids.forEach(function (v) { v.removeAttribute('autoplay'); v.pause(); });
    } else if ('IntersectionObserver' in window) {
        var vio = new IntersectionObserver(function (entries) {
            entries.forEach(function (e) { var p; if (e.isIntersecting) { p = e.target.play(); if (p && p.catch) p.catch(function () {}); } else { e.target.pause(); } });
        }, { threshold: 0.15 });
        vids.forEach(function (v) { vio.observe(v); });
    }
    var OFF = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M11 5 6 9H2v6h4l5 4V5z"/><path d="m23 9-6 6M17 9l6 6"/></svg>',
        ON = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M11 5 6 9H2v6h4l5 4V5z"/><path d="M15.5 8.5a5 5 0 0 1 0 7M19 5a10 10 0 0 1 0 14"/></svg>';
    document.querySelectorAll('[data-sound]').forEach(function (b) {
        var v = document.querySelector(b.getAttribute('data-sound'));
        if (!v) return;
        var icon = function () { b.innerHTML = v.muted ? OFF : ON; };
        b.addEventListener('click', function () { v.muted = !v.muted; b.setAttribute('aria-pressed', !v.muted); icon(); if (v.paused) v.play(); });
        icon();
    });
    var para = document.querySelectorAll('[data-parallax]');
    if (para.length && !reduce) {
        var ticking = false;
        var move = function () {
            para.forEach(function (img) {
                var r = img.parentElement.getBoundingClientRect(), vh = window.innerHeight;
                if (r.bottom < 0 || r.top > vh) return;
                img.style.transform = 'translateY(' + Math.max(-60, Math.min(60, (r.top + r.height / 2 - vh / 2) * -0.08)) + 'px)';
            });
            ticking = false;
        };
        window.addEventListener('scroll', function () { if (!ticking) { requestAnimationFrame(move); ticking = true; } }, { passive: true });
        move();
    }

    /* ---------- share a style ---------- */
    document.querySelectorAll('[data-share]').forEach(function (b) {
        b.addEventListener('click', function () {
            var data = { title: document.title, url: location.href };
            if (navigator.share) { navigator.share(data).catch(function () {}); return; }
            if (navigator.clipboard) navigator.clipboard.writeText(location.href).then(function () { var t = b.textContent; b.textContent = 'Link copied'; setTimeout(function () { b.textContent = t; }, 1800); });
        });
    });
})();
</script>
