<?php

use App\Models\Customer;
use App\Models\MeasurementTemplate;
use App\Models\SiteEnquiry;
use App\Models\Tenant;
use App\Services\Catalogue\StyleService;
use App\Support\Tenancy\CurrentTenant;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Notification;

beforeEach(function () {
    Notification::fake();
    Cache::flush();
    [$this->house, $this->owner] = makeHouse('Adunni Couture');
    $this->house->update(['slug' => 'adunni', 'phone' => '08031112222', 'brand_color' => '#7A2E4D']);
    config(['tenancy.default_tenant' => 'adunni']);
    CurrentTenant::run($this->house, function () {
        $styles = app(StyleService::class);
        $gown = $styles->create(['name' => 'Mermaid lace gown', 'audience' => 'female', 'show_in_catalogue' => true],
            ['base_price' => 250000, 'description' => 'Fitted to the knee.', 'price_options' => [['label' => 'Hand beading', 'amount' => 60000]], 'lead_time_days' => 21],
            [MeasurementTemplate::where('code', 'trouser')->value('id')]);
        $styles->publish($gown->draft()->first());
        $hidden = $styles->create(['name' => 'Secret prototype', 'audience' => 'female', 'show_in_catalogue' => false], ['base_price' => 1000],
            [MeasurementTemplate::where('code', 'trouser')->value('id')]);
        $styles->publish($hidden->draft()->first());
        $this->gown = $gown->fresh();
    });
    CurrentTenant::context()->clear();
});

function siteOn($test, array $extra = []): void
{
    $test->actingAs($test->owner)->put('/website', array_merge(['enabled' => 1, 'slug' => 'adunni', 'tagline' => 'Bridal and occasion wear, made in Lagos',
        'about' => 'Ten years of bridal work.', 'whatsapp' => '08031112222', 'show_prices' => 1], $extra))->assertRedirect();
    $test->post('/logout');
}

it('takes enquiries without creating customers, keeps out bots, and lets staff convert them', function () {
    siteOn($this);
    $this->post('http://localhost/contact', ['name' => 'Ngozi Eze', 'phone' => '0803 555 1111', 'message' => 'I need a gown for March.',
        'style' => $this->gown->public_id, 'type' => 'booking', 'preferred_date' => now()->addDays(3)->toDateString(), '_t' => time() - 10])
        ->assertRedirect('/contact')->assertSessionHas('sent');
    $e = CurrentTenant::run($this->house, fn () => SiteEnquiry::first());
    expect($e->name)->toBe('Ngozi Eze')->and($e->style_id)->toBe($this->gown->id)->and($e->type)->toBe('booking')
        ->and(CurrentTenant::run($this->house, fn () => Customer::where('first_name', 'Ngozi')->exists()))->toBeFalse();
    Notification::assertSentTo($this->owner, \App\Notifications\NewSiteEnquiry::class);

    // Bots: the hidden field, or a form sent too fast.
    $this->post('http://localhost/contact', ['name' => 'Bot', 'phone' => '1', 'website' => 'http://spam'])->assertSessionHasErrors();
    $this->post('http://localhost/contact', ['name' => 'Bot', 'phone' => '1', '_t' => time()])->assertSessionHasErrors('message');
    $this->post('http://localhost/contact', ['name' => 'No contact'])->assertSessionHasErrors('phone');
    expect(CurrentTenant::run($this->house, fn () => SiteEnquiry::count()))->toBe(1);

    // Staff see it and turn it into a customer.
    $this->actingAs($this->owner)->get('/website/enquiries')->assertOk()->assertSee('Ngozi Eze')->assertSee('Mermaid lace gown');
    $this->post("/website/enquiries/{$e->public_id}/convert")->assertRedirect();
    $c = CurrentTenant::run($this->house, fn () => Customer::where('first_name', 'Ngozi')->first());
    expect($c->source)->toBe('website')->and($e->fresh()->status)->toBe('converted')->and($e->fresh()->customer_id)->toBe($c->id);
});
