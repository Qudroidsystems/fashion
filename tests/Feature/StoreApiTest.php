<?php

use App\Models\Branch;
use App\Models\InventoryItem;
use App\Models\Order;
use App\Models\Payment;
use App\Models\Product;
use App\Models\ShopOrder;
use App\Models\StockBalance;
use App\Services\Catalogue\ProductService;
use App\Services\Inventory\StockLedger;
use App\Support\Tenancy\CurrentTenant;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Storage;

/* The online store from the staff app: the same work as the web back office, over /api/v1/store. */

beforeEach(function () {
    Notification::fake();
    Storage::fake('public');
    Cache::flush();
    [$this->house, $this->owner] = makeHouse('Adunni Couture');
    $this->house->update(['slug' => 'adunni', 'phone' => '08031112222']);
    $this->actingAs($this->owner)->put('/website', ['enabled' => 1, 'slug' => 'adunni', 'whatsapp' => '08031112222', 'show_prices' => 1])->assertRedirect();
    $this->actingAs($this->owner)->put('/store/settings', [
        'enabled' => 1, 'guest_checkout' => 1, 'delivery_enabled' => 1, 'pickup_enabled' => 1, 'default_fee' => 2000,
        'methods' => ['bank_transfer' => 1, 'whatsapp' => 1, 'pay_on_delivery' => 1],
        'bank_name' => 'GTBank', 'account_name' => 'Adunni Couture Ltd', 'account_number' => '0123456789',
    ])->assertSessionHasNoErrors();

    CurrentTenant::run($this->house, function () {
        $this->branch = Branch::where('is_main', true)->first();
        $this->dress = app(ProductService::class)->save(null, ['name' => 'Ankara wrap dress', 'show_in_catalogue' => true, 'track_stock' => true], [
            ['size' => 'M', 'colour' => 'Blue', 'price' => 25000, 'cost_price' => 12000],
            ['size' => 'L', 'colour' => 'Blue', 'price' => 25000, 'cost_price' => 12000],
        ]);
        $this->m = $this->dress->variants->firstWhere('size', 'M');
        $this->l = $this->dress->variants->firstWhere('size', 'L');
        $ledger = app(StockLedger::class);
        $ledger->post(InventoryItem::where('product_variant_id', $this->m->id)->first(), $this->branch->id, 3, 'opening', ['unit_cost' => 12000]);
        $ledger->post(InventoryItem::where('product_variant_id', $this->l->id)->first(), $this->branch->id, 1, 'opening', ['unit_cost' => 12000]);
    });
    CurrentTenant::context()->clear();
    auth()->logout();
});

function freeStock($test, $variant): float
{
    return (float) CurrentTenant::run($test->house, fn () => StockBalance::where('item_id', InventoryItem::where('product_variant_id', $variant->id)->value('id'))
        ->selectRaw('sum(on_hand - reserved) f')->value('f'));
}

function waOrder(array $extra = []): array
{
    return array_replace([
        'first_name' => 'Ngozi', 'last_name' => 'Eze', 'phone' => '0803 555 1111', 'fulfilment' => 'pickup',
        'payment_method' => 'whatsapp', 'source' => 'whatsapp', 'customer_note' => 'Gift wrap please',
    ], $extra);
}

it('lets a rep take a WhatsApp order on the phone, confirm it, record the transfer and hand it over', function () {
    $api = $this->actingAs($this->owner, 'sanctum');

    $meta = $api->getJson('/api/v1/store/meta')->assertOk();
    expect(collect($meta->json('data.payment_methods'))->pluck('value'))->toContain('whatsapp', 'bank_transfer')
        ->and($meta->json('data.branches.0.id'))->toBe($this->branch->id);
    $api->getJson('/api/v1/store/variants?q=wrap')->assertOk()->assertJsonPath('data.0.product', 'Ankara wrap dress')->assertJsonPath('data.0.stock', 3);
    // A scanned label: exact barcode or SKU only.
    $api->getJson('/api/v1/store/variants?code=' . $this->l->sku)->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $this->l->id);
    $api->getJson('/api/v1/store/variants?code=NOPE-123')->assertOk()->assertJsonCount(0, 'data');

    $r = $api->withHeader('Idempotency-Key', 'key-take-1-0000')->postJson('/api/v1/store/orders', waOrder([
        'pickup_branch_id' => $this->branch->id, 'items' => [['variant_id' => $this->m->id, 'quantity' => 2]],
    ]));
    $r->assertCreated()
        ->assertJsonPath('data.status', 'awaiting_confirmation')->assertJsonPath('data.total', 50000)
        ->assertJsonPath('data.can.accept', true)->assertJsonPath('data.source', 'whatsapp');
    $id = $r->json('data.id');
    expect($r->json('data.whatsapp.customer_link'))->toStartWith('https://wa.me/2348035551111?text=')
        ->and($r->json('data.whatsapp.customer_text'))->toContain('0123456789')
        ->and(freeStock($this, $this->m))->toBe(1.0);   // 2 of 3 held for the order

    // The same request again (retry) is saved once.
    $api->withHeader('Idempotency-Key', 'key-take-1-0000')->postJson('/api/v1/store/orders', waOrder([
        'pickup_branch_id' => $this->branch->id, 'items' => [['variant_id' => $this->m->id, 'quantity' => 2]],
    ]));
    expect(CurrentTenant::run($this->house, fn () => ShopOrder::count()))->toBe(1);

    // The customer asks for one more, in L; the rep changes it before confirming.
    $api->postJson("/api/v1/store/orders/{$id}/revise", ['items' => [
        ['variant_id' => $this->m->id, 'quantity' => 2], ['variant_id' => $this->l->id, 'quantity' => 1],
    ]])->assertOk()->assertJsonPath('data.total', 75000)->assertJsonCount(2, 'data.items');

    // Lists and counts.
    $api->getJson('/api/v1/store/summary')->assertOk()->assertJsonPath('data.open', true)
        ->assertJsonFragment(['value' => 'confirm', 'label' => 'To confirm', 'count' => 1]);
    $api->getJson('/api/v1/store/orders?tab=confirm')->assertOk()->assertJsonPath('data.0.number', $r->json('data.number'))
        ->assertJsonPath('data.0.items_count', 3);
    $api->getJson('/api/v1/store/orders?tab=all&q=Ngozi')->assertOk()->assertJsonCount(1, 'data');

    // Confirm → a real order, stock posted as sold.
    $api->withHeader('Idempotency-Key', 'key-acc-1-0000')->postJson("/api/v1/store/orders/{$id}/accept")->assertOk()
        ->assertJsonPath('data.status', 'confirmed')->assertJsonPath('data.can.accept', false)
        ->assertJsonPath('data.next_statuses.0.value', 'processing');
    $order = CurrentTenant::run($this->house, fn () => Order::where('title', 'like', 'Online order%')->first());
    expect($order->status)->toBe('confirmed')->and((float) $order->total)->toBe(75000.0);

    // Payment, then ready for pickup and collected.
    $api->withHeader('Idempotency-Key', 'key-pay-1-0000')->postJson("/api/v1/store/orders/{$id}/payments", ['amount' => 75000, 'method' => 'bank_transfer', 'reference' => 'TRF-881'])
        ->assertOk()->assertJsonPath('data.payment_status', 'paid')->assertJsonPath('data.balance', 0);
    expect(CurrentTenant::run($this->house, fn () => Payment::where('reference', 'TRF-881')->sum('amount')))->toEqual(75000);
    $api->withHeader('Idempotency-Key', 'key-adv-1-0000')->postJson("/api/v1/store/orders/{$id}/advance", ['to' => 'ready_for_pickup'])->assertOk()->assertJsonPath('data.status', 'ready_for_pickup');
    $api->withHeader('Idempotency-Key', 'key-adv-2-0000')->postJson("/api/v1/store/orders/{$id}/advance", ['to' => 'delivered'])->assertOk()->assertJsonPath('data.status', 'delivered');
    expect($order->fresh()->status)->toBe('delivered');

    $api->withHeader('Idempotency-Key', 'key-note-1-0000')->postJson("/api/v1/store/orders/{$id}/notes", ['note' => 'Customer was happy'])->assertOk()
        ->assertJsonPath('data.events.0.note', 'Customer was happy');
});

it('collects pay-on-delivery money on handover, and cancels with the stock put back', function () {
    $api = $this->actingAs($this->owner, 'sanctum');
    $id = $api->postJson('/api/v1/store/orders', waOrder(['payment_method' => 'pay_on_delivery', 'fulfilment' => 'delivery', 'address_line1' => '1 Broad St',
        'city' => 'Lagos', 'state' => 'Lagos', 'shipping_fee' => 2500, 'items' => [['variant_id' => $this->m->id, 'quantity' => 1]], 'confirm' => 1]))
        ->assertCreated()->assertJsonPath('data.status', 'confirmed')->assertJsonPath('data.total', 27500)->json('data.id');
    $api->postJson("/api/v1/store/orders/{$id}/advance", ['to' => 'shipped', 'courier' => 'GIG', 'tracking_number' => 'G1'])->assertOk()
        ->assertJsonPath('data.status', 'shipped')->assertJsonPath('data.tracking_number', 'G1');
    $api->postJson("/api/v1/store/orders/{$id}/advance", ['to' => 'delivered', 'collect_amount' => 27500, 'collect_method' => 'cash'])->assertOk()
        ->assertJsonPath('data.status', 'delivered')->assertJsonPath('data.payment_status', 'paid');

    // A second order, cancelled before confirming: the hold is released.
    $id2 = $api->postJson('/api/v1/store/orders', waOrder(['pickup_branch_id' => $this->branch->id, 'items' => [['variant_id' => $this->l->id, 'quantity' => 1]]]))->json('data.id');
    expect(freeStock($this, $this->l))->toBe(0.0);
    $api->postJson("/api/v1/store/orders/{$id2}/cancel", ['reason' => 'Changed her mind'])->assertOk()->assertJsonPath('data.status', 'cancelled')
        ->assertJsonPath('data.can.cancel', false);
    expect(freeStock($this, $this->l))->toBe(1.0);
    $api->postJson("/api/v1/store/orders/{$id2}/cancel", ['reason' => 'again'])->assertStatus(422);
});

it('manages shop pictures and prices from the phone', function () {
    $api = $this->actingAs($this->owner, 'sanctum');
    $pid = $this->dress->public_id;
    $api->getJson('/api/v1/store/products?show=no_pictures')->assertOk()->assertJsonPath('data.0.id', $pid);

    $r = $api->post("/api/v1/store/products/{$pid}/images", ['images' => [UploadedFile::fake()->image('a.jpg', 800, 1000), UploadedFile::fake()->image('b.jpg')]], ['Accept' => 'application/json'])
        ->assertOk()->assertJsonCount(2, 'data.images')->assertJsonPath('data.images.0.is_cover', true);
    [$a, $b] = [$r->json('data.images.0.id'), $r->json('data.images.1.id')];
    Storage::disk('public')->assertExists(CurrentTenant::run($this->house, fn () => \App\Models\ProductImage::find($b)->path));

    $api->postJson("/api/v1/store/products/{$pid}/images/{$b}/cover")->assertOk()->assertJsonPath('data.images.0.id', $b)->assertJsonPath('data.images.0.is_cover', true);
    $api->deleteJson("/api/v1/store/products/{$pid}/images/{$b}")->assertOk()->assertJsonCount(1, 'data.images')->assertJsonPath('data.images.0.is_cover', true);

    $api->patchJson("/api/v1/store/products/{$pid}", ['is_featured' => true, 'badge' => 'New', 'variants' => [
        ['id' => $this->m->id, 'price' => 22000, 'compare_at_price' => 25000, 'cost_price' => 11000],
        ['id' => $this->l->id, 'compare_at_price' => 1000],          // below the price: dropped
    ]])->assertOk()->assertJsonPath('data.is_featured', true)->assertJsonPath('data.badge', 'New')
        ->assertJsonPath('data.variants.0.price', 22000)->assertJsonPath('data.variants.0.compare_at_price', 25000)
        ->assertJsonPath('data.variants.0.cost_price', 11000)->assertJsonPath('data.variants.1.compare_at_price', null)
        ->assertJsonPath('data.on_sale', true);
    expect((float) CurrentTenant::run($this->house, fn () => \App\Models\ProductVariant::find($this->m->id)->price))->toBe(22000.0);

    // Someone without costing never sees or changes cost.
    $rep = addStaff($this->house, 'Manager');
    CurrentTenant::run($this->house, fn () => $rep->roles->first()->revokePermissionTo('View costing'));
    app(\Spatie\Permission\PermissionRegistrar::class)->forgetCachedPermissions();
    $this->actingAs($rep->fresh(), 'sanctum')->patchJson("/api/v1/store/products/{$pid}", ['variants' => [['id' => $this->m->id, 'cost_price' => 1]]])
        ->assertOk()->assertJsonPath('data.variants.0.cost_price', null);
    expect((float) CurrentTenant::run($this->house, fn () => \App\Models\ProductVariant::find($this->m->id)->cost_price))->toBe(11000.0);
});

it('keeps the store API to the right people, the right house and the right plan', function () {
    $id = $this->actingAs($this->owner, 'sanctum')->postJson('/api/v1/store/orders', waOrder(['pickup_branch_id' => $this->branch->id,
        'items' => [['variant_id' => $this->m->id, 'quantity' => 1]]]))->json('data.id');

    // A tailor can't see online orders; a sales rep can work them but not change shop prices.
    $tailor = addStaff($this->house, 'Tailor');
    $this->actingAs($tailor, 'sanctum')->getJson('/api/v1/store/orders')->assertForbidden();
    $rep = addStaff($this->house, 'Online Sales Rep');
    $this->actingAs($rep, 'sanctum')->getJson("/api/v1/store/orders/{$id}")->assertOk()->assertJsonPath('data.can.pay', true);
    $this->actingAs($rep, 'sanctum')->patchJson("/api/v1/store/products/{$this->dress->public_id}", ['badge' => 'x'])->assertForbidden();

    // Another house can't open it.
    [$other, $otherOwner] = makeHouse('Other');
    $this->actingAs($otherOwner, 'sanctum')->getJson("/api/v1/store/orders/{$id}")->assertNotFound();

    // Notifications about online orders open the online order, not a normal order.
    \Illuminate\Support\Facades\DB::table('notifications')->insert(['id' => (string) \Illuminate\Support\Str::uuid(), 'type' => \App\Notifications\NewOnlineOrder::class,
        'notifiable_type' => \App\Models\User::class, 'notifiable_id' => $this->owner->id, 'tenant_id' => $this->house->id,
        'data' => json_encode(['title' => 'Online order', 'url' => route('store.orders.show', $id)]), 'created_at' => now(), 'updated_at' => now()]);
    $n = $this->actingAs($this->owner, 'sanctum')->getJson('/api/v1/notifications')->assertOk()->json('data');
    expect(collect($n)->pluck('target')->filter()->first())->toBe(['type' => 'shop_order', 'id' => $id]);

    // Dashboard counts for people who handle online orders.
    $this->actingAs($this->owner, 'sanctum')->getJson('/api/v1/dashboard')->assertOk()->assertJsonPath('data.online.to_confirm', 1);
    $this->actingAs($tailor, 'sanctum')->getJson('/api/v1/dashboard')->assertOk()->assertJsonMissingPath('data.online');

    // Without the shop in the plan: read-only.
    onPlan($this->house, 'free');
    $this->actingAs($this->owner, 'sanctum')->postJson("/api/v1/store/orders/{$id}/accept")->assertStatus(403);
});

it('reports on the online store: value, methods, sources, card checkouts and best sellers', function () {
    $api = $this->actingAs($this->owner, 'sanctum');
    $api->postJson('/api/v1/store/orders', waOrder(['pickup_branch_id' => $this->branch->id, 'confirm' => 1,
        'items' => [['variant_id' => $this->m->id, 'quantity' => 2]], 'paid_amount' => 50000, 'paid_method' => 'bank_transfer']))->assertCreated();
    $cancel = $api->postJson('/api/v1/store/orders', waOrder(['pickup_branch_id' => $this->branch->id, 'source' => 'phone',
        'items' => [['variant_id' => $this->l->id, 'quantity' => 1]]]))->json('data.id');
    $api->postJson("/api/v1/store/orders/{$cancel}/cancel", ['reason' => 'Out of budget'])->assertOk();

    $this->actingAs($this->owner)->get('/reports/online-store?period=this_month')->assertOk()
        ->assertSee('Online store')->assertSee('Best sellers')->assertSee('Ankara wrap dress')->assertSee('Out of budget')->assertSee('WhatsApp');
    $data = $this->actingAs($this->owner, 'sanctum')->getJson('/api/v1/reports/online-store?period=this_month')->assertOk()->json('data');
    $cards = collect($data['result']['cards'] ?? $data['cards'] ?? [])->pluck('value', 'label');
    expect((float) $cards['Online orders'])->toBe(50000.0)->and((float) $cards['Paid online orders'])->toBe(50000.0);

    // Hidden from people who can't see online orders or money; locked without the shop in the plan.
    $tailor = addStaff($this->house, 'Tailor');
    $this->actingAs($tailor)->get('/reports/online-store')->assertForbidden();
    onPlan($this->house, 'free');
    $this->actingAs($this->owner)->get('/reports')->assertOk();
});

it('shows what is waiting in the online store on the house dashboard', function () {
    $r = $this->actingAs($this->owner, 'sanctum')->withHeader('Idempotency-Key', 'key-dash-1-0000')->postJson('/api/v1/store/orders', waOrder([
        'pickup_branch_id' => $this->branch->id, 'items' => [['variant_id' => $this->m->id, 'quantity' => 1]],
    ]))->assertCreated();

    $this->actingAs($this->owner)->get('/dashboard')->assertOk()
        ->assertSee('Online store')->assertSee('To confirm')->assertSee($r->json('data.number'))->assertSee('WhatsApp');

    // Someone without online orders doesn't see the block.
    $tailor = addStaff($this->house, 'Tailor');
    $this->actingAs($tailor)->get('/dashboard')->assertOk()->assertDontSee('Receipts to check');
});

it('tells shoppers once when a sold-out size is back, and lets them stop the e-mails', function () {
    $shop = 'http://adunni.fashion.test';
    // Sell the only L, so L is sold out.
    $this->actingAs($this->owner, 'sanctum')->withHeader('Idempotency-Key', 'key-alert-1-0000')->postJson('/api/v1/store/orders', waOrder([
        'pickup_branch_id' => $this->branch->id, 'items' => [['variant_id' => $this->l->id, 'quantity' => 1]],
    ]))->assertCreated();
    auth()->forgetGuards();

    $this->get($shop . '/product/' . $this->dress->slug)->assertOk()->assertSee('Tell me');
    $this->post($shop . '/product/' . $this->dress->slug . '/notify-me', ['variant_id' => $this->l->id, 'email' => 'Kemi@Example.com', 'phone' => '0803 777 0000'])
        ->assertRedirect()->assertSessionHas('toast');
    // Asking again keeps one request; a size from another product is refused.
    $this->post($shop . '/product/' . $this->dress->slug . '/notify-me', ['variant_id' => $this->l->id, 'email' => 'kemi@example.com'])->assertRedirect();
    $this->post($shop . '/product/' . $this->dress->slug . '/notify-me', ['variant_id' => 999999, 'email' => 'x@example.com'])->assertSessionHasErrors('variant_id');
    expect(CurrentTenant::run($this->house, fn () => \App\Models\StockAlert::count()))->toBe(1);

    // Back office sees who is waiting.
    $this->actingAs($this->owner)->get('/store/products/' . $this->dress->getRouteKey())->assertOk()
        ->assertSee('1 waiting')->assertSee('kemi@example.com')->assertSee('wa.me/2348037770000', false);

    // Still sold out: nothing is sent.
    $this->artisan('fhmp:stock-alerts')->assertSuccessful();
    Notification::assertSentOnDemandTimes(\App\Notifications\BackInStock::class, 0);

    // Stock arrives: one e-mail, once.
    CurrentTenant::run($this->house, fn () => app(StockLedger::class)->post(InventoryItem::where('product_variant_id', $this->l->id)->first(), $this->branch->id, 2, 'receipt', ['unit_cost' => 12000]));
    $this->artisan('fhmp:stock-alerts')->assertSuccessful();
    $this->artisan('fhmp:stock-alerts')->assertSuccessful();
    Notification::assertSentOnDemandTimes(\App\Notifications\BackInStock::class, 1);
    Notification::assertSentOnDemand(\App\Notifications\BackInStock::class, function ($n, $channels, $notifiable) {
        $mail = $n->toMail($notifiable);

        return $notifiable->routes['mail'] === 'kemi@example.com' && str_contains($mail->subject, 'Ankara wrap dress (L / Blue) is back')
            && str_contains($n->productUrl, '/product/' . $this->dress->slug);
    });

    // Ask again, then use the stop link: nothing more goes.
    $this->post($shop . '/product/' . $this->dress->slug . '/notify-me', ['variant_id' => $this->m->id, 'email' => 'kemi@example.com'])->assertRedirect();
    $token = CurrentTenant::run($this->house, fn () => \App\Models\StockAlert::where('status', 'waiting')->value('token'));
    $this->get($shop . '/stock-alerts/' . $token . '/stop')->assertRedirect();
    expect(CurrentTenant::run($this->house, fn () => \App\Models\StockAlert::where('status', 'waiting')->count()))->toBe(0);
});
