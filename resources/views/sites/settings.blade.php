@extends('layouts.master')

@section('content')
<div class="main-content">
<div class="page-content">
<div class="container-fluid">
    @php $featured = (array) ($site['featured_style_ids'] ?? []); @endphp
    <x-cb.hero title="Website" icon="ri-global-line" subtitle="Your public site: your collection, ready-to-wear pieces and a way for new customers to reach you.">
        <x-slot:actions>@if($live)<a href="{{ $url }}" target="_blank" rel="noopener" class="cb-hero-btn"><i class="ri-external-link-line me-1"></i>Open my site</a>@endif</x-slot:actions>
    </x-cb.hero>
    @include('inventory.partials.flash')
    @if(! $allowed)<div class="cb-banner warning"><i class="ri-lock-line"></i><div>{{ app(\App\Services\Billing\Entitlements::class)->upgradeMessage($tenant, 'website') }}</div></div>@endif

    <form method="POST" action="{{ route('website.update') }}" enctype="multipart/form-data">@csrf @method('PUT')
    <div class="row g-3">
        <div class="col-xl-8">
            <x-cb.card title="Address" icon="ri-link">
                <label class="d-flex gap-2 mb-3 fw-semibold"><input type="hidden" name="enabled" value="0"><input type="checkbox" name="enabled" value="1" @checked(old('enabled', $site['enabled'] ?? false))> The website is switched on</label>
                <label class="form-label">Your website</label>
                <div><a href="{{ $url }}/" target="_blank" rel="noopener" class="font-monospace">{{ $url }}/</a></div>
                <div class="form-text">The website is the home page of this installation. Staff sign in at <span class="font-monospace">{{ url('/login') }}</span>.</div>
            </x-cb.card>

            <x-cb.card title="Words" icon="ri-text" class="mt-3">
                <div class="row g-3">
                    <div class="col-12"><label class="form-label">Headline</label><input name="headline" class="form-control" maxlength="120" value="{{ old('headline', $site['headline'] ?? '') }}" placeholder="{{ $tenant->name }}"></div>
                    <div class="col-12"><label class="form-label">Tagline</label><input name="tagline" class="form-control" maxlength="200" value="{{ old('tagline', $site['tagline'] ?? '') }}" placeholder="e.g. Bridal and occasion wear, made to measure in Lagos"></div>
                    <div class="col-12"><label class="form-label">About the house</label><textarea name="about" class="form-control" rows="5" maxlength="3000" placeholder="Who you are, what you make, what customers can expect.">{{ old('about', $site['about'] ?? '') }}</textarea></div>
                    <div class="col-md-6"><label class="form-label">Opening hours</label><textarea name="hours" class="form-control" rows="3" maxlength="300" placeholder="Mon–Fri 9am–6pm&#10;Sat 10am–4pm">{{ old('hours', $site['hours'] ?? '') }}</textarea></div>
                    <div class="col-md-6"><label class="form-label">Hero picture</label><input type="file" name="hero" class="form-control" accept="image/*">
                        <div class="form-text">A tall photo works best. Without one, the first featured style's picture is used.</div>
                        @if(! empty($site['hero_path']))<div class="d-flex align-items-center gap-2 mt-2"><img src="{{ asset('storage/' . $site['hero_path']) }}" alt="" style="width:56px;height:70px;object-fit:cover;border-radius:8px"><label class="small d-flex gap-1"><input type="checkbox" name="remove_hero" value="1"> Remove</label></div>@endif</div>
                </div>
            </x-cb.card>

            <x-cb.card title="Video & lookbook" icon="ri-movie-2-line" class="mt-3">
                <p class="small text-muted">The video plays at the top of the Collection page and in the home page; lookbook pictures appear as a gallery customers can open full screen. Fittings, finished pieces, happy clients and the workroom work best.</p>
                <div class="row g-3">
                    <div class="col-md-5">
                        <label class="form-label">Video</label>
                        @if(! empty($site['video_path']))
                            <video src="{{ asset('storage/' . $site['video_path']) }}" class="w-100 rounded mb-2" style="max-height:180px;object-fit:cover;background:#111" muted loop playsinline controls preload="metadata"></video>
                            <label class="small d-flex gap-1 mb-2"><input type="checkbox" name="remove_video" value="1"> Remove this video</label>
                        @endif
                        <input type="file" name="video" class="form-control" accept="video/mp4,video/webm,video/quicktime">
                        <div class="form-text">MP4 (or WebM / MOV), up to 50 MB. Short and silent loops of 10–30 seconds look best; landscape.</div>
                    </div>
                    <div class="col-md-7">
                        <label class="form-label">Lookbook pictures <span class="text-muted small">({{ count($site['gallery'] ?? []) }} of 12)</span></label>
                        @if(! empty($site['gallery']))
                            <div class="d-flex flex-wrap gap-2 mb-2">
                                @foreach($site['gallery'] as $path)
                                    <label class="position-relative" style="width:64px">
                                        <img src="{{ asset('storage/' . $path) }}" alt="" style="width:64px;height:80px;object-fit:cover;border-radius:8px">
                                        <span class="small d-flex gap-1 align-items-center mt-1"><input type="checkbox" name="remove_gallery[]" value="{{ $path }}"> Remove</span>
                                    </label>
                                @endforeach
                            </div>
                        @endif
                        <input type="file" name="gallery[]" class="form-control" accept="image/*" multiple>
                        <div class="form-text">Add up to 12 pictures (JPG, PNG or WebP, 5 MB each). Portrait photos look best.</div>
                    </div>
                </div>
            </x-cb.card>

            <x-cb.card title="Featured styles" icon="ri-star-line" class="mt-3">
                @if($styles->isEmpty())
                    <p class="small text-muted mb-0">Publish styles and tick “show in catalogue” to put them on your site.</p>
                @else
                    <p class="small text-muted">Pick up to six for the home page; otherwise the first six are shown. Every published style marked “show in catalogue” is in the collection.</p>
                    <div class="row">@foreach($styles as $s)<div class="col-md-4"><label class="d-flex gap-2 small"><input type="checkbox" name="featured[]" value="{{ $s->id }}" @checked(in_array($s->id, $featured))> {{ $s->name }}</label></div>@endforeach</div>
                @endif
            </x-cb.card>
        </div>
        <div class="col-xl-4">
            <x-cb.card title="Contact & social" icon="ri-chat-3-line">
                <label class="form-label">WhatsApp number</label><input name="whatsapp" class="form-control mb-3" maxlength="30" value="{{ old('whatsapp', $site['whatsapp'] ?? '') }}" placeholder="0803 123 4567">
                <label class="form-label">Instagram</label><input name="instagram" class="form-control mb-3" maxlength="60" value="{{ old('instagram', $site['instagram'] ?? '') }}" placeholder="@yourhouse">
                <label class="form-label">TikTok</label><input name="tiktok" class="form-control mb-3" maxlength="60" value="{{ old('tiktok', $site['tiktok'] ?? '') }}" placeholder="@yourhouse">
                <label class="form-label">Facebook page</label><input name="facebook" class="form-control mb-3" maxlength="100" value="{{ old('facebook', $site['facebook'] ?? '') }}" placeholder="yourhouse">
                <label class="d-flex gap-2"><input type="hidden" name="show_prices" value="0"><input type="checkbox" name="show_prices" value="1" @checked(old('show_prices', $site['show_prices'] ?? true))> Show prices on the site</label>
                <p class="small text-muted mt-3 mb-0">Phone, e-mail, logo and colour come from <a href="{{ route('settings.tenant.edit') }}">House settings</a>; addresses from Branches.</p>
            </x-cb.card>

            <button class="action-btn btn-primary-cb w-100 justify-content-center py-2 mt-3" @disabled(! $allowed)><i class="ri-save-line"></i>Save website</button>
        </div>
    </div>
    </form>
</div>
</div>
</div>
@endsection
