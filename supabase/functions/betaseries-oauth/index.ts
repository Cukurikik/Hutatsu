// BetaSeries OAuth code exchange.
//
// The authorization-code swap needs the app secret, which must never ship
// in the client. The app sends only { code, redirect_uri } here; the API
// key (client_id) and secret are read from this function's server env
// (BETASERIES_API_KEY / BETASERIES_CLIENT_SECRET) and the access token is
// returned to the caller. Nothing is stored, and the code, token and
// secret are never logged.
import {
  BETASERIES_REDIRECT_URI,
  credentialsConfigured,
  decideExchange,
} from "./decide.ts";

const CORS = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") {
    return json({ ok: false, error: "method_not_allowed" }, 405);
  }

  const apiKey = Deno.env.get("BETASERIES_API_KEY");
  const clientSecret = Deno.env.get("BETASERIES_CLIENT_SECRET");
  if (!credentialsConfigured(apiKey, clientSecret)) {
    return json({ ok: false, error: "not_configured" }, 503);
  }

  let body: unknown;
  try {
    body = await req.json();
  } catch (_) {
    return json({ ok: false, error: "bad_request" }, 400);
  }
  const decision = decideExchange(body);
  if (!decision.ok) {
    return json({ ok: false, error: decision.error }, decision.status);
  }

  try {
    const tr = await fetch("https://api.betaseries.com/oauth/access_token", {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        client_id: apiKey!,
        client_secret: clientSecret!,
        redirect_uri: BETASERIES_REDIRECT_URI,
        code: decision.code,
      }).toString(),
    });
    const tj = await tr.json().catch(() => null);
    const token = tj?.access_token;
    if (!tr.ok || typeof token !== "string" || token.length === 0) {
      return json({ ok: false, error: "exchange_failed" }, 400);
    }
    return json({ ok: true, access_token: token });
  } catch (_) {
    return json({ ok: false, error: "exchange_failed" }, 502);
  }
});

function json(b: unknown, status = 200) {
  return new Response(JSON.stringify(b), {
    status,
    headers: { ...CORS, "content-type": "application/json" },
  });
}
