{{-- The house lookbook: a masonry gallery that opens full screen. $gallery (urls), optional $video, $title, $intro. --}}
@if($gallery->isNotEmpty() || ! empty($video))
<section class="cx-section pt-0">
    <div class="container">
        <div class="cx-section-head" data-reveal>
            <div>
                <span class="cx-eyebrow">Lookbook</span>
                <h2 class="cx-h2">{{ $title ?? 'Moments from the studio' }}</h2>
            </div>
            <p class="cx-muted mb-0" style="max-width:420px">{{ $intro ?? 'Fittings, finishing touches and the people we dress. Tap any picture to see it full screen.' }}</p>
        </div>
        <div class="cx-lookbook" data-reveal-group=".06">
            @foreach($gallery as $i => $src)
                @if($i === 1 && ! empty($video))
                    <a href="{{ $video }}" class="cx-look is-video" data-lightbox="lookbook" data-type="video" data-caption="{{ $house->name }}" data-reveal="zoom" aria-label="Play the video">
                        <video src="{{ $video }}" muted loop playsinline autoplay data-autoplay preload="metadata"></video>
                    </a>
                @endif
                <a href="{{ $src }}" class="cx-look" data-lightbox="lookbook" data-reveal="zoom" aria-label="Open picture {{ $i + 1 }}">
                    <img src="{{ $src }}" alt="{{ $house->name }} lookbook {{ $i + 1 }}" loading="lazy">
                </a>
            @endforeach
            @if($gallery->count() < 2 && ! empty($video))
                <a href="{{ $video }}" class="cx-look is-video" data-lightbox="lookbook" data-type="video" data-reveal="zoom" aria-label="Play the video">
                    <video src="{{ $video }}" muted loop playsinline autoplay data-autoplay preload="metadata"></video>
                </a>
            @endif
        </div>
    </div>
</section>
@endif
