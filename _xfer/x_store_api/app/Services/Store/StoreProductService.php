<?php

namespace App\Services\Store;

use App\Models\Product;
use App\Models\ProductImage;
use App\Models\ProductVariant;
use App\Models\User;
use App\Services\Audit\AuditLogger;
use App\Support\Tenancy\CurrentTenant;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

/**
 * Shop pictures and prices of a product — used by the web back office and the staff app,
 * so both behave the same: up to MAX_IMAGES pictures, the first one is the cover (and the
 * product's own picture for the till and order lines), "was" prices only above the price,
 * cost only for people who may see costing.
 */
class StoreProductService
{
    public const MAX_IMAGES = 12;

    /** @param UploadedFile[] $files */
    public function addImages(Product $product, array $files, ?string $colour = null): int
    {
        $have = $product->images()->count();
        if ($have + count($files) > self::MAX_IMAGES) {
            throw ValidationException::withMessages(['images' => 'A product can have up to ' . self::MAX_IMAGES . ' pictures. Remove some first.']);
        }
        $tenant = CurrentTenant::require();
        $n = $have;
        foreach ($files as $file) {
            $path = $file->storeAs('tenants/' . $tenant->public_id . '/products/' . $product->public_id,
                Str::lower(Str::random(10)) . '.' . $file->extension(), 'public');
            $product->images()->create(['path' => $path, 'alt' => $product->name, 'colour' => $colour ?: null, 'sort_order' => $n++]);
        }
        // The first picture also becomes the product's picture (till, catalogue, order lines).
        if (! $product->image_path && ($first = $product->images()->first())) {
            $product->update(['image_path' => $first->path]);
        }
        AuditLogger::log('product.images_added', $product, after: ['count' => $n - $have]);

        return $n - $have;
    }

    public function sortImages(Product $product, array $ids): void
    {
        foreach (array_values(array_map('intval', $ids)) as $i => $id) {
            $product->images()->whereKey($id)->update(['sort_order' => $i]);
        }
        if ($first = $product->images()->first()) {
            $product->update(['image_path' => $first->path]);
        }
    }

    public function makeCover(Product $product, ProductImage $image): void
    {
        $this->own($product, $image);
        $product->images()->where('id', '!=', $image->id)->increment('sort_order');
        $image->update(['sort_order' => 0]);
        $product->update(['image_path' => $image->path]);
    }

    public function removeImage(Product $product, ProductImage $image): void
    {
        $this->own($product, $image);
        $wasCover = $product->image_path === $image->path;
        $path = $image->path;
        $image->delete();
        if ($wasCover) {
            $product->update(['image_path' => $product->images()->first()?->path]);
        }
        if (! ProductImage::where('path', $path)->exists() && $product->fresh()->image_path !== $path) {
            Storage::disk('public')->delete($path);
        }
        AuditLogger::log('product.image_removed', $product);
    }

    /**
     * Prices and visibility. $variants: [id => [price, compare_at_price, cost_price, is_active, colour_hex]]
     * (only the keys given are changed).
     */
    public function updatePrices(Product $product, array $variants, User $by, array $flags = []): void
    {
        DB::transaction(function () use ($product, $variants, $by, $flags) {
            $before = $product->variants->pluck('price', 'sku')->all();
            $canCost = $by->can('View costing');
            foreach ($variants as $id => $row) {
                $v = ProductVariant::where('product_id', $product->id)->whereKey((int) $id)->first();
                if (! $v) {
                    continue;
                }
                if (array_key_exists('price', $row) && $row['price'] !== null && $row['price'] !== '') {
                    $v->price = round((float) $row['price'], 2);
                }
                if (array_key_exists('compare_at_price', $row)) {
                    $c = $row['compare_at_price'] !== null && $row['compare_at_price'] !== '' ? round((float) $row['compare_at_price'], 2) : null;
                    $v->compare_at_price = $c && $c > (float) $v->price ? $c : null;
                } elseif ($v->compare_at_price !== null && (float) $v->compare_at_price <= (float) $v->price) {
                    $v->compare_at_price = null;
                }
                if ($canCost && array_key_exists('cost_price', $row)) {
                    $v->cost_price = $row['cost_price'] !== '' && $row['cost_price'] !== null ? round((float) $row['cost_price'], 2) : null;
                }
                if (array_key_exists('is_active', $row)) {
                    $v->is_active = (bool) $row['is_active'];
                }
                if (array_key_exists('colour_hex', $row)) {
                    $v->colour_hex = $row['colour_hex'] ?: null;
                }
                $v->save();
            }
            $product->update(array_intersect_key($flags, array_flip(['show_in_catalogue', 'is_featured', 'badge', 'description'])));
            app(\App\Services\Inventory\ItemService::class)->syncProduct($product->fresh('variants', 'category'));
            AuditLogger::log('product.shop_updated', $product, ['prices' => $before], ['prices' => $product->variants()->pluck('price', 'sku')->all()]);
        });
    }

    protected function own(Product $product, ProductImage $image): void
    {
        abort_unless($image->product_id === $product->id, 404);
    }
}
