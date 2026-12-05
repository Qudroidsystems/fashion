<?php

use App\Models\DeviceToken;
use App\Notifications\Channels\TenantDatabaseChannel;
use App\Support\Tenancy\CurrentTenant;
use Illuminate\Http\Client\Request;
use Illuminate\Notifications\Notification;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;

/* Push notifications to the staff app: phones register their token, every in-app notification is also pushed. */

class PushTestNote extends Notification
{
    public function __construct(public string $url) {}

    public function via($notifiable): array
    {
        return [TenantDatabaseChannel::class];
    }

    public function toArray($notifiable): array
    {
        return ['title' => 'New online order SO-0001', 'body' => '₦25,000 · WhatsApp', 'url' => $this->url];
    }
}

beforeEach(function () {
    $this->withoutDefer();
    Cache::flush();
    [$this->house, $this->owner] = makeHouse('Adunni Couture');
    $this->house->update(['slug' => 'adunni']);
    config(['tenancy.default_tenant' => 'adunni']);
    $key = openssl_pkey_new(['private_key_bits' => 2048, 'private_key_type' => OPENSSL_KEYTYPE_RSA]);
    openssl_pkey_export($key, $pem);
    config(['services.fcm.enabled' => true, 'services.fcm.credentials' => json_encode([
        'type' => 'service_account', 'project_id' => 'fhmp-test', 'client_email' => 'push@fhmp-test.iam.gserviceaccount.com',
        'private_key' => $pem, 'token_uri' => 'https://oauth2.googleapis.com/token',
    ])]);
});

it('registers a phone, pushes notifications to it with the screen to open, and forgets it on sign-out', function () {
    Http::fake([
        'oauth2.googleapis.com/*' => Http::response(['access_token' => 'ya29.test', 'expires_in' => 3600]),
        'fcm.googleapis.com/*' => Http::response(['name' => 'projects/fhmp-test/messages/1']),
    ]);
    $api = $this->actingAs($this->owner, 'sanctum');
    $api->postJson('/api/v1/devices', ['token' => 'tok-phone-1', 'platform' => 'android', 'device_name' => 'Pixel 8', 'app_version' => '1.2.0'])
        ->assertOk()->assertJsonPath('push', true);
    // Same phone again (token refresh / re-open): still one row.
    $api->postJson('/api/v1/devices', ['token' => 'tok-phone-1', 'platform' => 'android'])->assertOk();
    expect(DeviceToken::count())->toBe(1);

    CurrentTenant::run($this->house, fn () => $this->owner->notify(new PushTestNote(url('/store/orders/01JABCDEF'))));

    Http::assertSent(fn (Request $r) => str_contains($r->url(), 'oauth2.googleapis.com') && $r['grant_type'] === 'urn:ietf:params:oauth:grant-type:jwt-bearer');
    Http::assertSent(function (Request $r) {
        if (! str_contains($r->url(), 'fcm.googleapis.com/v1/projects/fhmp-test/messages:send')) {
            return false;
        }
        $m = $r['message'];

        return $r->hasHeader('Authorization', 'Bearer ya29.test') && $m['token'] === 'tok-phone-1'
            && $m['notification']['title'] === 'New online order SO-0001'
            && $m['data']['type'] === 'shop_order' && $m['data']['id'] === '01JABCDEF' && $m['data']['tenant'] === 'adunni'
            && $m['data']['notification_id'] !== '';
    });
    // The bell still has it.
    expect($this->owner->notifications()->count())->toBe(1);

    // Sign out on that phone: the app removes its token.
    $api->postJson('/api/v1/devices/remove', ['token' => 'tok-phone-1'])->assertOk();
    expect(DeviceToken::count())->toBe(0);
});

it('drops tokens Firebase says are gone and never breaks the page when push fails', function () {
    Http::fake([
        'oauth2.googleapis.com/*' => Http::response(['access_token' => 'ya29.test']),
        'fcm.googleapis.com/*' => Http::sequence()
            ->push(['error' => ['status' => 'NOT_FOUND', 'details' => [['errorCode' => 'UNREGISTERED']]]], 404)
            ->push('boom', 500)
            ->push(['error' => ['status' => 'INVALID_ARGUMENT', 'message' => 'Invalid JSON payload received.']], 400),
    ]);
    DeviceToken::create(['user_id' => $this->owner->id, 'token' => 'old-phone']);
    DeviceToken::create(['user_id' => $this->owner->id, 'token' => 'new-phone']);
    DeviceToken::create(['user_id' => $this->owner->id, 'token' => 'ipad']);

    CurrentTenant::run($this->house, fn () => $this->owner->notify(new PushTestNote(url('/orders/01JORDER'))));

    // The removed app's token goes; a Firebase outage or a bad message never costs a phone its token.
    expect(DeviceToken::orderBy('id')->pluck('token')->all())->toBe(['new-phone', 'ipad']);
    expect($this->owner->notifications()->count())->toBe(1);
});

it('does nothing when push is not set up', function () {
    config(['services.fcm.enabled' => false]);
    Http::fake();
    DeviceToken::create(['user_id' => $this->owner->id, 'token' => 'a-phone']);

    CurrentTenant::run($this->house, fn () => $this->owner->notify(new PushTestNote(url('/orders/01JORDER'))));

    Http::assertNothingSent();
    $this->actingAs($this->owner, 'sanctum')->postJson('/api/v1/devices', ['token' => 'a-phone'])->assertOk()->assertJsonPath('push', false);
});

it('sends a test notification to the person\'s phones', function () {
    Http::fake([
        'oauth2.googleapis.com/*' => Http::response(['access_token' => 'ya29.test']),
        'fcm.googleapis.com/*' => Http::response(['name' => 'projects/fhmp-test/messages/2']),
    ]);
    $api = $this->actingAs($this->owner, 'sanctum');
    $api->postJson('/api/v1/devices/test')->assertOk()->assertJson(['push' => true, 'phones' => 0, 'sent' => 0]);

    $api->postJson('/api/v1/devices', ['token' => 'tok-phone-9', 'platform' => 'ios'])->assertOk();
    $api->postJson('/api/v1/devices/test')->assertOk()->assertJson(['push' => true, 'phones' => 1, 'sent' => 1]);
    Http::assertSent(fn (Request $r) => str_contains($r->url(), 'messages:send') && $r['message']['data']['type'] === 'test');

    config(['services.fcm.enabled' => false]);
    $api->postJson('/api/v1/devices/test')->assertOk()->assertJson(['push' => false, 'sent' => 0]);
});

it('lets each person choose which alerts reach their phone, with quiet hours, on the web and in the app', function () {
    Http::fake([
        'oauth2.googleapis.com/*' => Http::response(['access_token' => 'ya29.test']),
        'fcm.googleapis.com/*' => Http::response(['name' => 'projects/fhmp-test/messages/3']),
    ]);
    $this->house->update(['timezone' => 'Africa/Lagos']);
    DeviceToken::create(['user_id' => $this->owner->id, 'token' => 'my-phone', 'platform' => 'android', 'device_name' => 'Pixel']);
    $sends = fn () => collect(Http::recorded())->filter(fn ($p) => str_contains($p[0]->url(), 'messages:send'))->count();

    // App: defaults are everything on, no quiet hours.
    $api = $this->actingAs($this->owner, 'sanctum')->withHeader('X-Tenant', 'adunni');
    $api->getJson('/api/v1/notification-settings')->assertOk()
        ->assertJsonPath('data.topics.0.key', 'online_orders')->assertJsonPath('data.topics.0.push', true)
        ->assertJsonPath('data.quiet.enabled', false)->assertJsonPath('data.push_ready', true);

    // Turn off stock alerts from the app (one switch at a time).
    $api->patchJson('/api/v1/notification-settings', ['push' => ['stock' => false]])->assertOk()
        ->assertJsonPath('data.topics.6.key', 'stock')->assertJsonPath('data.topics.6.push', false)->assertJsonPath('data.topics.0.push', true);

    expect(\App\Support\NotificationPrefs::topicOf(\App\Notifications\LowStock::class))->toBe('stock');

    CurrentTenant::run($this->house, fn () => $this->owner->notify(new PushTestNote(url('/store/orders/01JA'))));   // untopiced → pushed
    expect($sends())->toBe(1);

    // Web: quiet hours 22:00 → 07:00 (wraps midnight), online orders stay on.
    $this->actingAs($this->owner)->post('/profile/notifications', [
        'push' => ['online_orders' => '1', 'stock' => '0'], 'quiet' => ['enabled' => '1', 'from' => '22:00', 'to' => '07:00'],
    ])->assertRedirect('/profile/settings?tab=notifications');
    $this->actingAs($this->owner)->get('/profile/settings?tab=notifications')->assertOk()->assertSee('Notifications on your phone')->assertSee('Pixel');

    $at = fn (string $lagos) => \Carbon\CarbonImmutable::parse("2026-11-03 {$lagos}", 'Africa/Lagos');
    $tid = $this->house->id;
    $uid = $this->owner->id;
    expect(\App\Support\NotificationPrefs::shouldPush($uid, $tid, \App\Notifications\NewOnlineOrder::class, $at('23:30')))->toBeFalse()
        ->and(\App\Support\NotificationPrefs::shouldPush($uid, $tid, \App\Notifications\NewOnlineOrder::class, $at('06:59')))->toBeFalse()
        ->and(\App\Support\NotificationPrefs::shouldPush($uid, $tid, \App\Notifications\NewOnlineOrder::class, $at('07:00')))->toBeTrue()
        ->and(\App\Support\NotificationPrefs::shouldPush($uid, $tid, \App\Notifications\NewOnlineOrder::class, $at('12:00')))->toBeTrue()
        ->and(\App\Support\NotificationPrefs::shouldPush($uid, $tid, \App\Notifications\LowStock::class, $at('12:00')))->toBeFalse()   // switched off
        ->and(\App\Support\NotificationPrefs::shouldPush($uid, $tid, \App\Notifications\TaskAssigned::class, $at('12:00')))->toBeFalse(); // web form: unchecked = off

    // Bad times are refused.
    $this->actingAs($this->owner)->post('/profile/notifications', ['quiet' => ['enabled' => '1', 'from' => '25:00']])->assertSessionHasErrors('quiet.from');

    // Removing an old phone from the web.
    $id = DeviceToken::where('token', 'my-phone')->value('id');
    $this->actingAs($this->owner)->post("/profile/phones/{$id}/remove")->assertRedirect();
    expect(DeviceToken::count())->toBe(0);
});
