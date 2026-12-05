{{-- A wide band with the house video playing behind a message. Needs $video; $poster optional. --}}
@if(! empty($video))
<section class="cx-section pt-0">
    <div class="container">
        <div class="cx-band" data-reveal="zoom">
            <video id="bandVideo" src="{{ $video }}" @if(! empty($poster)) poster="{{ $poster }}" @endif muted loop playsinline autoplay data-autoplay preload="metadata" aria-hidden="true"></video>
            <div class="cx-band-inner">
                <a href="{{ $video }}" class="cx-play" data-lightbox="band" data-type="video" aria-label="Watch with sound"><svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z"/></svg></a>
                <span class="cx-eyebrow d-flex">{{ $eyebrow ?? 'Inside the studio' }}</span>
                <h2 class="cx-h2">{{ $heading ?? 'Cut, sewn and finished by hand' }}</h2>
                <p class="cx-lead mt-3">{{ $text ?? 'Every made-to-measure piece starts with your measurements and ends with a fitting. Come and see how we work.' }}</p>
                <div class="cx-hero-actions">
                    <a href="{{ $base }}/collection" class="cx-btn cx-btn-light">Explore the collection <span class="arrow">→</span></a>
                    <a href="{{ $base }}/contact{{ $full ? '?type=booking' : '' }}" class="cx-btn cx-btn-ghost">{{ $full ? 'Book a fitting' : 'Get in touch' }}</a>
                </div>
            </div>
        </div>
    </div>
</section>
@endif
