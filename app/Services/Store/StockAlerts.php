<?php

namespace App\Services\Store;

use App\Models\Product;
use App\Models\ProductVariant;
use App\Models\StockAlert;
use App\Models\StoreAccount;
use App\Models\Tenant;
use App\Notifications\BackInStock;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Str;

/**
 * Back-in-stock alerts: a shopper leaves their e-mail on a sold-out size; when the shop has
 * it again (stock received, counted or released by a cancelled order) they get one e-mail.
 * The scheduler checks every 15 minutes (fhmp:stock-alerts).
 */
class StockAlerts
{
    public function __construct(protected StoreCatalog $catalog, protected StoreSettings $settings)
    {
    }

    /** Ask to be told. Asking twice for the same size keeps one request (and re-opens one already sent). */
    public function request(Product $product, ProductVariant $variant, string $email, ?string $name, ?string $phone, ?StoreAccount $account): StockAlert
    {
        $alert = StockAlert::firstOrNew(['product_variant_id' => $variant->id, 'email' => mb_strtolower(trim($email))]);
        $alert->fill([
            'product_id' => $product->id, 'account_id' => $account?->id ?? $alert->account_id,
            'name' => $name ?: $alert->name, 'phone' => $phone ?: $alert->phone, 'status' => 'waiting', 'notified_at' => null,
        ]);
        $alert->token ??= Str::random(40);
        $alert->save();

        return $alert;
    }

    /** Send the alerts whose size is available again. Returns how many went. */
    public function sendDue(Tenant $tenant): int
    {
        $alerts = StockAlert::waiting()->with(['product', 'variant'])->get();
        if ($alerts->isEmpty()) {
            return 0;
        }
        $variants = $alerts->pluck('variant')->filter()->unique('id');
        $stock = $this->catalog->stock($tenant, $variants);
        $sent = 0;
        foreach ($alerts as $a) {
            $p = $a->product;
            $v = $a->variant;
            if (! $p || ! $v || ! $p->show_in_catalogue || $p->status !== 'active' || ! $v->is_active) {
                continue;   // hidden from the shop for now: keep waiting
            }
            $left = $stock[$v->id] ?? 0;
            if ($left !== null && $left <= 0) {
                continue;
            }
            // Claim it first so two runs never e-mail twice.
            if (! StockAlert::whereKey($a->id)->where('status', 'waiting')->update(['status' => 'sent', 'notified_at' => now()])) {
                continue;
            }
            try {
                Notification::route('mail', $a->email)->notify(new BackInStock($p, $v, $tenant,
                    $this->settings->url($tenant, 'product/' . $p->slug), $this->settings->url($tenant, 'stock-alerts/' . $a->token . '/stop'), $a->name));
                $sent++;
            } catch (\Throwable $e) {
                StockAlert::whereKey($a->id)->update(['status' => 'waiting', 'notified_at' => null]);
                Log::warning('Back-in-stock e-mail failed: ' . $e->getMessage(), ['alert' => $a->id]);
            }
        }

        return $sent;
    }

    /** Waiting requests per variant id (for the back office). */
    public static function waitingCounts(iterable $variantIds): array
    {
        $ids = collect($variantIds)->filter()->values();

        return $ids->isEmpty() ? [] : StockAlert::waiting()->whereIn('product_variant_id', $ids)
            ->selectRaw('product_variant_id, count(*) n')->groupBy('product_variant_id')->pluck('n', 'product_variant_id')->map(fn ($n) => (int) $n)->all();
    }
}
