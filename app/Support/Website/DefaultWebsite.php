<?php

namespace App\Support\Website;

use App\Models\Branch;
use App\Models\CatalogueCategory;
use App\Models\Coupon;
use App\Models\FashionStyle;
use App\Models\InventoryItem;
use App\Models\MeasurementTemplate;
use App\Models\Product;
use App\Models\ShippingZone;
use App\Models\StoreBanner;
use App\Models\Tenant;
use App\Services\Catalogue\ProductService;
use App\Services\Catalogue\StyleService;
use App\Services\Inventory\StockLedger;
use App\Services\Store\StoreSettings;
use App\Support\Tenancy\CurrentTenant;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

/**
 * Default content for the house's website, so a fresh installation opens on a complete site:
 * the website and shop switched on, home-page texts, opening hours, hero slides, promo tiles,
 * shop policies and size guide, delivery zones, a welcome coupon, ready-to-wear products with
 * pictures and stock, and made-to-measure styles for the collection page.
 *
 * Safe to run again: it only fills what is empty and never overwrites what the house has
 * written or uploaded. Pictures come from the shop template (public/ecommerce_website/images);
 * they are samples — replace them with the house's own photos before going live.
 *
 *   php artisan fhmp:website-defaults          (also runs from php artisan db:seed)
 */
class DefaultWebsite
{
    /** Ready-to-wear: name, category, description, sizes, [colour => hex], price, was-price, badge, pictures. */
    public const PRODUCTS = [
        ['Belted trench coat', 'Outerwear', 'A classic double-breasted trench with a tie belt and storm flap. Fully lined.', ['S', 'M', 'L', 'XL'], ['Stone' => '#d9cbb4'], 85000, 95000, 'New', ['womens/women-102.jpg', 'womens/women-103.jpg', 'womens/women-104.jpg']],
        ['Wrap wool coat', 'Outerwear', 'Soft wool-blend coat with a wrap front and a self-tie belt.', ['S', 'M', 'L'], ['Black' => '#1b1b1b'], 120000, null, null, ['womens/women-123.jpg', 'womens/women-124.jpg']],
        ['Long duster trench', 'Outerwear', 'Light, flowing duster trench in a washed olive cotton.', ['S', 'M', 'L', 'XL'], ['Olive' => '#8c8a5c'], 78000, null, 'Hot', ['womens/women-131.jpg', 'womens/women-132.jpg', 'womens/women-133.jpg']],
        ['Ribbed racer tank', 'Tops', 'Close-fitting ribbed tank with a racer back. An everyday essential.', ['XS', 'S', 'M', 'L'], ['White' => '#f4f4f1', 'Black' => '#1b1b1b'], 12500, null, null, ['womens/women-10.jpg', 'womens/women-13.jpg', 'womens/women-11.jpg']],
        ['Fine-knit cardigan set', 'Knitwear', 'Matching fine-knit cardigan and vest — wear them together or apart.', ['S', 'M', 'L'], ['Camel' => '#d6b98c'], 38000, null, 'New', ['womens/women-181.jpg', 'womens/women-182.jpg', 'womens/women-184.jpg']],
        ['Knit racer top', 'Knitwear', 'Lightweight knit top with a high neck and racer cut.', ['S', 'M', 'L'], ['Coral' => '#f2544b', 'Red' => '#d22b2b'], 15000, 18000, null, ['womens/women-183.jpg', 'womens/women-12.jpg']],
        ['Woven stripe tote', 'Accessories', 'Roomy woven tote with stitched stripes and long handles.', [], ['Plum stripe' => '#6b4a66'], 22000, null, null, ['womens/women-171.jpg', 'womens/women-172.jpg']],
        ['Round sunglasses', 'Accessories', 'Round frames in honey acetate with tinted lenses.', [], ['Honey' => '#e9a43a'], 18000, null, null, ['womens/women-176.jpg', 'womens/women-177.jpg', 'womens/women-179.jpg']],
        ['Denim overshirt', 'Menswear', 'Mid-wash denim overshirt with chest pockets — layers over anything.', ['M', 'L', 'XL', 'XXL'], ['Mid blue' => '#5f86b5'], 32000, null, 'New', ['mens/men-1.jpg', 'mens/men-2.jpg', 'mens/men-3.jpg']],
        ['Breton striped tee', 'Menswear', 'Long-sleeve cotton tee with classic Breton stripes.', ['M', 'L', 'XL'], ['Ecru / navy' => '#e8e2d2'], 14000, null, null, ['mens/men-11.jpg', 'mens/men-12.jpg']],
        ['Check overshirt', 'Menswear', 'Brushed check overshirt with a button-down front.', ['M', 'L', 'XL'], ['Brown check' => '#7a6a55'], 36000, null, null, ['mens/men-13.jpg', 'mens/men-14.jpg', 'mens/men-15.jpg']],
        ['Shearling-collar jacket', 'Menswear', 'Suede-effect jacket with a warm shearling collar and lining.', ['M', 'L', 'XL'], ['Tan' => '#8b5a2b'], 145000, 160000, 'Limited', ['mens/men-19.jpg', 'mens/men-20.jpg']],
        ['Classic hoodie', 'Menswear', 'Heavyweight cotton hoodie with a kangaroo pocket.', ['M', 'L', 'XL', 'XXL'], ['Khaki' => '#a39a6b'], 26000, null, null, ['mens/men-7.jpg', 'mens/men-8.jpg']],
    ];

    /** Made-to-measure: name, category, audience, from-price, cost, lead days, yards, description, workroom notes, measurement templates, pictures. */
    public const STYLES = [
        ['Silk slip gown', 'Gowns & dresses', 'female', 180000, 90000, 14, 4, 'Bias-cut slip gown in silk satin, cut to your measurements.', 'Bias cut; French seams; adjustable straps.', ['womens_gown'], ['banner/banner-w-text2.jpg']],
        ['Tailored wrap coat', 'Outerwear', 'female', 150000, 70000, 21, 4, 'A wrap coat tailored to your shoulders and length.', 'Half-canvas front; hand-finished lapels.', ['top_shirt'], ['products/womens/women-111.jpg', 'products/womens/women-112.jpg']],
        ['Knit co-ord', 'Shirts & tops', 'female', 60000, 25000, 10, 3, 'Fitted knit top and trousers, made in your colour.', 'Rib-knit trims; elastic-free waist.', ['top_shirt', 'trouser'], ['products/womens/women-185.jpg', 'products/womens/women-186.jpg']],
        ['Bespoke shirt', 'Shirts & tops', 'male', 45000, 18000, 7, 3, 'Your shirt, your fit: collar, cuffs and length to your measurements.', 'Single-needle side seams; split yoke.', ['top_shirt'], ['products/mens/men-5.jpg', 'products/mens/men-17.jpg']],
        ['Utility overshirt', 'Menswear', 'male', 55000, 22000, 10, 3, 'Workwear-inspired overshirt with patch pockets, cut to measure.', 'Flat-felled seams; corozo buttons.', ['top_shirt'], ['products/mens/men-18.jpg', 'products/mens/men-16.jpg']],
    ];

    /** Hero slides and promo tiles: placement, picture, eyebrow, title, subtitle, button, link, text colour. */
    public const BANNERS = [
        ['hero', 'slider/slider-fashion-eleganNest1.jpg', 'NEW SEASON', 'Made for every occasion', 'Ready-to-wear pieces and made-to-measure designs from our studio.', 'Shop now', 'shop', 'dark'],
        ['hero', 'slider/slider-fashion-main1.jpg', 'MENSWEAR', 'Tailored for him', 'Shirts, overshirts and jackets cut to sit just right.', 'Shop menswear', 'shop', 'light'],
        ['hero', 'slider/slider-fashion-trendset1.jpg', 'MADE TO MEASURE', 'Designed around you', 'Book a fitting and we will cut it to your exact measurements.', 'Book a fitting', 'contact?type=booking', 'light'],
        ['promo', 'banner/banner-lookbook-1.jpg', 'KNITWEAR', 'Soft knits, easy layers', 'Cardigans, knit tops and co-ords.', 'Shop knitwear', 'shop', 'dark'],
        ['promo', 'banner/banner-w-text2.jpg', 'BRIDAL & EVENING', 'Gowns cut for you', 'See the collection and book a fitting.', 'View collection', 'collection', 'dark'],
    ];

    /** Lookbook pictures (shop template) and the house video. */
    public const GALLERY = [
        'gallery/gallery-1.jpg', 'collections/cls-header.jpg', 'gallery/gallery-3.jpg', 'gallery/gallery-cls1.jpg',
        'gallery/gallery-5.jpg', 'gallery/lookbook-4.jpg', 'gallery/gallery-cls3.jpg', 'gallery/lookbook-1.jpg',
        'gallery/gallery-cls2.jpg', 'gallery/lookbook-3.jpg', 'gallery/gallery-cls4.jpg', 'gallery/lookbook-2.jpg',
    ];

    public const VIDEO = 'video/bg-video1.mp4';

    public const SIZE_GUIDE = "Women (bust / waist / hips, in inches)\n"
        . "XS: 32 / 25 / 35\nS: 34 / 27 / 37\nM: 36 / 29 / 39\nL: 39 / 32 / 42\nXL: 42 / 35 / 45\n\n"
        . "Men (chest / waist, in inches)\n"
        . "M: 38–40 / 32–34\nL: 41–43 / 35–37\nXL: 44–46 / 38–40\nXXL: 47–49 / 41–43\n\n"
        . "Between sizes? Choose the larger one — or book a fitting and we'll make it to measure.";

    protected array $log = [];

    public function __construct(protected ProductService $products, protected StyleService $styles, protected StockLedger $ledger)
    {
    }

    /** @return string[] what was added */
    public function install(Tenant $tenant): array
    {
        $this->log = [];
        $previous = Auth::user();

        try {
            CurrentTenant::run($tenant, function (Tenant $tenant) {
                // Records are created "by" the owner (catalogue history, stock movements).
                if ($ownerId = $tenant->memberships()->where('is_owner', true)->value('user_id')) {
                    Auth::onceUsingId($ownerId);
                }
                $this->settings($tenant);
                $this->delivery();
                $this->banners($tenant);
                $this->catalogue($tenant);
                $this->collection($tenant);
            });
        } finally {
            $previous ? Auth::setUser($previous) : Auth::forgetUser();
        }

        return $this->log;
    }

    /* ---------------------------------------------------------------- texts */

    protected function settings(Tenant $tenant): void
    {
        $settings = $tenant->settings ?? [];
        $site = (array) ($settings['website'] ?? []);
        $defaults = [
            'enabled'     => true,
            'show_prices' => true,
            'headline'    => $tenant->name,
            'tagline'     => 'Ready-to-wear and made-to-measure clothing, cut and sewn in our studio.',
            'about'       => $tenant->name . " is a fashion house that makes clothes for real life and big days.\n\n"
                . 'Shop our ready-to-wear pieces online, or let us make something just for you: we take your measurements, '
                . 'help you choose the fabric and style, and cut and sew it in our own workroom — with fittings along the way '
                . "until it fits perfectly.\n\nVisit the studio, send us a message, or book a fitting.",
            'hours'       => "Mon–Fri 9am – 6pm\nSat 10am – 4pm\nSun closed",
            'whatsapp'    => $tenant->phone ?: null,
        ];
        $added = 0;
        foreach ($defaults as $key => $value) {
            if ($value !== null && (! array_key_exists($key, $site) || $site[$key] === null || $site[$key] === '')) {
                $site[$key] = $value;
                $added++;
            }
        }
        if (empty($site['hero_path']) && ($path = $this->copy($tenant, 'banner/about-us.jpg', 'website'))) {
            $site['hero_path'] = $path;
            $added++;
        }
        if (empty($site['video_path']) && ($path = $this->copy($tenant, self::VIDEO, 'site'))) {
            $site['video_path'] = $path;
            $this->log[] = 'website video';
        }
        if (empty($site['gallery'])) {
            $site['gallery'] = array_values(array_filter(array_map(fn ($pic) => $this->copy($tenant, $pic, 'site/gallery'), self::GALLERY)));
            if ($site['gallery']) {
                $this->log[] = count($site['gallery']) . ' lookbook picture(s)';
            }
        }
        $settings['website'] = $site;

        // The online shop: on, with policies and a size guide. Only switched on if the house hasn't set the shop up yet.
        $store = (array) ($settings['store'] ?? []);
        if (empty($store)) {
            $store = array_replace_recursive(StoreSettings::DEFAULTS, [
                'enabled'      => true,
                'announcement' => 'Free delivery in Lagos on orders over ₦100,000',
                // Ordering on WhatsApp and paying on delivery work with no set-up. Switch on Paystack, Stripe or bank
                // transfer in Online store › Settings once the house's own keys / account details are entered.
                'methods'      => ['paystack' => false, 'stripe' => false, 'bank_transfer' => false, 'whatsapp' => true, 'pay_on_delivery' => true],
                'policies'     => self::policies($tenant),
                'size_guide'   => self::SIZE_GUIDE,
            ]);
            $this->log[] = 'online shop switched on, with shipping, returns, terms and privacy pages and a size guide';
        } else {
            foreach (self::policies($tenant) as $k => $text) {
                if (empty($store['policies'][$k])) {
                    $store['policies'][$k] = $text;
                    $added++;
                }
            }
            if (empty($store['size_guide'])) {
                $store['size_guide'] = self::SIZE_GUIDE;
                $added++;
            }
        }
        $settings['store'] = $store;

        $tenant->forceFill(['settings' => $settings])->save();
        if ($added) {
            $this->log[] = "website texts filled in ({$added})";
        }
    }

    protected static function policies(Tenant $tenant): array
    {
        return [
            'shipping' => "We deliver across Nigeria.\n\nLagos: 1–2 working days.\nRest of Nigeria: 3–5 working days.\n\n"
                . "You can also collect your order from our studio — we'll message you when it's ready (usually within 24 hours).\n\n"
                . 'Made-to-measure pieces are ready on the date we agree with you at your fitting.',
            'returns'  => 'Ready-to-wear: unworn items with their tags can be exchanged or returned within 7 days of delivery. '
                . "Send us a message with your order number to arrange it.\n\n"
                . "Made-to-measure pieces are cut for you, so they can't be returned — but we'll adjust the fit free of charge "
                . 'within 14 days of collection.',
            'terms'    => "By placing an order with {$tenant->name} you agree to these terms.\n\n"
                . 'Prices are in Naira and include VAT where it applies. An order is confirmed once payment is received '
                . "(or, for pay on delivery, once we confirm it with you).\n\n"
                . 'For made-to-measure orders a deposit secures your slot in the workroom; the balance is due at collection.',
            'privacy'  => 'We use your name, phone number, e-mail and address only to process your orders, deliver them and '
                . "keep you updated. Your measurements are kept so we can make for you again.\n\n"
                . 'We never sell your details. Ask us at any time to see, correct or delete the information we hold about you.',
        ];
    }

    /* ---------------------------------------------------------- delivery */

    protected function delivery(): void
    {
        if (! ShippingZone::exists()) {
            ShippingZone::create(['name' => 'Lagos', 'states' => ['Lagos'], 'fee' => 3000, 'free_over' => 100000, 'eta' => '1–2 working days', 'sort_order' => 1]);
            ShippingZone::create(['name' => 'Rest of Nigeria', 'states' => null, 'fee' => 6500, 'eta' => '3–5 working days', 'sort_order' => 2]);
            $this->log[] = 'delivery zones: Lagos and rest of Nigeria';
        }
        if (! Coupon::exists()) {
            Coupon::create(['code' => 'WELCOME10', 'description' => '10% off your first order', 'type' => 'percent', 'value' => 10, 'usage_per_customer' => 1, 'is_active' => true]);
            $this->log[] = 'coupon WELCOME10';
        }
    }

    /* ----------------------------------------------------------- banners */

    protected function banners(Tenant $tenant): void
    {
        foreach (['hero', 'promo'] as $placement) {
            if (StoreBanner::where('placement', $placement)->exists()) {
                continue;
            }
            $n = 0;
            foreach (self::BANNERS as $i => [$place, $pic, $eyebrow, $title, $subtitle, $button, $link, $colour]) {
                if ($place !== $placement || ! ($path = $this->copy($tenant, $pic, 'banners'))) {
                    continue;
                }
                StoreBanner::create(['placement' => $place, 'eyebrow' => $eyebrow, 'title' => $title, 'subtitle' => $subtitle, 'button_text' => $button,
                    'link' => $link, 'image_path' => $path, 'text_colour' => $colour, 'sort_order' => $i, 'is_active' => true]);
                $n++;
            }
            if ($n) {
                $this->log[] = $n . ($placement === 'hero' ? ' hero slide(s)' : ' promo tile(s)');
            }
        }
    }

    /* ------------------------------------------------- ready-to-wear shop */

    protected function catalogue(Tenant $tenant): void
    {
        $branch = Branch::where('is_main', true)->value('id') ?? Branch::value('id');
        $n = 0;
        foreach (self::PRODUCTS as $i => [$name, $category, $desc, $sizes, $colours, $price, $was, $badge, $pics]) {
            if (Product::where('name', $name)->exists()) {
                continue;
            }
            $rows = [];
            foreach ($colours as $colour => $hex) {
                foreach ($sizes ?: [null] as $size) {
                    $rows[] = ['size' => $size, 'colour' => $colour, 'price' => $price, 'cost_price' => round($price * .45), 'reorder_level' => 2, 'is_active' => true];
                }
            }
            $p = $this->products->save(null, ['name' => $name, 'category_id' => $this->category($category), 'description' => $desc,
                'show_in_catalogue' => true, 'track_stock' => true], $rows);
            $p->update(['badge' => $badge, 'is_featured' => $i < 8, 'details' => 'Made in our studio. Dry clean or hand wash cold.']);
            foreach ($p->variants as $v) {
                $v->update(['colour_hex' => $colours[$v->colour] ?? null, 'compare_at_price' => $was]);
                if ($branch && ($item = InventoryItem::where('product_variant_id', $v->id)->first())) {
                    $this->ledger->post($item, $branch, 6, 'opening', ['unit_cost' => round($price * .45), 'reason' => 'Opening stock (website sample)']);
                }
            }
            foreach (array_values($pics) as $k => $pic) {
                if ($path = $this->copy($tenant, 'products/' . $pic, 'products/' . $p->public_id)) {
                    $p->images()->create(['path' => $path, 'alt' => $name, 'sort_order' => $k]);
                }
            }
            if ($first = $p->images()->orderBy('sort_order')->first()) {
                $p->update(['image_path' => $first->path]);
            }
            $n++;
        }
        if ($n) {
            $this->log[] = "{$n} ready-to-wear product(s) with pictures and opening stock";
        }
    }

    /* ------------------------------------------- made-to-measure collection */

    protected function collection(Tenant $tenant): void
    {
        $templates = MeasurementTemplate::pluck('id', 'code');
        $n = 0;
        foreach (self::STYLES as [$name, $category, $audience, $price, $cost, $lead, $yards, $desc, $tech, $tpls, $pics]) {
            if (FashionStyle::where('name', $name)->exists()) {
                continue;
            }
            $style = $this->styles->create(
                ['name' => $name, 'category_id' => $this->category($category), 'audience' => $audience, 'show_in_catalogue' => true],
                ['description' => $desc, 'technical_notes' => $tech, 'base_price' => $price, 'estimated_cost' => $cost, 'lead_time_days' => $lead,
                    'fabric_quantity' => $yards, 'fabric_unit' => 'yd', 'price_options' => []],
                collect($tpls)->map(fn ($c) => $templates[$c] ?? null)->filter()->values()->all(),
            );
            $draft = $style->draft()->first();
            foreach (array_values($pics) as $k => $pic) {
                if ($path = $this->copy($tenant, $pic, 'styles/' . $style->public_id)) {
                    $draft->images()->create(['path' => $path, 'sort_order' => $k]);
                }
            }
            $this->styles->publish($draft, 'Website starter collection');
            $n++;
        }
        if ($n) {
            $this->log[] = "{$n} made-to-measure style(s) in the collection";
        }
    }

    /* ------------------------------------------------------------ helpers */

    protected function category(string $name): int
    {
        return CatalogueCategory::firstOrCreate(['name' => $name], ['is_active' => true])->id;
    }

    /** Copy a template picture into the house's public storage; null when the template isn't installed. */
    protected function copy(Tenant $tenant, string $picture, string $folder): ?string
    {
        $source = public_path(config('store.assets', 'ecommerce_website') . '/images/' . ltrim($picture, '/'));
        if (! is_file($source)) {
            return null;
        }
        $path = 'tenants/' . $tenant->public_id . '/' . trim($folder, '/') . '/' . Str::lower(Str::random(10)) . '.' . pathinfo($source, PATHINFO_EXTENSION);
        Storage::disk('public')->put($path, file_get_contents($source));

        return $path;
    }
}
