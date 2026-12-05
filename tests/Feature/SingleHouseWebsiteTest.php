<?php

use App\Models\FashionStyle;
use App\Models\Product;
use App\Models\StoreBanner;
use App\Models\Tenant;
use App\Models\User;
use App\Support\Tenancy\CurrentTenant;
use App\Support\Website\DefaultWebsite;
use Illuminate\Support\Facades\Storage;

beforeEach(function () {
    Storage::fake('public');
    $this->seed();   // what a fresh installation runs: permissions, the house and its owner, the website's default content
    $this->house = Tenant::where('slug', config('tenancy.default_tenant'))->firstOrFail();
    $this->owner = User::where('email', env('FHMP_ADMIN_EMAIL', 'admin@fashionhouse.test'))->firstOrFail();
});

it('opens the house website at / with its default content', function () {
    $this->get('/')->assertOk()
        ->assertSee('Made for every occasion')->assertSee('Tailored for him')->assertSee('Designed around you')   // hero slides
        ->assertSee('Soft knits, easy layers')                                                             // promo tile
        ->assertSee('Belted trench coat')->assertSee('Denim overshirt')                                          // products
        ->assertSee('Silk slip gown')                                                                            // made-to-measure
        ->assertSee('About ' . $this->house->name)->assertSee('Free delivery in Lagos');

    $this->get('/shop')->assertOk()->assertSee('Shearling-collar jacket')->assertSee('₦145,000');
    $this->get('/collection')->assertOk()->assertSee('Tailored wrap coat')->assertSee('Bespoke shirt');
    $this->get('/contact')->assertOk();
    foreach (['shipping', 'returns', 'terms', 'privacy', 'size-guide'] as $page) {
        $this->get('/pages/' . $page)->assertOk();
    }
    $dress = CurrentTenant::run($this->house, fn () => Product::where('name', 'Belted trench coat')->first());
    $this->get('/product/' . $dress->slug)->assertOk()->assertSee('Add to basket')->assertSee('₦85,000');

    // Pictures were copied into the house's storage.
    CurrentTenant::run($this->house, function () {
        expect(StoreBanner::where('placement', 'hero')->count())->toBe(3)
            ->and(StoreBanner::where('placement', 'promo')->count())->toBe(2)
            ->and(Product::whereNotNull('image_path')->count())->toBe(count(DefaultWebsite::PRODUCTS))
            ->and(FashionStyle::inCatalogue()->count())->toBe(count(DefaultWebsite::STYLES));
        Storage::disk('public')->assertExists(StoreBanner::first()->image_path);
    });
});

it('only fills what is empty, so running it again changes nothing', function () {
    $this->house->refresh();
    $settings = $this->house->settings;
    $settings['website']['tagline'] = 'Our own words';
    $this->house->forceFill(['settings' => $settings])->save();

    expect(app(DefaultWebsite::class)->install($this->house->fresh()))->toBe([]);
    $this->artisan('fhmp:website-defaults')->expectsOutputToContain('Nothing to add')->assertSuccessful();

    $this->get('/')->assertSee('Our own words');
    CurrentTenant::run($this->house, fn () => expect(Product::count())->toBe(count(DefaultWebsite::PRODUCTS)));
});

it('is one fashion house: no sign-up, landing page, house switching, plans or platform screens', function () {
    expect(config('tenancy.mode'))->toBe('single')->and(config('billing.enabled'))->toBeFalse();

    foreach (['/register', '/welcome', '/billing', '/platform/tenants', '/platform/plans', '/s/' . $this->house->slug] as $url) {
        $this->get($url)->assertNotFound();
    }
    $this->post('/switch-tenant')->assertNotFound();

    $this->get('/login')->assertOk()->assertDontSee('Create your account');
    $this->actingAs($this->owner)->get('/dashboard')->assertOk()->assertSee($this->house->name)
        ->assertDontSee('Plan &amp; billing', false)->assertDontSee('Fashion Houses');
    $this->actingAs($this->owner)->get('/website')->assertOk()->assertSee(url('/'))->assertDontSee('name="slug"', false);

    // Saving the website settings never changes the house's address.
    $this->actingAs($this->owner)->put('/website', ['enabled' => 1, 'slug' => 'something-else', 'headline' => 'New headline', 'show_prices' => 1])->assertRedirect();
    expect($this->house->fresh()->slug)->toBe(config('tenancy.default_tenant'))
        ->and($this->house->fresh()->setting('website.headline'))->toBe('New headline');
    $this->get('/')->assertOk();
});

it('shows a polite page with a staff sign-in link when the website is switched off', function () {
    $this->actingAs($this->owner)->put('/website', ['enabled' => 0])->assertRedirect();
    auth()->logout();
    $this->get('/')->assertNotFound()->assertSee('switched off')->assertSee(route('login'), false);
});

it('shows the collection with its video, filters, lookbook and style galleries', function () {
    $site = $this->house->fresh()->setting('website');
    expect($site['video_path'])->not->toBeEmpty()->and($site['gallery'])->toHaveCount(count(DefaultWebsite::GALLERY));

    $this->get('/collection')->assertOk()
        ->assertSee('The Collection')->assertSee('<video id="heroVideo"', false)
        ->assertSee('data-filter="aud-female"', false)->assertSee('data-filter="aud-male"', false)
        ->assertSee('Worn by our clients')->assertSee('data-lightbox="lookbook"', false)
        ->assertSee('From first fitting to final stitch');
    $this->get('/')->assertOk()->assertSee('Inside the studio')->assertSee('data-lightbox="lookbook"', false);

    $coat = CurrentTenant::run($this->house, fn () => FashionStyle::where('name', 'Tailored wrap coat')->first());
    $this->get('/collection/' . $coat->public_id)->assertOk()
        ->assertSee('data-gallery', false)->assertSee('data-lightbox="style"', false)->assertSee('1 / 2')
        ->assertSee('Ready in about 21 days')->assertSee('You may also like');
});

it('lets the owner upload and remove the website video and lookbook pictures', function () {
    $site = fn () => $this->house->fresh()->setting('website');
    $old = $site()['gallery'][0];

    $this->actingAs($this->owner)->put('/website', [
        'enabled' => 1, 'show_prices' => 1,
        'video' => \Illuminate\Http\UploadedFile::fake()->create('studio.mp4', 2048, 'video/mp4'),
        'gallery' => [\Illuminate\Http\UploadedFile::fake()->image('a.jpg', 800, 1000)],
        'remove_gallery' => [$old],
    ])->assertRedirect()->assertSessionHasNoErrors();

    $after = $site();
    expect($after['gallery'])->toHaveCount(12)->not->toContain($old)
        ->and($after['video_path'])->toEndWith('.mp4');
    Storage::disk('public')->assertExists($after['video_path']);
    Storage::disk('public')->assertMissing($old);

    // A 13th picture is not added; removing the video works.
    $this->actingAs($this->owner)->put('/website', ['enabled' => 1, 'remove_video' => 1, 'gallery' => [\Illuminate\Http\UploadedFile::fake()->image('b.jpg')]])->assertRedirect();
    expect($site()['gallery'])->toHaveCount(12)->and($site()['video_path'])->toBeNull();
    $this->get('/collection')->assertOk()->assertDontSee('<video id="heroVideo"', false);

    // Only videos are accepted as the video.
    $this->actingAs($this->owner)->put('/website', ['enabled' => 1, 'video' => \Illuminate\Http\UploadedFile::fake()->create('notes.pdf', 10, 'application/pdf')])
        ->assertSessionHasErrors('video');
});
