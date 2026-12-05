<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Single fashion house
    |--------------------------------------------------------------------------
    |
    | This edition runs ONE fashion house per installation. Every request runs
    | inside the default tenant below; there is no sign-up for new houses, no
    | house switching, no platform screens and no subscription plans.
    | (The multi-tenant SaaS edition is the separate fashionMultitenant project.)
    | The data keeps its tenant_id columns: they always point at this house.
    |
    */

    'mode' => 'single',

    // Slug of the tenant used in single mode (created by the seeder).
    'default_tenant' => env('TENANCY_DEFAULT_TENANT', 'default'),

    // Header the mobile apps send to pick a tenant (slug or public id).
    // It is only honoured when the signed-in user is an active member.
    'header' => 'X-Tenant',

    // Allow anyone to create a new fashion house from the register page
    // (multi mode only). When false, only platform operators create tenants.
    'self_signup' => false,

    // Subscription states (SRS FR-TEN-005) that may still use the app.
    'usable_statuses' => ['trial', 'active', 'past_due'],

    // Days a new self-signup tenant stays on trial.
    'trial_days' => (int) env('TENANCY_TRIAL_DAYS', 14),

    // Defaults for a new tenant.
    'defaults' => [
        'timezone' => env('TENANT_DEFAULT_TIMEZONE', 'Africa/Lagos'),
        'locale'   => 'en',
        'currency' => env('TENANT_DEFAULT_CURRENCY', 'NGN'),
    ],

];
