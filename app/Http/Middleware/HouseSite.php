<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * The website at the root of the installation belongs to the installation's one fashion house.
 *
 * Site controllers take the house first — e.g. show(Request $request, string $site, string $slug) —
 * so the house is put in front of the address's own parameters ({slug}, {token}, …).
 */
class HouseSite
{
    public function handle(Request $request, Closure $next): Response
    {
        $route = $request->route();
        $params = $route->parameters();
        foreach (array_keys($params) as $key) {
            $route->forgetParameter($key);
        }
        $route->setParameter('site', (string) config('tenancy.default_tenant'));
        foreach ($params as $key => $value) {
            if ($key !== 'site') {
                $route->setParameter($key, $value);
            }
        }

        return $next($request);
    }
}
