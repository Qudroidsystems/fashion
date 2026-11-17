<?php

namespace Database\Seeders;

use App\Models\Tenant;
use App\Models\User;
use App\Services\Tenancy\TenantProvisioner;
use Illuminate\Database\Seeder;

/**
 * The first fashion house and its Owner account.
 *
 *   single mode → this is THE fashion house of the installation;
 *   multi mode  → the first tenant, and the Owner is also a platform operator.
 *
 * Credentials come from .env (FHMP_ADMIN_*). Change the password after the first sign-in.
 */
class DefaultTenantSeeder extends Seeder
{
    public function run(TenantProvisioner $provisioner): void
    {
        $slug = config('tenancy.default_tenant', 'default');

        $owner = User::firstOrCreate(
            ['email' => env('FHMP_ADMIN_EMAIL', 'admin@fashionhouse.test')],
            [
                'name'     => env('FHMP_ADMIN_NAME', 'House Owner'),
                'password' => env('FHMP_ADMIN_PASSWORD', 'password'),
            ]
        );
        $owner->forceFill(['is_platform_admin' => config('tenancy.mode') !== 'single'])->save();

        $tenant = Tenant::where('slug', $slug)->first();
        $created = ! $tenant;

        if (! $tenant) {
            $tenant = $provisioner->create([
                'name'   => env('FHMP_HOUSE_NAME', 'My Fashion House'),
                'slug'   => $slug,
                'status' => 'active',
            ], $owner);
        } else {
            $provisioner->syncDefaultRoles($tenant);
            app(\App\Services\Measurements\MeasurementStarterKit::class)->install($tenant);
            \App\Services\Catalogue\CatalogueStarter::install($tenant);
        }

        // The installation's own first house keeps everything, like houses that existed before
        // billing: the top plan with no end date. Only on first creation, so a plan the platform
        // super admin sets later is never undone by re-running the seeder.
        if ($created && \Illuminate\Support\Facades\Schema::hasTable('subscriptions')) {
            $top = \App\Models\Plan::orderByDesc('sort_order')->value('id');
            if ($top) {
                \Illuminate\Support\Facades\DB::table('subscriptions')->updateOrInsert(
                    ['tenant_id' => $tenant->id],
                    ['plan_id' => $top, 'interval' => 'monthly', 'status' => 'active', 'trial_ends_at' => null,
                     'current_period_start' => now(), 'current_period_end' => null, 'updated_at' => now(), 'created_at' => now()]
                );
                app(\App\Services\Billing\Entitlements::class)->forget($tenant);
            }
        }

        $this->command?->info("Fashion house: {$tenant->name} ({$tenant->slug})");
        $this->command?->info("Owner sign-in: {$owner->email} / " . (env('FHMP_ADMIN_PASSWORD') ? '(FHMP_ADMIN_PASSWORD)' : 'password'));
    }
}
