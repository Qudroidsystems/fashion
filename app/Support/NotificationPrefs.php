<?php

namespace App\Support;

use App\Models\Tenant;
use App\Models\TenantMembership;
use App\Notifications;
use Carbon\CarbonImmutable;

/**
 * Which alerts reach a person's phone, per fashion house, and their quiet hours. The bell on
 * the website and in the app always keeps everything; these settings only decide what is
 * pushed to the phone.
 */
class NotificationPrefs
{
    /** topic => [label, description, notification classes] */
    public const TOPICS = [
        'online_orders' => ['Online orders', 'New shop and WhatsApp orders, payment receipts to check, payments', [Notifications\NewOnlineOrder::class]],
        'enquiries'     => ['Enquiries', 'Messages from the website and measurements customers send in', [Notifications\NewSiteEnquiry::class, Notifications\MeasurementSubmitted::class]],
        'work'          => ['Workroom', 'Tasks given to you and failed quality checks', [Notifications\TaskAssigned::class, Notifications\QualityCheckFailed::class]],
        'deliveries'    => ['Orders at risk', 'Orders that may be late', [Notifications\DeliveryAtRisk::class]],
        'fittings'      => ['Fittings & appointments', 'Fittings due and appointments booked with you', [Notifications\FittingReminderDue::class, Notifications\AppointmentBooked::class]],
        'projects'      => ['Weddings & projects', 'Project milestones published', [Notifications\ProjectPublished::class]],
        'stock'         => ['Stock', 'Low stock and customer materials due back', [Notifications\LowStock::class, Notifications\MaterialsAwaitingReturn::class]],
        'account'       => ['Subscription & summaries', 'Plan and billing news, the weekly summary', [Notifications\BillingNotice::class, Notifications\WeeklySummaryNotice::class]],
    ];

    public static function topicOf(string $notificationClass): ?string
    {
        foreach (self::TOPICS as $key => [, , $classes]) {
            if (in_array($notificationClass, $classes, true)) {
                return $key;
            }
        }

        return null;
    }

    /** Settings with defaults filled in: everything on, no quiet hours. */
    public static function normalise(?array $prefs): array
    {
        $push = [];
        foreach (array_keys(self::TOPICS) as $k) {
            $push[$k] = (bool) ($prefs['push'][$k] ?? true);
        }
        $q = $prefs['quiet'] ?? [];

        return [
            'push' => $push,
            'quiet' => [
                'enabled' => (bool) ($q['enabled'] ?? false),
                'from' => self::time($q['from'] ?? null) ?? '22:00',
                'to' => self::time($q['to'] ?? null) ?? '07:00',
            ],
        ];
    }

    /** Validated input → stored shape. */
    public static function fromInput(array $in): array
    {
        $push = [];
        foreach (array_keys(self::TOPICS) as $k) {
            $push[$k] = filter_var($in['push'][$k] ?? false, FILTER_VALIDATE_BOOLEAN);
        }

        return ['push' => $push, 'quiet' => [
            'enabled' => filter_var($in['quiet']['enabled'] ?? false, FILTER_VALIDATE_BOOLEAN),
            'from' => self::time($in['quiet']['from'] ?? null) ?? '22:00',
            'to' => self::time($in['quiet']['to'] ?? null) ?? '07:00',
        ]];
    }

    public static function rules(): array
    {
        return [
            'push' => 'nullable|array',
            'push.*' => 'nullable|boolean',
            'quiet' => 'nullable|array',
            'quiet.enabled' => 'nullable|boolean',
            'quiet.from' => ['nullable', 'regex:/^([01]\d|2[0-3]):[0-5]\d$/'],
            'quiet.to' => ['nullable', 'regex:/^([01]\d|2[0-3]):[0-5]\d$/'],
        ];
    }

    /** For the app and the settings page. */
    public static function present(?array $prefs): array
    {
        $p = self::normalise($prefs);

        return [
            'topics' => collect(self::TOPICS)->map(fn ($t, $k) => ['key' => $k, 'label' => $t[0], 'description' => $t[1], 'push' => $p['push'][$k]])->values()->all(),
            'quiet' => $p['quiet'],
        ];
    }

    /** Should this notification go to the person's phone now? */
    public static function shouldPush(int $userId, ?int $tenantId, string $notificationClass, ?CarbonImmutable $now = null): bool
    {
        if (! $tenantId) {
            return true;
        }
        $raw = TenantMembership::withoutGlobalScopes()->where('tenant_id', $tenantId)->where('user_id', $userId)->value('notification_prefs');
        $prefs = self::normalise(is_string($raw) ? json_decode($raw, true) : $raw);
        $topic = self::topicOf($notificationClass);
        if ($topic && ! $prefs['push'][$topic]) {
            return false;
        }
        if ($prefs['quiet']['enabled']) {
            $tz = Tenant::whereKey($tenantId)->value('timezone') ?: config('app.timezone');
            $t = ($now ?? CarbonImmutable::now())->setTimezone($tz)->format('H:i');
            [$from, $to] = [$prefs['quiet']['from'], $prefs['quiet']['to']];
            $quiet = $from <= $to ? ($t >= $from && $t < $to) : ($t >= $from || $t < $to);   // e.g. 22:00 → 07:00 wraps midnight
            if ($quiet) {
                return false;
            }
        }

        return true;
    }

    private static function time(mixed $v): ?string
    {
        return is_string($v) && preg_match('/^([01]\d|2[0-3]):[0-5]\d$/', $v) ? $v : null;
    }
}
