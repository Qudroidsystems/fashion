<?php

use App\Http\Controllers\AuditLogController;
use App\Http\Controllers\DashboardController;
use App\Http\Controllers\NotificationController;
use App\Http\Controllers\PermissionController;
use App\Http\Controllers\ProfileController;
use App\Http\Controllers\RoleController;
use App\Http\Controllers\SearchController;
use App\Http\Controllers\Settings\BranchController;
use App\Http\Controllers\Settings\TenantSettingsController;
use App\Http\Controllers\UserController;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Facades\Session;

/*
|--------------------------------------------------------------------------
| Public
|--------------------------------------------------------------------------
*/

/*
| The house's website and online shop — at the root of the site: "/" is the home page.
| Registered first; staff sign in at /login and work under /dashboard and the module pages.
*/
$siteRoutes = function (string $prefix) {
    $c = \App\Http\Controllers\Sites\SiteController::class;
    Route::get('/', [$c, 'home'])->name($prefix . 'home');
    Route::get('/collection', [$c, 'collection'])->name($prefix . 'collection');
    Route::get('/collection/{style}', [$c, 'style'])->name($prefix . 'style');
    Route::get('/contact', [$c, 'contact'])->name($prefix . 'contact');
    Route::post('/contact', [$c, 'enquire'])->middleware('throttle:10,1')->name($prefix . 'enquire');

    // Online shop
    $shop = \App\Http\Controllers\Sites\ShopController::class;
    Route::get('/shop', [$shop, 'index'])->name($prefix . 'shop');
    Route::get('/product/{slug}', [$shop, 'show'])->where('slug', '[A-Za-z0-9\-]+')->name($prefix . 'product');
    Route::post('/product/{slug}/review', [$shop, 'review'])->where('slug', '[A-Za-z0-9\-]+')->middleware('throttle:5,10')->name($prefix . 'review');
    Route::post('/product/{slug}/notify-me', [$shop, 'notifyMe'])->where('slug', '[A-Za-z0-9\-]+')->middleware('throttle:10,10')->name($prefix . 'notify-me');
    Route::get('/stock-alerts/{token}/stop', [$shop, 'stopAlerts'])->where('token', '[A-Za-z0-9]{40}')->middleware('throttle:20,1')->name($prefix . 'stock-alerts.stop');
    Route::get('/wishlist', [$shop, 'wishlist'])->name($prefix . 'wishlist');
    Route::post('/wishlist', [$shop, 'toggleWishlist'])->middleware('throttle:60,1')->name($prefix . 'wishlist.toggle');
    Route::get('/pages/{page}', [$shop, 'policy'])->name($prefix . 'policy');
    Route::match(['get', 'post'], '/track', [$shop, 'track'])->middleware('throttle:20,1')->name($prefix . 'track');

    $cart = \App\Http\Controllers\Sites\CartController::class;
    Route::get('/cart', [$cart, 'show'])->name($prefix . 'cart');
    Route::get('/cart/mini', [$cart, 'mini'])->name($prefix . 'cart.mini');
    Route::post('/cart/add', [$cart, 'add'])->middleware('throttle:60,1')->name($prefix . 'cart.add');
    Route::post('/cart/update', [$cart, 'update'])->middleware('throttle:120,1')->name($prefix . 'cart.update');
    Route::post('/cart/remove', [$cart, 'remove'])->name($prefix . 'cart.remove');
    Route::post('/cart/coupon', [$cart, 'coupon'])->middleware('throttle:20,1')->name($prefix . 'cart.coupon');

    $co = \App\Http\Controllers\Sites\CheckoutController::class;
    Route::get('/checkout', [$co, 'show'])->name($prefix . 'checkout');
    Route::post('/checkout/quote', [$co, 'quote'])->middleware('throttle:60,1')->name($prefix . 'checkout.quote');
    Route::post('/checkout', [$co, 'place'])->middleware('throttle:10,1')->name($prefix . 'checkout.place');
    Route::get('/checkout/paystack', [$co, 'paystackReturn'])->middleware('throttle:30,1')->name($prefix . 'checkout.paystack');
    Route::get('/checkout/stripe', [$co, 'stripeReturn'])->middleware('throttle:30,1')->name($prefix . 'checkout.stripe');
    Route::get('/order/{token}', [$co, 'order'])->where('token', '[A-Za-z0-9]{48}')->middleware('throttle:60,1')->name($prefix . 'order');
    Route::post('/order/{token}/pay', [$co, 'pay'])->where('token', '[A-Za-z0-9]{48}')->middleware('throttle:10,1')->name($prefix . 'order.pay');
    Route::post('/order/{token}/proof', [$co, 'proof'])->where('token', '[A-Za-z0-9]{48}')->middleware('throttle:10,1')->name($prefix . 'order.proof');
    Route::post('/order/{token}/cancel', [$co, 'cancel'])->where('token', '[A-Za-z0-9]{48}')->middleware('throttle:5,1')->name($prefix . 'order.cancel');

    $acc = \App\Http\Controllers\Sites\AccountController::class;
    Route::get('/account/login', [$acc, 'loginForm'])->name($prefix . 'account.login');
    Route::post('/account/login', [$acc, 'login'])->middleware('throttle:20,1')->name($prefix . 'account.login.post');
    Route::get('/account/register', [$acc, 'registerForm'])->name($prefix . 'account.register');
    Route::post('/account/register', [$acc, 'register'])->middleware('throttle:10,1')->name($prefix . 'account.register.post');
    Route::post('/account/logout', [$acc, 'logout'])->name($prefix . 'account.logout');
    Route::get('/account/google', [$acc, 'google'])->middleware('throttle:20,1')->name($prefix . 'account.google');
    Route::get('/account/google/finish', [$acc, 'googleFinish'])->middleware('throttle:20,1')->name($prefix . 'account.google.finish');
    Route::get('/account/forgot', [$acc, 'forgotForm'])->name($prefix . 'account.forgot');
    Route::post('/account/forgot', [$acc, 'forgot'])->middleware('throttle:5,1')->name($prefix . 'account.forgot.post');
    Route::get('/account/reset/{token}', [$acc, 'resetForm'])->where('token', '[A-Za-z0-9]{64}')->name($prefix . 'account.reset');
    Route::post('/account/reset/{token}', [$acc, 'reset'])->where('token', '[A-Za-z0-9]{64}')->middleware('throttle:10,1')->name($prefix . 'account.reset.post');
    Route::get('/account', [$acc, 'dashboard'])->name($prefix . 'account');
    Route::put('/account', [$acc, 'update'])->name($prefix . 'account.update');
    Route::get('/account/orders', [$acc, 'orders'])->name($prefix . 'account.orders');
    Route::get('/account/addresses', [$acc, 'addresses'])->name($prefix . 'account.addresses');
    Route::post('/account/addresses', [$acc, 'saveAddress'])->name($prefix . 'account.addresses.save');
    Route::delete('/account/addresses/{address}', [$acc, 'deleteAddress'])->whereNumber('address')->name($prefix . 'account.addresses.delete');
};
Route::middleware(\App\Http\Middleware\HouseSite::class)->group(fn () => $siteRoutes('root.'));

// Staff accounts are created by the owner from Users — no public sign-up.
Auth::routes(['verify' => true, 'register' => false]);

// Staff sign in with Google (existing accounts only).
Route::get('/auth/google', [\App\Http\Controllers\Auth\GoogleController::class, 'redirect'])->middleware('throttle:20,1')->name('auth.google');
Route::get('/auth/google/callback', [\App\Http\Controllers\Auth\GoogleController::class, 'callback'])->middleware('throttle:20,1')->name('auth.google.callback');
// Shoppers on every house shop come back from Google here (one fixed redirect URI for all shops).
Route::get('/shop-auth/google/callback', [\App\Http\Controllers\Sites\ShopGoogleController::class, 'callback'])->middleware('throttle:30,1')->name('shop.google.callback');

// CSRF refresh (used by long-open pages)
Route::get('/refresh-csrf', function () {
    abort_unless(request()->ajax(), 404);
    Session::regenerateToken();

    return response()->json(['csrf_token' => csrf_token()]);
})->name('refresh.csrf');

// Customer measurement links (no login; token + expiry + rate limit — SRS §5.5)
Route::get('/m/{token}', [\App\Http\Controllers\Measurements\PublicMeasurementController::class, 'form'])
    ->where('token', '[A-Za-z0-9]{48}')->middleware('throttle:30,1')->name('measure.form');
Route::post('/m/{token}', [\App\Http\Controllers\Measurements\PublicMeasurementController::class, 'submit'])
    ->where('token', '[A-Za-z0-9]{48}')->middleware('throttle:10,1')->name('measure.submit');

/*
|--------------------------------------------------------------------------
| Signed-in (tenant context is set by ResolveTenant in the web group)
|--------------------------------------------------------------------------
*/

// Online payments (SRS FR-ORD-008, FR-ADM-004): provider webhook per house and the customer's return page.

// Client project tracking page (no login; random revocable token — SRS FR-PRJ-006, scenario 39)
Route::get('/t/{token}', [\App\Http\Controllers\Projects\TrackingController::class, 'show'])
    ->where('token', '[A-Za-z0-9]{40}')->middleware('throttle:60,1')->name('projects.track');

Route::post('/webhooks/stripe/{tenant}', \App\Http\Controllers\Payments\StripeWebhookController::class)
    ->where('tenant', '[0-9A-Za-z]{26}')->middleware('throttle:120,1')->name('webhooks.stripe');
Route::post('/webhooks/paystack/{tenant}', [\App\Http\Controllers\Payments\PublicPaymentController::class, 'webhook'])
    ->where('tenant', '[0-9A-Za-z]{26}')->middleware('throttle:120,1')->name('webhooks.paystack');
Route::get('/pay/return', [\App\Http\Controllers\Payments\PublicPaymentController::class, 'return'])->middleware('throttle:30,1')->name('pay.return');

Route::middleware('auth')->group(function () {

    Route::get('/dashboard', [DashboardController::class, 'index'])->name('dashboard');
    Route::get('/search', SearchController::class)->middleware('throttle:60,1')->name('spotlight.search');

    // ── My account ──────────────────────────────────────────────────────
    Route::prefix('profile')->name('profile.')->controller(ProfileController::class)->group(function () {
        Route::get('/settings', 'settings')->name('settings');
        Route::post('/update-info', 'updateInfo')->name('update-info');
        Route::post('/update-avatar', 'updateAvatar')->name('update-avatar');
        Route::post('/update-email', 'updateEmail')->middleware('throttle:10,1')->name('update-email');
        Route::post('/update-password', 'updatePassword')->middleware('throttle:10,1')->name('update-password');
        Route::post('/notifications', 'updateNotifications')->name('notifications');
        Route::post('/phones/{device}/remove', 'removePhone')->whereNumber('device')->name('phones.remove');
    });

    // ── Notifications ───────────────────────────────────────────────────
    Route::get('/notifications', [NotificationController::class, 'index'])->name('notifications.index');
    Route::get('/notifications/feed', [NotificationController::class, 'feed'])->name('notifications.feed');
    Route::post('/notifications/read-all', [NotificationController::class, 'readAll'])->name('notifications.read-all');

    // ── Users, roles & permissions ──────────────────────────────────────
    Route::get('/users/roles', [UserController::class, 'roles'])->name('users.roles');
    Route::resource('users', UserController::class)->only(['index', 'store', 'show', 'update', 'destroy']);

    Route::post('roles/bulk-remove-users', [RoleController::class, 'bulkRemoveUsers'])->name('roles.bulkremoveusers');
    Route::get('/roles/{role}/users', [RoleController::class, 'getRoleUsers'])->name('roles.users');
    Route::get('/roles/{role}/add-users', [RoleController::class, 'adduser'])->name('roles.adduser');
    Route::post('/roles/assign-users', [RoleController::class, 'updateuserrole'])->name('roles.updateuserrole');
    Route::delete('/roles/remove-user/{userid}/{roleid}', [RoleController::class, 'removeuserrole'])
        ->whereNumber(['userid', 'roleid'])->name('roles.removeuserrole');
    Route::resource('roles', RoleController::class)->only(['index', 'store', 'show', 'update', 'destroy']);

    Route::get('/permissions', [PermissionController::class, 'index'])->name('permissions.index');

    Route::get('/audit-logs', [AuditLogController::class, 'index'])->name('audit-logs.index');

    // ── Fashion house settings ──────────────────────────────────────────
    Route::prefix('settings')->name('settings.')->group(function () {
        Route::get('/house', [TenantSettingsController::class, 'edit'])->name('tenant.edit');
        Route::put('/house', [TenantSettingsController::class, 'update'])->name('tenant.update');
        Route::resource('branches', BranchController::class)->only(['index', 'store', 'update', 'destroy']);
    });

    // ── Business modules (SRS roadmap), one route file each ─────────────
    require __DIR__ . '/modules/customers.php';
    require __DIR__ . '/modules/measurements.php';
    require __DIR__ . '/modules/catalogue.php';
    require __DIR__ . '/modules/inventory.php';
    require __DIR__ . '/modules/orders.php';
    require __DIR__ . '/modules/pos.php';
    require __DIR__ . '/modules/production.php';
    require __DIR__ . '/modules/projects.php';
    require __DIR__ . '/modules/finance.php';
    require __DIR__ . '/modules/store.php';
    require __DIR__ . '/modules/attendance.php';
    require __DIR__ . '/modules/materials.php';
    require __DIR__ . '/modules/appointments.php';
    require __DIR__ . '/modules/campaigns.php';

    // House website (settings and the enquiries it receives)
    Route::get('/website', [\App\Http\Controllers\Sites\WebsiteController::class, 'edit'])->name('website.edit');
    Route::put('/website', [\App\Http\Controllers\Sites\WebsiteController::class, 'update'])->name('website.update');
    Route::get('/website/enquiries', [\App\Http\Controllers\Sites\WebsiteController::class, 'enquiries'])->name('site-enquiries.index');
    Route::patch('/website/enquiries/{enquiry}', [\App\Http\Controllers\Sites\WebsiteController::class, 'updateEnquiry'])->name('site-enquiries.update');
    Route::post('/website/enquiries/{enquiry}/convert', [\App\Http\Controllers\Sites\WebsiteController::class, 'convert'])->name('site-enquiries.convert');

});
