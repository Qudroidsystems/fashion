<?php

namespace App\Support;

/** Turns a web link in a notification into the screen the staff app opens for it. */
class AppLink
{
    private const MAP = [
        '#/store/orders/([A-Za-z0-9-]+)$#'     => 'shop_order',   // before "order": online orders live under /store/orders
        '#/orders/([A-Za-z0-9-]+)$#'           => 'order',
        '#/customers/([A-Za-z0-9-]+)$#'        => 'customer',
        '#/production/tasks/([A-Za-z0-9-]+)$#' => 'task',
        '#/inventory/([A-Za-z0-9-]+)$#'        => 'item',
    ];

    /** @return array{type: string, id: string}|null */
    public static function target(?string $url): ?array
    {
        if (! $url) {
            return null;
        }
        $path = parse_url($url, PHP_URL_PATH) ?: '';
        foreach (self::MAP as $re => $type) {
            if (preg_match($re, $path, $m)) {
                return ['type' => $type, 'id' => $m[1]];
            }
        }

        return null;
    }
}
