@extends('sites.layout')
@section('title', 'Collection')
@section('description', 'The ' . $house->name . ' collection: made-to-measure styles cut and sewn to your measurements. Book a fitting.')

@section('body')
    @php
        $poster = ! empty($site['hero_path']) ? asset('storage/' . $site['hero_path']) : $styles->first()?->currentVersion?->cover()?->url;
        $cats = $styles->pluck('category')->filter()->unique('id')->sortBy('name')->values();
        $audiences = collect(['female' => 'Women', 'male' => 'Men', 'child' => 'Children'])
            ->filter(fn ($label, $key) => $styles->contains('audience', $key));
        $leads = $styles->map(fn ($s) => $s->currentVersion?->lead_time_days)->filter();
        $fromPrice = $styles->map(fn ($s) => $s->currentVersion?->base_price)->filter(fn ($p) => $p > 0)->min();
        $showPrices = $site['show_prices'] ?? true;
        $booking = $base . '/contact' . ($full ? '?type=booking' : '');
    @endphp

    {{-- Hero: the house video (or picture) full width --}}
    <section class="cx-hero">
        <div class="cx-hero-media">
            @if($video)
                <video id="heroVideo" src="{{ $video }}" @if($poster) poster="{{ $poster }}" @endif muted loop playsinline autoplay data-autoplay preload="auto" aria-hidden="true"></video>
            @elseif($poster)
                <img src="{{ $poster }}" alt="">
            @endif
        </div>
        <div class="cx-hero-inner">
            <div class="container">
                <span class="cx-eyebrow cx-hero-fade" style="--d:.1s">Made to measure · {{ $house->name }}</span>
                <h1 class="cx-title cx-hero-line"><span><span style="--d:.15s">The Collection</span></span></h1>
                <p class="cx-lead cx-hero-fade" style="--d:.55s">Every piece is cut and sewn to your measurements. Choose a style, make it yours, and we'll guide you through every fitting.</p>
                <div class="cx-hero-actions cx-hero-fade" style="--d:.8s">
                    <a href="#styles" class="cx-btn cx-btn-light">See the styles <span class="arrow">↓</span></a>
                    <a href="{{ $booking }}" class="cx-btn cx-btn-ghost">{{ $full ? 'Book a fitting' : 'Get in touch' }}</a>
                </div>
            </div>
        </div>
        @if($video)<button type="button" class="cx-sound" data-sound="#heroVideo" aria-label="Sound on or off" aria-pressed="false"></button>@endif
        <span class="cx-scroll d-none d-md-block" aria-hidden="true"></span>
    </section>

    {{-- Numbers that build trust --}}
    @if($styles->isNotEmpty())
    <div class="container">
        <div class="cx-stats" data-reveal="fade">
            <div class="cx-stat"><b data-count="{{ $styles->count() }}">{{ $styles->count() }}</b><span>Styles to choose from</span></div>
            <div class="cx-stat"><b>100%</b><span>Cut to your measurements</span></div>
            <div class="cx-stat">@if($leads->isNotEmpty())<b><em data-count="{{ $leads->min() }}">{{ $leads->min() }}</em> days</b>@else<b>—</b>@endif<span>From fitting to finished</span></div>
            <div class="cx-stat">@if($showPrices && $fromPrice)<b>{{ \App\Support\Money::format($fromPrice) }}</b><span>Starting price</span>@else<b>Free</b><span>Style consultation</span>@endif</div>
        </div>
    </div>
    @endif

    {{-- The styles --}}
    <section class="cx-section" id="styles" style="padding-top:56px">
        <div class="container">
            <div class="cx-section-head" data-reveal>
                <div>
                    <span class="cx-eyebrow">Choose your style</span>
                    <h2 class="cx-h2">Designed here, made for you</h2>
                </div>
                <p class="cx-muted mb-0" style="max-width:420px">Want a different neckline, length or fabric? Every style can be changed — tell us at your fitting.</p>
            </div>

            @if($styles->isEmpty())
                <div class="store-empty" data-reveal><h5>The collection is being updated</h5><p class="text-secondary"><a href="{{ $base }}/contact" class="link">Get in touch</a> to talk about what you would like made.</p></div>
            @else
                @if($cats->count() > 1 || $audiences->count() > 1)
                <div class="cx-filters">
                    <div class="cx-chips" data-filters="#styleGrid" role="toolbar" aria-label="Filter the collection">
                        <button type="button" class="cx-chip is-active" data-filter="*" aria-pressed="true">All <small>{{ $styles->count() }}</small></button>
                        @if($audiences->count() > 1)
                            @foreach($audiences as $key => $label)
                                <button type="button" class="cx-chip" data-filter="aud-{{ $key }}" aria-pressed="false">{{ $label }} <small>{{ $styles->where('audience', $key)->count() }}</small></button>
                            @endforeach
                        @endif
                        @foreach($cats as $c)
                            <button type="button" class="cx-chip" data-filter="cat-{{ $c->id }}" aria-pressed="false">{{ $c->name }} <small>{{ $styles->where('category_id', $c->id)->count() }}</small></button>
                        @endforeach
                    </div>
                </div>
                @endif
                <div class="cx-grid" id="styleGrid" data-reveal-group=".09">
                    @foreach($styles as $s)
                        @include('sites.partials.style-card', ['s' => $s])
                    @endforeach
                </div>
                <p id="styleGrid-empty" class="text-center cx-muted mt-4" hidden>Nothing here yet — try another filter.</p>
            @endif
        </div>
    </section>

    {{-- How made-to-measure works --}}
    <section class="cx-section" style="background:#f7f5f2">
        <div class="container">
            <div class="text-center mb-5" data-reveal>
                <span class="cx-eyebrow">How it works</span>
                <h2 class="cx-h2">From first fitting to final stitch</h2>
            </div>
            <div class="cx-steps" data-reveal-group=".12">
                <div class="cx-step" data-reveal><h6>Choose a style</h6><p>Pick from the collection or bring us your own idea and inspiration pictures.</p></div>
                <div class="cx-step" data-reveal><h6>Get measured</h6><p>We take your measurements in the studio, or you send them with our secure link.</p></div>
                <div class="cx-step" data-reveal><h6>Fittings</h6><p>We cut your fabric and adjust it on you until it sits exactly right.</p></div>
                <div class="cx-step" data-reveal><h6>Collect or delivery</h6><p>Pick it up from the studio or we deliver it to your door, ready to wear.</p></div>
            </div>
        </div>
    </section>

    <div style="height:clamp(64px,8vw,120px)"></div>
    @include('sites.partials.lookbook', ['title' => 'Worn by our clients'])

    {{-- Closing call to action --}}
    <section class="cx-section pt-0">
        <div class="container">
            <div class="cx-cta" data-reveal="zoom">
                @if($poster)<img class="bg" src="{{ $poster }}" alt="" data-parallax loading="lazy">@endif
                <span class="cx-eyebrow">Something in mind?</span>
                <h2 class="cx-h2 mt-2">We'll design it with you</h2>
                <p class="cx-lead mt-3">Bring a picture, a fabric or just an idea. We'll sketch it, price it and make it to your measurements.</p>
                <div class="cx-hero-actions justify-content-center">
                    <a href="{{ $booking }}" class="cx-btn cx-btn-light">{{ $full ? 'Book a fitting' : 'Send us a message' }} <span class="arrow">→</span></a>
                    @if($waNumber)<a href="https://wa.me/{{ $waNumber }}?text={{ rawurlencode('Hello ' . $house->name . ', I would like something made.') }}" target="_blank" rel="noopener" class="cx-btn cx-btn-ghost">Chat on WhatsApp</a>@endif
                </div>
            </div>
        </div>
    </section>
@endsection
