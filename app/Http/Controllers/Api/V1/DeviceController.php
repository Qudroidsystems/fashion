<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\DeviceToken;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** The staff app registers the phone's push token after signing in, and removes it on sign-out. */
class DeviceController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        $v = $request->validate([
            'token' => 'required|string|max:255',
            'platform' => 'nullable|string|in:android,ios,web',
            'device_name' => 'nullable|string|max:120',
            'app_version' => 'nullable|string|max:30',
        ]);
        // A phone belongs to whoever signed in on it last.
        DeviceToken::updateOrCreate(['token' => $v['token']], [
            'user_id' => $request->user()->id,
            'platform' => $v['platform'] ?? null,
            'device_name' => $v['device_name'] ?? null,
            'app_version' => $v['app_version'] ?? null,
            'last_seen_at' => now(),
        ]);

        return response()->json(['success' => true, 'push' => app(\App\Services\Push\FcmSender::class)->enabled()]);
    }

    public function destroy(Request $request): JsonResponse
    {
        $v = $request->validate(['token' => 'required|string|max:255']);
        DeviceToken::where('token', $v['token'])->where('user_id', $request->user()->id)->delete();

        return response()->json(['success' => true]);
    }

    /** "Send a test notification" in the app: checks Firebase end to end for this person's phones. */
    public function test(Request $request): JsonResponse
    {
        $fcm = app(\App\Services\Push\FcmSender::class);
        $user = $request->user();
        $phones = DeviceToken::where('user_id', $user->id)->count();
        $sent = $fcm->enabled() ? $fcm->toUser($user->id, 'Notifications are working', 'You’ll get new orders, receipts, tasks and reminders here.', ['type' => 'test']) : 0;

        return response()->json(['success' => true, 'push' => $fcm->enabled(), 'phones' => $phones, 'sent' => $sent]);
    }

    /** The app's Account › Notifications: which alerts reach this person's phone in this house, and quiet hours. */
    public function settings(Request $request): JsonResponse
    {
        $m = \App\Models\TenantMembership::where('user_id', $request->user()->id)->firstOrFail();

        return response()->json(['success' => true, 'data' => \App\Support\NotificationPrefs::present($m->notification_prefs) + [
            'push_ready' => app(\App\Services\Push\FcmSender::class)->enabled(),
            'timezone' => \App\Support\Tenancy\CurrentTenant::get()?->timezone ?? config('app.timezone'),
        ]]);
    }

    public function updateSettings(Request $request): JsonResponse
    {
        $v = $request->validate(\App\Support\NotificationPrefs::rules());
        $m = \App\Models\TenantMembership::where('user_id', $request->user()->id)->firstOrFail();
        // Only what was sent changes: the app may send one switch at a time.
        $current = \App\Support\NotificationPrefs::normalise($m->notification_prefs);
        $merged = ['push' => array_replace($current['push'], $v['push'] ?? []), 'quiet' => array_replace($current['quiet'], $v['quiet'] ?? [])];
        $m->update(['notification_prefs' => \App\Support\NotificationPrefs::fromInput($merged)]);

        return $this->settings($request);
    }
}
