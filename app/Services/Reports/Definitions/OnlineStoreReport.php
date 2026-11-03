<?php

namespace App\Services\Reports\Definitions;

use App\Models\CouponRedemption;
use App\Models\ShopOrder;
use App\Models\ShopOrderItem;
use App\Models\User;
use App\Services\Reports\Report;
use App\Services\Reports\ReportFilters;
use App\Services\Reports\ReportResult;

/**
 * Online store: orders from the shop website and orders reps took on WhatsApp / phone,
 * by payment method and source, card-checkout conversion, best sellers, coupons and
 * cancellations. Orders are counted by the day they were placed.
 */
class OnlineStoreReport extends Report
{
    public function key(): string
    {
        return 'online-store';
    }

    public function title(): string
    {
        return 'Online store';
    }

    public function description(): string
    {
        return 'Shop and WhatsApp orders: value, payment methods, where orders come from, card checkouts completed, best sellers and coupons.';
    }

    public function group(): string
    {
        return 'Sales & orders';
    }

    public function icon(): string
    {
        return 'ri-global-line';
    }

    public function permissions(): array
    {
        return ['View online orders', 'View financial reports'];
    }

    public function features(): array
    {
        return ['online_store'];
    }

    public function filters(): array
    {
        return ['range'];
    }

    public const SOURCES = ['web' => 'Shop website', 'whatsapp' => 'WhatsApp', 'phone' => 'Phone call', 'instagram' => 'Instagram', 'walk_in' => 'Walk-in', 'other' => 'Other'];

    public function run(ReportFilters $f, User $user): ReportResult
    {
        $all = ShopOrder::whereBetween('created_at', [$f->fromUtc(), $f->toUtc()])->get();
        // A "real" order: not cancelled, and not a card checkout that was never paid.
        $real = $all->filter(fn ($o) => $o->status !== 'cancelled' && $o->status !== 'pending_payment');
        $value = round($real->sum('total'), 2);
        $paid = round($all->sum('amount_paid'), 2);

        $cards = $all->whereIn('payment_method', ['paystack', 'stripe']);
        $cardsPaid = $cards->filter(fn ($o) => $o->amount_paid > 0)->count();
        $conversion = $cards->count() ? round($cardsPaid / $cards->count() * 100, 1) : null;

        $r = new ReportResult();
        $r->card('Online orders', $value, 'money', $real->count() . ' order(s) placed', 'violet', 'ri-shopping-bag-3-line')
          ->card('Paid online orders', $paid, 'money', $real->count() ? round($real->where('payment_status', 'paid')->count() / max(1, $real->count()) * 100) . '% paid in full' : 'No orders yet', 'teal', 'ri-hand-coin-line')
          ->card('Average order', $real->count() ? round($value / $real->count(), 2) : 0, 'money', 'Items, delivery and discounts', 'blue', 'ri-scales-3-line')
          ->card('Card checkouts completed', $conversion ?? 0, 'percent', $cards->count() ? "{$cardsPaid} of {$cards->count()} started" : 'No card checkouts', 'amber', 'ri-bank-card-line');

        // Trend: value of orders placed per period, website vs taken by staff.
        $buckets = $f->buckets();
        $web = array_fill_keys(array_keys($buckets), 0.0);
        $staff = $web;
        foreach ($real as $o) {
            $k = $f->bucket($o->created_at);
            if (! isset($web[$k])) {
                continue;
            }
            $o->source === 'web' ? $web[$k] += $o->total : $staff[$k] += $o->total;
        }
        $r->chart('bar', array_values($buckets), [
            ['name' => 'Shop website', 'data' => array_map(fn ($v) => round($v, 2), array_values($web))],
            ['name' => 'Taken by staff (WhatsApp, phone…)', 'data' => array_map(fn ($v) => round($v, 2), array_values($staff))],
        ]);

        // By payment method.
        $rows = [];
        foreach ($all->groupBy('payment_method') as $method => $g) {
            $live = $g->filter(fn ($o) => $o->status !== 'cancelled' && $o->status !== 'pending_payment');
            $rows[] = [
                'method' => ShopOrder::PAYMENT_METHODS[$method] ?? ucfirst(str_replace('_', ' ', $method)),
                'orders' => $live->count(), 'value' => round($live->sum('total'), 2), 'paid' => round($g->sum('amount_paid'), 2),
                'cancelled' => $g->where('status', 'cancelled')->count() + $g->where('status', 'pending_payment')->count(),
            ];
        }
        usort($rows, fn ($a, $b) => $b['value'] <=> $a['value']);
        $r->table('methods', 'By payment method', [
            ['key' => 'method', 'label' => 'Method'], ['key' => 'orders', 'label' => 'Orders', 'format' => 'int'],
            ['key' => 'value', 'label' => 'Value', 'format' => 'money'], ['key' => 'paid', 'label' => 'Paid', 'format' => 'money'],
            ['key' => 'cancelled', 'label' => 'Cancelled / not paid', 'format' => 'int'],
        ], $rows, true, null, 'No online orders in this period.');

        // Where orders come from.
        $src = [];
        foreach ($all->groupBy('source') as $source => $g) {
            $live = $g->filter(fn ($o) => $o->status !== 'cancelled' && $o->status !== 'pending_payment');
            $src[] = ['source' => self::SOURCES[$source] ?? ucfirst((string) $source), 'orders' => $live->count(), 'value' => round($live->sum('total'), 2),
                'share' => $value > 0 ? round($live->sum('total') / $value * 100, 1) : 0];
        }
        usort($src, fn ($a, $b) => $b['value'] <=> $a['value']);
        $r->table('sources', 'Where orders come from', [
            ['key' => 'source', 'label' => 'Source'], ['key' => 'orders', 'label' => 'Orders', 'format' => 'int'],
            ['key' => 'value', 'label' => 'Value', 'format' => 'money'], ['key' => 'share', 'label' => 'Share', 'format' => 'percent'],
        ], $src, ['source' => 'Total', 'orders' => array_sum(array_column($src, 'orders')), 'value' => array_sum(array_column($src, 'value')), 'share' => null]);

        // Best sellers (orders that were confirmed — the stock left the shelf).
        $ids = $all->whereNotNull('order_id')->pluck('id');
        $top = $ids->isEmpty() ? collect() : ShopOrderItem::whereIn('shop_order_id', $ids)
            ->selectRaw('name, sum(quantity) qty, sum(line_total) amount, count(distinct shop_order_id) orders')
            ->groupBy('name')->orderByDesc('qty')->limit(15)->get();
        $r->table('products', 'Best sellers', [
            ['key' => 'name', 'label' => 'Product'], ['key' => 'qty', 'label' => 'Pieces', 'format' => 'int'],
            ['key' => 'orders', 'label' => 'Orders', 'format' => 'int'], ['key' => 'amount', 'label' => 'Value', 'format' => 'money'],
        ], $top->map(fn ($t) => ['name' => $t->name, 'qty' => (int) $t->qty, 'orders' => (int) $t->orders, 'amount' => round((float) $t->amount, 2)])->all(),
            null, 'Confirmed online orders only.', 'Nothing confirmed in this period.');

        // Coupons.
        $coupons = $all->isEmpty() ? [] : CouponRedemption::with('coupon:id,code')->whereIn('shop_order_id', $all->pluck('id'))->get()
            ->groupBy('coupon_id')->map(fn ($g) => ['code' => $g->first()->coupon?->code ?? '—', 'uses' => $g->count(), 'discount' => round($g->sum('amount'), 2)])
            ->sortByDesc('uses')->values()->all();
        if ($coupons) {
            $r->table('coupons', 'Discount codes used', [
                ['key' => 'code', 'label' => 'Code'], ['key' => 'uses', 'label' => 'Uses', 'format' => 'int'], ['key' => 'discount', 'label' => 'Discount given', 'format' => 'money'],
            ], $coupons, true);
        }

        // Cancellations.
        $cancelled = $all->where('status', 'cancelled');
        if ($cancelled->isNotEmpty()) {
            $reasons = $cancelled->groupBy(fn ($o) => str_starts_with((string) $o->cancel_reason, 'Not paid or confirmed in time') ? 'Not paid or confirmed in time' : ($o->cancel_reason ?: 'No reason given'))
                ->map(fn ($g, $reason) => ['reason' => \Illuminate\Support\Str::limit($reason, 80), 'orders' => $g->count(), 'value' => round($g->sum('total'), 2)])
                ->sortByDesc('orders')->values()->take(10)->all();
            $r->table('cancelled', 'Cancelled orders', [
                ['key' => 'reason', 'label' => 'Reason'], ['key' => 'orders', 'label' => 'Orders', 'format' => 'int'], ['key' => 'value', 'label' => 'Value', 'format' => 'money'],
            ], $reasons, true);
        }

        $r->note('Orders are counted on the day they were placed. Cancelled orders and card checkouts that were never paid are left out of the totals.')
          ->note('“Card checkouts completed” is the share of Paystack and Stripe checkouts that were paid.')
          ->note('Money from online orders also appears in Sales & money collected; an online order counts as a sale when it is delivered.');

        return $r;
    }
}
