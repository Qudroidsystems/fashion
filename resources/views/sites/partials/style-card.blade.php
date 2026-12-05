{{-- An editorial card for a made-to-measure style: second picture on hover, lead time badge, "View style" reveal. --}}
@php
    $v = $s->currentVersion;
    $pics = ($v?->images ?? collect())->values();
    $main = $pics->get(0)?->url;
    $alt = $pics->get(1)?->url;
    $showPrices = $site['show_prices'] ?? true;
    $tags = trim(($s->audience && $s->audience !== 'any' ? 'aud-' . $s->audience : '') . ' ' . ($s->category_id ? 'cat-' . $s->category_id : ''));
@endphp
<a class="cx-card" href="{{ $base }}/collection/{{ $s->public_id }}" data-reveal data-tags="{{ $tags }}">
    <div class="cx-card-media {{ $alt ? 'has-alt' : '' }}">
        @if($v?->lead_time_days)<span class="cx-card-badge">Ready in ~{{ $v->lead_time_days }} days</span>@endif
        @if($main)
            <img class="main" src="{{ $main }}" alt="{{ $s->name }}" loading="lazy">
            @if($alt)<img class="alt" src="{{ $alt }}" alt="" loading="lazy" aria-hidden="true">@endif
        @else
            @include('sites.partials-pic', ['src' => null])
        @endif
        <span class="cx-card-cta">View style <span aria-hidden="true">→</span></span>
    </div>
    <div class="cx-card-meta">
        @if($s->category)<div class="cx-card-cat">{{ $s->category->name }}</div>@endif
        <div class="cx-card-name">{{ $s->name }}</div>
        @if($showPrices && $v?->base_price > 0)<div class="cx-card-price">From {{ \App\Support\Money::format($v->base_price) }}</div>@endif
    </div>
</a>
