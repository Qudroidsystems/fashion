<?php

namespace App\Models;

use App\Models\Concerns\BelongsToTenant;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** "Tell me when it's back": a shopper waiting for a sold-out size / colour. */
class StockAlert extends Model
{
    use BelongsToTenant;

    protected $fillable = ['tenant_id', 'product_id', 'product_variant_id', 'account_id', 'name', 'email', 'phone', 'token', 'status', 'notified_at'];

    protected $casts = ['notified_at' => 'datetime'];

    public function product(): BelongsTo
    {
        return $this->belongsTo(Product::class);
    }

    public function variant(): BelongsTo
    {
        return $this->belongsTo(ProductVariant::class, 'product_variant_id');
    }

    public function scopeWaiting($q)
    {
        return $q->where('status', 'waiting');
    }
}
