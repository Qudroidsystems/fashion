<?php

namespace App\Notifications\Channels;

use App\Models\Tenant;
use App\Models\User;
use App\Services\Push\FcmSender;
use App\Support\AppLink;
use App\Support\NotificationPrefs;
use App\Support\Tenancy\CurrentTenant;
use Illuminate\Notifications\Channels\DatabaseChannel;
use Illuminate\Notifications\Notification;
use Illuminate\Support\Facades\DB;

/**
 * Database notifications stamped with the fashion house they belong to. Each one is also
 * pushed to the person's phones (staff app) after the response, when push is set up.
 */
class TenantDatabaseChannel extends DatabaseChannel
{
    public function send($notifiable, Notification $notification)
    {
        $row = parent::send($notifiable, $notification);

        if ($notifiable instanceof User && $row) {
            $this->push($notifiable->id, $row->data ?? [], $row->tenant_id ?? null, (string) $row->id, $notification::class);
        }

        return $row;
    }

    protected function buildPayload($notifiable, Notification $notification)
    {
        return parent::buildPayload($notifiable, $notification) + [
            'tenant_id' => $notification->tenantId ?? CurrentTenant::id(),
        ];
    }

    protected function push(int $userId, array $data, ?int $tenantId, string $notificationId, string $class): void
    {
        $fcm = app(FcmSender::class);
        // The person's choices for this house (Profile › Notifications / the app): topic switched off, or quiet hours.
        if (! $fcm->enabled() || ! NotificationPrefs::shouldPush($userId, $tenantId, $class)) {
            return;
        }
        $title = (string) ($data['title'] ?? 'Notification');
        $body = $data['body'] ?? null;
        $target = AppLink::target($data['url'] ?? null);
        $payload = [
            'notification_id' => $notificationId,
            'tenant' => $tenantId ? Tenant::whereKey($tenantId)->value('slug') : null,
            'type' => $target['type'] ?? null,
            'id' => $target['id'] ?? null,
        ];
        // After the response and after the surrounding transaction: never slows a page, never pushes a rolled-back save.
        DB::afterCommit(fn () => defer(fn () => $fcm->toUser($userId, $title, $body, $payload)));
    }
}
