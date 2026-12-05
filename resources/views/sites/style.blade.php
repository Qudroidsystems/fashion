@extends('sites.layout')
@section('title', $style->name)
@section('description', \Illuminate\Support\Str::limit($style->currentVersion?->description ?: ($style->name . ' — made to measure by ' . $house->name), 155))

@section('body')
    @php
        $v = $style->currentVersion;
        $images = ($v?->images ?? collect())->values();
        $showPrices = $site['show_prices'] ?? true;
        $booking = $base . '/contact?style=' . $style->public_id . ($full ? '&type=booking' : '');
        $audience = \App\Models\FashionStyle::AUDIENCES[$style->audience] ?? null;
    @endphp
    <div class="tf-breadcrumb"><div class="container"><div class="tf-breadcrumb-wrap"><div class="tf-breadcrumb-list">
        <a href="{{ $base ?: '/' }}" class="text text-caption-1">Home</a><i class="icon icon-arrRight"></i>
        <a href="{{ $base }}/collection" class="text text-caption-1">Collection</a><i class="icon icon-arrRight"></i>
        <span class="text text-caption-1">{{ $style->name }}</span>
    </div></div></div></div>

    <section class="cx-section" style="padding-top:28px">
        <div class="container">
            <div class="row g-5">
                <div class="col-lg-7" data-reveal="left">
                    <div class="cx-gal" id="styleGallery" data-gallery>
                        <div class="cx-gal-track">
                            @forelse($images as $i => $img)
                                <a class="cx-gal-slide" href="{{ $img->url }}" data-lightbox="style" data-caption="{{ $img->caption ?? $style->name }}" aria-label="Open picture {{ $i + 1 }} full screen">
                                    <img src="{{ $img->url }}" alt="{{ $img->caption ?? $style->name }}" loading="{{ $i ? 'lazy' : 'eager' }}">
                                </a>
                            @empty
                                <div class="cx-gal-slide">@include('sites.partials-pic', ['src' => null])</div>
                            @endforelse
                        </div>
                        @if($images->count() > 1)
                            <button type="button" class="cx-gal-nav prev" data-go="-1" aria-label="Previous picture">‹</button>
                            <button type="button" class="cx-gal-nav next" data-go="1" aria-label="Next picture">›</button>
                            <span class="cx-gal-count">1 / {{ $images->count() }}</span>
                        @endif
                    </div>
                    @if($images->count() > 1)
                        <div class="cx-gal-thumbs">
                            @foreach($images as $i => $img)
                                <button type="button" class="cx-gal-thumb {{ $i ? '' : 'is-active' }}" data-gallery-thumb="styleGallery" aria-label="Show picture {{ $i + 1 }}"><img src="{{ $img->url }}" alt="" loading="lazy"></button>
                            @endforeach
                        </div>
                    @endif
                </div>

                <div class="col-lg-5" data-reveal="right">
                    <div class="cx-info">
                        <span class="cx-eyebrow" style="color:var(--primary)">{{ $style->category?->name ?? 'Made to measure' }}</span>
                        <h1 class="cx-h2 mt-2" style="font-size:clamp(30px,3.2vw,44px)">{{ $style->name }}</h1>
                        @if($showPrices && $v?->base_price > 0)<div class="mt-3" style="font-size:22px">From <b>{{ \App\Support\Money::format($v->base_price) }}</b></div>@endif

                        <div class="cx-chiprow">
                            <span class="cx-pill">✂ Made to measure</span>
                            @if($v?->lead_time_days)<span class="cx-pill">⏱ Ready in about {{ $v->lead_time_days }} days</span>@endif
                            @if($audience && $style->audience !== 'any')<span class="cx-pill">{{ $audience }}</span>@endif
                            @if($v?->fabric_quantity)<span class="cx-pill">Uses about {{ rtrim(rtrim(number_format((float) $v->fabric_quantity, 1), '0'), '.') }} {{ $v->fabric_unit ?? 'yd' }} of fabric</span>@endif
                        </div>

                        @if($v?->description)<p class="cx-lead" style="white-space:pre-line;font-size:16px;color:#444">{{ $v->description }}</p>@endif

                        @if(! empty($v?->price_options))
                            <h6 class="mt-4 mb-2">Make it yours</h6>
                            <ul class="store-opts">@foreach($v->price_options as $o)<li><span>{{ $o['label'] }}</span>@if($showPrices)<span class="text-secondary">+{{ \App\Support\Money::format($o['amount']) }}</span>@endif</li>@endforeach</ul>
                        @endif

                        <a href="{{ $booking }}" class="cx-btn cx-btn-primary w-100 justify-content-center mt-4">{{ $full ? 'Book a fitting for this style' : 'Ask about this style' }} <span class="arrow">→</span></a>
                        @if($waNumber)
                            <a href="https://wa.me/{{ $waNumber }}?text={{ rawurlencode('Hello ' . $house->name . ', I am interested in the ' . $style->name . ' style.') }}" target="_blank" rel="noopener" class="cx-btn cx-btn-outline w-100 justify-content-center mt-2"><i class="icon icon-whatsapp"></i> Ask on WhatsApp</a>
                        @endif
                        <div class="text-center mt-3"><button type="button" class="cx-share" data-share>Share this style</button></div>

                        <ul class="cx-mini-steps">
                            <li><b>01</b><span>Book a fitting or send us a message about this style.</span></li>
                            <li><b>02</b><span>We take your measurements and help you choose the fabric.</span></li>
                            <li><b>03</b><span>We cut and sew it, with a fitting before it's finished.</span></li>
                        </ul>
                    </div>
                </div>
            </div>
        </div>
    </section>

    @include('sites.partials.video-band', ['poster' => $images->first()?->url, 'heading' => 'Made in our studio, for you'])

    @if($more->isNotEmpty())
    <section class="cx-section pt-0">
        <div class="container">
            <div class="cx-section-head" data-reveal>
                <div><span class="cx-eyebrow">More from the collection</span><h2 class="cx-h2">You may also like</h2></div>
                <a href="{{ $base }}/collection" class="cx-btn cx-btn-outline">See everything <span class="arrow">→</span></a>
            </div>
            <div class="cx-grid cols-4" data-reveal-group=".09">
                @foreach($more as $s)
                    @include('sites.partials.style-card', ['s' => $s])
                @endforeach
            </div>
        </div>
    </section>
    @endif
@endsection
