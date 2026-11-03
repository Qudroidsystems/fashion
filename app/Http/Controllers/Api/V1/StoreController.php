<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Branch;
use App\Models\Product;
use App\Models\ProductImage;
use App\Models\ProductVariant;
use App\Models\ShopOrder;
use App\Models\StockMovement;
use App\Services\Store\ShopOrderService;
use App\Services\Store\StoreCatalog;
use App\Services\Store\StoreProductService;
use App\Services\Store\StoreSettings;
use App\Services\Store\WhatsApp;
use App\Support\Tenancy\CurrentTenant;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

/**
 * The online store in the staff app — the same work as the web back office (Online Store).
 *
 *   GET  /store/summary                  counts per list, shop open?, payment methods
 *   GET  /store/meta                     choices for taking an order (methods, sources, branches, states…)
 *   GET  /store/orders?tab=&q=&page=     tabs: action, confirm, payments, fulfil, transit, card, done, cancelled, all
 *   POST /store/orders                   take an order (WhatsApp, phone…)
 *   GET  /store/orders/{id}              items, money, customer, delivery, receipt, history, next steps, WhatsApp message
 *   POST /store/orders/{id}/accept | /revise | /payments | /reject-proof | /advance | /cancel | /notes
 *   GET  /store/variants?q=              sizes/colours with price and free stock
 *   GET  /store/products?q=&page=        GET /store/products/{id}   PATCH /store/products/{id}
 *   POST /store/products/{id}/images (multipart images[]) · /images/sort · /images/{image}/cover   DELETE /store/products/{id}/images/{image}
 */
class StoreController extends Controller
{
    public function __construct(
        protected ShopOrderService $orders,
        protected StoreSettings $settings,
        protected StoreCatalog $catalog,
        protected StoreProductService $products,
    ) {
        $this->middleware('permission:View online orders', ['only' => ['summary', 'orders', 'show']]);
        $this->middleware('permission:Manage online orders', ['only' => ['meta', 'store', 'accept', 'revise', 'advance', 'cancel', 'note', 'variants']]);
        $this->middleware('permission:Confirm online payment', ['only' => ['payment', 'rejectProof']]);
        $this->middleware('permission:View product', ['only' => ['products', 'product']]);
        $this->middleware('permission:Manage store products', ['only' => ['updateProduct', 'addImages', 'sortImages', 'coverImage', 'deleteImage']]);
    }

    /* ================================ orders ================================= */

    /** tab => [label, filter] — the same lists as the web back office. */
    protected function tabs(): array
    {
        return [
            'action'    => ['Needs action', fn ($q) => $q->where(fn ($w) => $w->where('status', 'awaiting_confirmation')->orWhere('payment_status', 'pending')->orWhereIn('status', ['confirmed', 'processing']))->where('status', '!=', 'cancelled')],
            'confirm'   => ['To confirm', fn ($q) => $q->where('status', 'awaiting_confirmation')],
            'payments'  => ['Receipts to check', fn ($q) => $q->where('payment_status', 'pending')->where('status', '!=', 'cancelled')],
            'fulfil'    => ['To pack & send', fn ($q) => $q->whereIn('status', ['confirmed', 'processing'])],
            'transit'   => ['On the way / pickup', fn ($q) => $q->whereIn('status', ['shipped', 'ready_for_pickup'])],
            'card'      => ['Unpaid card checkouts', fn ($q) => $q->where('status', 'pending_payment')],
            'done'      => ['Delivered', fn ($q) => $q->where('status', 'delivered')],
            'cancelled' => ['Cancelled', fn ($q) => $q->where('status', 'cancelled')],
            'all'       => ['All', fn ($q) => $q],
        ];
    }

    public function summary(): JsonResponse
    {
        $tenant = CurrentTenant::require();
        $tz = $tenant->timezone ?: config('app.timezone');
        $today = now($tz)->startOfDay()->utc();
        $live = ShopOrder::whereNotIn('status', ['cancelled', 'pending_payment']);

        return response()->json(['success' => true, 'data' => [
            'open'    => $this->settings->isOpen($tenant),
            'url'     => $this->settings->url($tenant),
            'methods' => collect($this->settings->methods($tenant))->map(fn ($l, $k) => ['value' => $k, 'label' => $l])->values(),
            'today'   => ['orders' => (clone $live)->where('created_at', '>=', $today)->count(), 'total' => (float) (clone $live)->where('created_at', '>=', $today)->sum('total')],
            'tabs'    => collect($this->tabs())->map(fn ($t, $k) => ['value' => $k, 'label' => $t[0],
                'count' => in_array($k, ['all', 'done', 'cancelled'], true) ? null : ShopOrder::tap($t[1])->count()])->values(),
        ]]);
    }

    public function orders(Request $request): JsonResponse
    {
        $request->validate(['tab' => 'nullable|string|max:20', 'q' => 'nullable|string|max:100', 'method' => 'nullable|string|max:30']);
        $tabs = $this->tabs();
        $tab = isset($tabs[$request->query('tab')]) ? $request->query('tab') : 'action';
        $term = trim((string) $request->query('q'));
        $page = ShopOrder::with('items')->tap($tabs[$tab][1])
            ->when($term !== '', fn ($q) => $q->where(fn ($w) => $w->where('number', 'like', "%{$term}%")->orWhere('first_name', 'like', "%{$term}%")
                ->orWhere('last_name', 'like', "%{$term}%")->orWhere('phone', 'like', "%{$term}%")->orWhere('email', 'like', "%{$term}%")))
            ->when($request->filled('method'), fn ($q) => $q->where('payment_method', $request->query('method')))
            ->latest('id')->paginate(25);

        return response()->json([
            'success' => true,
            'data'    => $page->getCollection()->map(fn ($o) => $this->summaryOf($o))->values(),
            'meta'    => ['current_page' => $page->currentPage(), 'last_page' => $page->lastPage(), 'total' => $page->total(), 'tab' => $tab],
        ]);
    }

    public function show(ShopOrder $shopOrder): JsonResponse
    {
        $tenant = CurrentTenant::require();
        $o = $shopOrder->load(['items.variant', 'events.user:id,name', 'order:id,public_id,number,status', 'customer', 'pickupBranch', 'handler:id,name', 'creator:id,name']);
        $url = $this->settings->url($tenant, 'order/' . $o->token);
        $u = request()->user();
        $next = ShopOrderService::FLOW[$o->status] ?? [];
        // Pickup orders are never "sent"; deliveries never "ready for pickup".
        $next = array_values(array_filter($next, fn ($s) => ! ($s === 'shipped' && $o->fulfilment === 'pickup') && ! ($s === 'ready_for_pickup' && $o->fulfilment === 'delivery')));

        return response()->json(['success' => true, 'data' => $this->summaryOf($o) + [
            'first_name' => $o->first_name, 'last_name' => $o->last_name,
            'address' => $o->fulfilment === 'delivery' ? [
                'line1' => $o->address_line1, 'line2' => $o->address_line2, 'city' => $o->city, 'state' => $o->state,
                'country' => $o->country, 'postal_code' => $o->postal_code, 'text' => $o->address,
            ] : null,
            'pickup_branch' => $o->pickupBranch ? ['id' => $o->pickupBranch->id, 'name' => $o->pickupBranch->name, 'address' => $o->pickupBranch->address] : null,
            'shipping_label' => $o->shipping_label, 'coupon_code' => $o->coupon_code,
            'subtotal' => $o->subtotal, 'discount_total' => $o->discount_total, 'shipping_total' => $o->shipping_total,
            'customer_note' => $o->customer_note,
            'courier' => $o->courier, 'tracking_number' => $o->tracking_number,
            'proof' => $o->proof_uploaded_at || $o->payment_reference ? [
                'url' => $o->proof_url, 'reference' => $o->payment_reference, 'uploaded_at' => $this->iso($o->proof_uploaded_at),
                'is_pdf' => $o->payment_proof_path && str_ends_with(strtolower($o->payment_proof_path), '.pdf'),
            ] : null,
            'expires_at' => $o->isAwaiting() ? $this->iso($o->expires_at) : null,
            'confirmed_at' => $this->iso($o->confirmed_at), 'paid_at' => $this->iso($o->paid_at), 'shipped_at' => $this->iso($o->shipped_at),
            'delivered_at' => $this->iso($o->delivered_at), 'cancelled_at' => $this->iso($o->cancelled_at), 'cancel_reason' => $o->cancel_reason,
            'order' => $o->order ? ['id' => $o->order->public_id, 'number' => $o->order->number, 'status' => $o->order->status] : null,
            'customer' => $o->customer ? ['id' => $o->customer->public_id, 'name' => $o->customer->name, 'number' => $o->customer->customer_number] : null,
            'handled_by' => $o->handler?->name, 'taken_by' => $o->creator?->name,
            'order_url' => $url,
            'whatsapp' => [
                'customer_link' => WhatsApp::link(WhatsApp::normalize($o->phone, $tenant), WhatsApp::customerMessage($o, $tenant, $url)),
                'customer_text' => WhatsApp::customerMessage($o, $tenant, $url),
                'phone' => WhatsApp::normalize($o->phone, $tenant),
            ],
            'items' => $o->items->map(fn ($i) => [
                'id' => $i->id, 'variant_id' => $i->product_variant_id, 'name' => $i->name, 'label' => $i->variant_label, 'sku' => $i->sku,
                'image_url' => $i->image_url, 'unit_price' => $i->unit_price, 'compare_at_price' => $i->compare_at_price,
                'quantity' => $i->quantity, 'line_total' => $i->line_total,
            ])->values(),
            'events' => $o->events->sortByDesc('id')->map(fn ($e) => [
                'type' => $e->type, 'status' => $e->status, 'status_label' => $e->status ? (ShopOrder::STATUSES[$e->status][0] ?? ShopOrder::PAYMENT_STATUSES[$e->status][0] ?? null) : null,
                'note' => $e->note, 'customer_visible' => $e->customer_visible, 'by' => $e->user?->name ?? ($e->user_id ? null : 'Customer'), 'at' => $this->iso($e->created_at),
            ])->values(),
            'stock' => StockMovement::with('item:id,name')->where('source_type', 'shop_order')->where('source_id', $o->id)->orderBy('id')->get()
                ->map(fn ($m) => ['item' => $m->item?->name, 'quantity' => (float) $m->quantity, 'type' => $m->type, 'type_label' => $m->type_label])->values(),
            'next_statuses' => collect($next)->map(fn ($s) => ['value' => $s, 'label' => ShopOrder::STATUSES[$s][0]])->values(),
            'can' => [
                'accept'  => $o->isAwaiting() && $u->can('Manage online orders'),
                'revise'  => $o->isAwaiting() && $u->can('Manage online orders'),
                'advance' => ! $o->isAwaiting() && $next !== [] && $u->can('Manage online orders'),
                'cancel'  => $o->isOpen() && $u->can('Manage online orders'),
                'pay'     => $o->status !== 'cancelled' && $o->balance() > 0.004 && $u->can('Confirm online payment'),
                'reject_proof' => $o->payment_status === 'pending' && $u->can('Confirm online payment'),
                'note'    => $u->can('Manage online orders'),
            ],
            'release_with_balance' => (bool) $tenant->setting('release_with_balance', false),
        ]]);
    }

    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'first_name' => 'required|string|max:80', 'last_name' => 'nullable|string|max:80', 'phone' => 'required|string|max:30',
            'email' => 'nullable|email|max:160', 'fulfilment' => 'required|in:pickup,delivery',
            'pickup_branch_id' => ['required_if:fulfilment,pickup', 'nullable', 'integer', Rule::exists('branches', 'id')->where('tenant_id', CurrentTenant::id())],
            'address_line1' => 'nullable|string|max:190', 'address_line2' => 'nullable|string|max:190', 'city' => 'nullable|string|max:80',
            'state' => 'nullable|string|max:80', 'shipping_fee' => 'nullable|numeric|min:0|max:99999999', 'discount' => 'nullable|numeric|min:0|max:99999999',
            'payment_method' => ['required', Rule::in(array_keys(ShopOrder::PAYMENT_METHODS))], 'source' => 'required|in:whatsapp,phone,instagram,walk_in,other',
            'customer_note' => 'nullable|string|max:1000', 'confirm' => 'nullable|boolean',
            'items' => 'required|array|min:1|max:50', 'items.*.variant_id' => 'required|integer', 'items.*.quantity' => 'required|integer|min:1|max:999',
            'items.*.unit_price' => 'nullable|numeric|min:0',
            'paid_amount' => 'nullable|numeric|min:0', 'paid_method' => 'nullable|in:bank_transfer,cash,card,mobile_money,other', 'paid_reference' => 'nullable|string|max:120',
        ], ['items.required' => 'Add at least one item.']);
        $by = $request->user();
        if (! empty($data['paid_amount']) && $data['paid_amount'] > 0) {
            abort_unless($by->can('Confirm online payment'), 403, 'Your role can\'t record payments.');
        }

        $order = DB::transaction(function () use ($data, $by) {
            $order = $this->orders->takeOrder(CurrentTenant::require(), $data['items'], $data, $by);
            if (! empty($data['paid_amount']) && $data['paid_amount'] > 0) {
                $this->orders->recordPayment($order, (float) $data['paid_amount'], $data['paid_method'] ?? 'bank_transfer', $data['paid_reference'] ?? null, $by, null, 'online');
            }

            return $order;
        });

        return $this->show($order->fresh())->setStatusCode(201);
    }

    public function accept(Request $request, ShopOrder $shopOrder): JsonResponse
    {
        $note = trim((string) ($request->validate(['note' => 'nullable|string|max:300'])['note'] ?? ''));
        $this->orders->accept($shopOrder, $request->user(), $note !== '' ? $note : 'Confirmed by ' . $request->user()->name . ' (staff app)');

        return $this->show($shopOrder->fresh());
    }

    public function revise(Request $request, ShopOrder $shopOrder): JsonResponse
    {
        $data = $request->validate([
            'items' => 'required|array|min:1|max:50', 'items.*.variant_id' => 'required|integer', 'items.*.quantity' => 'required|integer|min:0|max:999',
            'items.*.unit_price' => 'nullable|numeric|min:0', 'shipping_fee' => 'nullable|numeric|min:0', 'discount' => 'nullable|numeric|min:0',
        ]);
        $this->orders->revise($shopOrder, $data['items'], isset($data['shipping_fee']) ? (float) $data['shipping_fee'] : null,
            isset($data['discount']) ? (float) $data['discount'] : null, $request->user());

        return $this->show($shopOrder->fresh());
    }

    public function payment(Request $request, ShopOrder $shopOrder): JsonResponse
    {
        $data = $request->validate([
            'amount' => 'required|numeric|min:0.01|max:999999999', 'method' => 'required|in:bank_transfer,cash,card,mobile_money,other',
            'reference' => 'nullable|string|max:120', 'received_at' => 'nullable|date|before_or_equal:now', 'notes' => 'nullable|string|max:500',
        ]);
        abort_if($shopOrder->status === 'cancelled', 422, 'This order was cancelled.');
        $this->orders->recordPayment($shopOrder, (float) $data['amount'], $data['method'], $data['reference'] ?? $shopOrder->payment_reference, $request->user(),
            $data['notes'] ?? null, 'online', ! empty($data['received_at']) ? Carbon::parse($data['received_at'])->utc() : null);

        return $this->show($shopOrder->fresh());
    }

    public function rejectProof(Request $request, ShopOrder $shopOrder): JsonResponse
    {
        $data = $request->validate(['reason' => 'required|string|max:255']);
        $this->orders->rejectProof($shopOrder, $data['reason'], $request->user());

        return $this->show($shopOrder->fresh());
    }

    public function advance(Request $request, ShopOrder $shopOrder): JsonResponse
    {
        $data = $request->validate([
            'to' => 'required|in:processing,ready_for_pickup,shipped,delivered', 'courier' => 'nullable|string|max:80',
            'tracking_number' => 'nullable|string|max:80', 'note' => 'nullable|string|max:500', 'recipient_name' => 'nullable|string|max:120',
            'outstanding' => 'nullable|string|max:500',
            'collect_amount' => 'nullable|numeric|min:0', 'collect_method' => 'nullable|in:cash,card,bank_transfer,mobile_money,other',
        ]);
        DB::transaction(function () use ($request, $shopOrder, $data) {
            if ($data['to'] === 'delivered' && ! empty($data['collect_amount']) && $data['collect_amount'] > 0) {
                abort_unless($request->user()->can('Confirm online payment'), 403, 'Your role can\'t record payments.');
                $this->orders->recordPayment($shopOrder, (float) $data['collect_amount'], $data['collect_method'] ?? 'cash', null, $request->user(),
                    'Collected on ' . ($shopOrder->fulfilment === 'pickup' ? 'pickup' : 'delivery'), 'online');
                $shopOrder->refresh();
            }
            $this->orders->advance($shopOrder, $data['to'], $data, $request->user());
        });

        return $this->show($shopOrder->fresh());
    }

    public function cancel(Request $request, ShopOrder $shopOrder): JsonResponse
    {
        $data = $request->validate(['reason' => 'required|string|max:255']);
        $this->orders->cancel($shopOrder, $data['reason'], $request->user());

        return $this->show($shopOrder->fresh());
    }

    public function note(Request $request, ShopOrder $shopOrder): JsonResponse
    {
        $data = $request->validate(['note' => 'required|string|max:500', 'customer_visible' => 'nullable|boolean']);
        $this->orders->event($shopOrder, 'note', null, $data['note'], $request->boolean('customer_visible'), $request->user());

        return $this->show($shopOrder->fresh());
    }

    /** Choices for taking an order on the phone. */
    public function meta(Request $request): JsonResponse
    {
        $tenant = CurrentTenant::require();
        $opts = fn (array $a) => collect($a)->map(fn ($l, $k) => ['value' => $k, 'label' => $l])->values();

        return response()->json(['success' => true, 'data' => [
            'payment_methods' => $opts(ShopOrder::PAYMENT_METHODS),
            'sources'         => $opts(['whatsapp' => 'WhatsApp', 'phone' => 'Phone call', 'instagram' => 'Instagram', 'walk_in' => 'Walk-in', 'other' => 'Other']),
            'paid_methods'    => $opts(['bank_transfer' => 'Bank transfer', 'cash' => 'Cash', 'card' => 'Card', 'mobile_money' => 'Mobile money', 'other' => 'Other']),
            'branches'        => Branch::active()->orderByDesc('is_main')->orderBy('name')->get(['id', 'name', 'address'])->map(fn ($b) => ['id' => $b->id, 'name' => $b->name, 'address' => $b->address])->values(),
            'states'          => ($tenant->currency_code ?: 'NGN') === 'NGN'
                ? collect(json_decode((string) @file_get_contents(public_path('states_lgas.json')), true) ?: [])->pluck('state')->values() : [],
            'can_override_price' => $request->user()->can('Override price'),
            'can_record_payment' => $request->user()->can('Confirm online payment'),
            'discount_limit_percent' => (float) ($tenant->setting('discount_limit_percent', 10) ?? 10),
            'release_with_balance' => (bool) $tenant->setting('release_with_balance', false),
        ]]);
    }

    public function variants(Request $request): JsonResponse
    {
        $tenant = CurrentTenant::require();
        $v = $request->validate(['q' => 'nullable|string|max:100', 'code' => 'nullable|string|max:100']);
        $term = trim((string) ($v['q'] ?? ''));
        $code = trim((string) ($v['code'] ?? ''));   // a scanned barcode / SKU: exact match only
        $variants = ProductVariant::with('product.images')->where('is_active', true)
            ->whereHas('product', fn ($q) => $q->where('status', 'active'))
            ->when($code !== '', fn ($q) => $q->where(fn ($w) => $w->where('barcode', $code)->orWhere('sku', $code)))
            ->when($term !== '', fn ($q) => $q->where(fn ($w) => $w->where('sku', 'like', "%{$term}%")->orWhere('barcode', $term)
                ->orWhere('size', 'like', "%{$term}%")->orWhere('colour', 'like', "%{$term}%")
                ->orWhereHas('product', fn ($p) => $p->where('name', 'like', "%{$term}%"))))
            ->limit(60)->get()->sortBy(fn ($v) => $v->product->name . ' ' . str_pad((string) $v->sort_order, 4, '0', STR_PAD_LEFT))->values();
        $stock = $this->catalog->stock($tenant, $variants);

        return response()->json(['success' => true, 'data' => $variants->map(fn ($v) => [
            'id' => $v->id, 'product' => $v->product->name, 'product_id' => $v->product->public_id, 'label' => $v->label !== 'Standard' ? $v->label : null,
            'sku' => $v->sku, 'barcode' => $v->barcode, 'price' => (float) $v->price, 'compare_at_price' => $v->isOnSale() ? (float) $v->compare_at_price : null,
            'stock' => $stock[$v->id] ?? null, 'image_url' => $v->product->cover_url,
        ])->values()]);
    }

    protected function summaryOf(ShopOrder $o): array
    {
        return [
            'id' => $o->public_id, 'number' => $o->number, 'source' => $o->source,
            'status' => $o->status, 'status_label' => $o->status_label,
            'payment_status' => $o->payment_status, 'payment_status_label' => $o->payment_status_label,
            'payment_method' => $o->payment_method, 'payment_method_label' => $o->payment_method_label,
            'fulfilment' => $o->fulfilment, 'name' => $o->name, 'phone' => $o->phone, 'email' => $o->email,
            'total' => $o->total, 'paid' => $o->amount_paid, 'balance' => $o->balance(), 'currency' => $o->currency,
            'items_count' => $o->itemCount(),
            'items_text' => $o->items->take(3)->map(fn ($i) => ($i->quantity > 1 ? $i->quantity . ' × ' : '') . $i->name . ($i->variant_label ? ' (' . $i->variant_label . ')' : ''))->implode(', ')
                . ($o->items->count() > 3 ? ' +' . ($o->items->count() - 3) . ' more' : ''),
            'image_url' => $o->items->first()?->image_url,
            'proof_waiting' => $o->payment_status === 'pending' && $o->status !== 'cancelled',
            'created_at' => $this->iso($o->created_at),
        ];
    }

    protected function iso($t): ?string
    {
        return $t ? $t->copy()->timezone(CurrentTenant::get()?->timezone ?: config('app.timezone'))->toIso8601String() : null;
    }

    /* =============================== products ================================ */

    public function products(Request $request): JsonResponse
    {
        $request->validate(['q' => 'nullable|string|max:100', 'show' => 'nullable|in:all,shop,hidden,no_pictures']);
        $tenant = CurrentTenant::require();
        $term = trim((string) $request->query('q'));
        $page = Product::with(['category', 'images', 'variants'])->where('status', 'active')
            ->when($term !== '', fn ($q) => $q->search($term))
            ->when($request->query('show') === 'shop', fn ($q) => $q->where('show_in_catalogue', true))
            ->when($request->query('show') === 'hidden', fn ($q) => $q->where('show_in_catalogue', false))
            ->when($request->query('show') === 'no_pictures', fn ($q) => $q->whereDoesntHave('images')->whereNull('image_path'))
            ->orderBy('name')->paginate(30);
        $stock = $this->catalog->stock($tenant, $page->getCollection()->flatMap->variants);

        return response()->json([
            'success' => true,
            'data' => $page->getCollection()->map(fn ($p) => $this->productOf($p, $stock, false))->values(),
            'meta' => ['current_page' => $page->currentPage(), 'last_page' => $page->lastPage(), 'total' => $page->total()],
        ]);
    }

    public function product(Product $product): JsonResponse
    {
        $tenant = CurrentTenant::require();
        $product->load(['category', 'images', 'variants']);
        $stock = $this->catalog->stock($tenant, $product->variants);

        return response()->json(['success' => true, 'data' => $this->productOf($product, $stock, true) + [
            'shop_url' => $product->slug ? $this->settings->url($tenant, 'product/' . $product->slug) : null,
            'max_images' => StoreProductService::MAX_IMAGES,
            'can_manage' => request()->user()->can('Manage store products'),
            'can_see_cost' => request()->user()->can('View costing'),
        ]]);
    }

    public function updateProduct(Request $request, Product $product): JsonResponse
    {
        $data = $request->validate([
            'show_in_catalogue' => 'nullable|boolean', 'is_featured' => 'nullable|boolean', 'badge' => 'nullable|string|max:30',
            'description' => 'nullable|string|max:5000',
            'variants' => 'nullable|array|max:100', 'variants.*.id' => 'required|integer',
            'variants.*.price' => 'nullable|numeric|min:0|max:999999999', 'variants.*.compare_at_price' => 'nullable|numeric|min:0|max:999999999',
            'variants.*.cost_price' => 'nullable|numeric|min:0|max:999999999', 'variants.*.is_active' => 'nullable|boolean',
        ]);
        $rows = collect($data['variants'] ?? [])->mapWithKeys(fn ($r) => [(int) $r['id'] => collect($r)->except('id')->all()])->all();
        $flags = collect($data)->only(['show_in_catalogue', 'is_featured', 'badge', 'description'])
            ->filter(fn ($v, $k) => $request->exists($k))->all();
        $this->products->updatePrices($product->load('variants'), $rows, $request->user(), $flags);

        return $this->product($product->fresh());
    }

    public function addImages(Request $request, Product $product): JsonResponse
    {
        $request->validate([
            'images' => 'required|array|min:1|max:' . StoreProductService::MAX_IMAGES, 'images.*' => 'image|mimes:jpg,jpeg,png,webp|max:8192',
            'colour' => 'nullable|string|max:40',
        ], ['images.*.max' => 'Each picture must be 8 MB or smaller.', 'images.*.image' => 'Only pictures (JPG, PNG or WebP) can be uploaded.']);
        $this->products->addImages($product, $request->file('images'), $request->input('colour'));

        return $this->product($product->fresh());
    }

    public function sortImages(Request $request, Product $product): JsonResponse
    {
        $data = $request->validate(['order' => 'required|array|max:50', 'order.*' => 'integer']);
        $this->products->sortImages($product, $data['order']);

        return $this->product($product->fresh());
    }

    public function coverImage(Product $product, ProductImage $image): JsonResponse
    {
        $this->products->makeCover($product, $image);

        return $this->product($product->fresh());
    }

    public function deleteImage(Product $product, ProductImage $image): JsonResponse
    {
        $this->products->removeImage($product, $image);

        return $this->product($product->fresh());
    }

    protected function productOf(Product $p, array $stock, bool $full): array
    {
        $canCost = request()->user()->can('View costing');
        $variants = $p->variants->sortBy('sort_order')->values();
        $active = $variants->where('is_active', true);
        $untracked = $variants->every(fn ($v) => ($stock[$v->id] ?? null) === null);

        $out = [
            'id' => $p->public_id, 'code' => $p->code, 'name' => $p->name, 'category' => $p->category?->name,
            'image_url' => $p->cover_url, 'images_count' => $p->images->count(),
            'show_in_catalogue' => (bool) $p->show_in_catalogue, 'is_featured' => (bool) $p->is_featured, 'badge' => $p->badge,
            'track_stock' => (bool) $p->track_stock,
            'price_min' => $active->isEmpty() ? null : (float) $active->min('price'),
            'price_max' => $active->isEmpty() ? null : (float) $active->max('price'),
            'on_sale' => $active->contains(fn ($v) => $v->isOnSale()),
            'stock_total' => $untracked ? null : (int) $variants->sum(fn ($v) => $stock[$v->id] ?? 0),
            'variants' => $variants->map(fn ($v) => [
                'id' => $v->id, 'label' => $v->label, 'size' => $v->size, 'colour' => $v->colour, 'sku' => $v->sku,
                'price' => (float) $v->price, 'compare_at_price' => $v->compare_at_price !== null ? (float) $v->compare_at_price : null,
                'cost_price' => $canCost && $v->cost_price !== null ? (float) $v->cost_price : null,
                'is_active' => (bool) $v->is_active, 'stock' => $stock[$v->id] ?? null,
            ])->values(),
        ];
        if ($full) {
            $out['description'] = $p->description;
            $out['images'] = $p->images->map(fn ($i) => ['id' => $i->id, 'url' => $i->url, 'colour' => $i->colour, 'is_cover' => $p->image_path === $i->path])->values();
        }

        return $out;
    }
}
