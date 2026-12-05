<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        $this->call([
            PermissionSeeder::class,
            DefaultTenantSeeder::class,
            DefaultWebsiteSeeder::class,   // the website opens with full default content
        ]);
    }
}
