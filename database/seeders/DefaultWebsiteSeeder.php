<?php

namespace Database\Seeders;

use App\Models\Tenant;
use App\Support\Website\DefaultWebsite;
use Illuminate\Database\Seeder;

/**
 * Fills the house's website with default content (see App\Support\Website\DefaultWebsite).
 * Runs as part of `php artisan db:seed`; safe to run again — it only fills what is empty.
 */
class DefaultWebsiteSeeder extends Seeder
{
    public function run(DefaultWebsite $website): void
    {
        $tenant = Tenant::where('slug', config('tenancy.default_tenant'))->firstOrFail();

        foreach ($website->install($tenant) as $line) {
            $this->command?->line('  website: ' . $line);
        }
    }
}
