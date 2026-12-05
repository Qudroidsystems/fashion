<?php

namespace App\Services\Push;

use App\Models\DeviceToken;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Sends push notifications to the staff app through Firebase Cloud Messaging (HTTP v1 API).
 *
 * Set up: in Firebase → Project settings → Service accounts, generate a private key (JSON),
 * save it as storage/app/fcm-service-account.json (or point FCM_CREDENTIALS at it) and set
 * FCM_ENABLED=true. FCM_PROJECT_ID is optional — it is read from the key file.
 */
class FcmSender
{
    private ?array $account = null;

    public function enabled(): bool
    {
        return (bool) config('services.fcm.enabled') && $this->account() !== null;
    }

    /**
     * Push one message to every phone a user has signed in on. Tokens Firebase says are
     * gone (app removed, signed out) are deleted. Never throws: push is a nice-to-have.
     *
     * @param  array<string, scalar|null>  $data  delivered to the app with the message (values become strings)
     */
    public function toUser(int $userId, string $title, ?string $body, array $data = []): int
    {
        if (! $this->enabled()) {
            return 0;
        }
        $tokens = DeviceToken::where('user_id', $userId)->pluck('token');
        $sent = 0;
        foreach ($tokens as $token) {
            $sent += $this->send($token, $title, $body, $data) ? 1 : 0;
        }

        return $sent;
    }

    public function send(string $token, string $title, ?string $body, array $data = []): bool
    {
        try {
            $access = $this->accessToken();
            if (! $access) {
                return false;
            }
            $message = [
                'token' => $token,
                'notification' => array_filter(['title' => mb_substr($title, 0, 120), 'body' => $body ? mb_substr($body, 0, 400) : null]),
                'data' => array_map(fn ($v) => (string) $v, array_filter($data, fn ($v) => $v !== null)),
                'android' => ['priority' => 'high', 'notification' => ['channel_id' => 'updates', 'sound' => 'default']],
                'apns' => ['payload' => ['aps' => ['sound' => 'default']]],
            ];
            $res = Http::withToken($access)->timeout(10)
                ->post("https://fcm.googleapis.com/v1/projects/{$this->projectId()}/messages:send", ['message' => $message]);
            if ($res->successful()) {
                return true;
            }
            $status = $res->json('error.status');
            $code = collect($res->json('error.details', []))->pluck('errorCode')->filter()->first();
            $badToken = $status === 'INVALID_ARGUMENT' && str_contains(strtolower((string) $res->json('error.message')), 'registration token');
            if ($res->status() === 404 || $code === 'UNREGISTERED' || $badToken) {
                DeviceToken::where('token', $token)->delete();   // the app was removed or the token is no good
            } elseif ($res->status() === 401) {
                Cache::forget($this->cacheKey());
            }
            Log::info('FCM push not delivered', ['status' => $res->status(), 'error' => $status, 'code' => $code]);
        } catch (Throwable $e) {
            Log::warning('FCM push failed: ' . $e->getMessage());
        }

        return false;
    }

    /** OAuth access token for the service account, cached for just under an hour. */
    protected function accessToken(): ?string
    {
        $acc = $this->account();
        if (! $acc) {
            return null;
        }

        return Cache::remember($this->cacheKey(), now()->addMinutes(55), function () use ($acc) {
            $now = time();
            $enc = fn (array $a) => rtrim(strtr(base64_encode(json_encode($a)), '+/', '-_'), '=');
            $unsigned = $enc(['alg' => 'RS256', 'typ' => 'JWT']) . '.' . $enc([
                'iss' => $acc['client_email'], 'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
                'aud' => $acc['token_uri'] ?? 'https://oauth2.googleapis.com/token', 'iat' => $now, 'exp' => $now + 3600,
            ]);
            if (! openssl_sign($unsigned, $sig, $acc['private_key'], OPENSSL_ALGO_SHA256)) {
                throw new \RuntimeException('Could not sign the FCM token request — check the service-account key.');
            }
            $jwt = $unsigned . '.' . rtrim(strtr(base64_encode($sig), '+/', '-_'), '=');
            $res = Http::asForm()->timeout(10)->post($acc['token_uri'] ?? 'https://oauth2.googleapis.com/token', [
                'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer', 'assertion' => $jwt,
            ])->throw();

            return $res->json('access_token');
        });
    }

    protected function projectId(): string
    {
        return config('services.fcm.project_id') ?: ($this->account()['project_id'] ?? '');
    }

    protected function cacheKey(): string
    {
        return 'fcm:access:' . md5($this->account()['client_email'] ?? '');
    }

    /** The service-account key: a path to the JSON file, or the JSON itself. */
    protected function account(): ?array
    {
        if ($this->account !== null) {
            return $this->account ?: null;
        }
        $src = (string) config('services.fcm.credentials');
        $json = str_starts_with(ltrim($src), '{') ? $src : (is_file($src) ? @file_get_contents($src) : null);
        $acc = $json ? json_decode($json, true) : null;
        $this->account = is_array($acc) && ! empty($acc['client_email']) && ! empty($acc['private_key']) ? $acc : [];

        return $this->account ?: null;
    }
}
