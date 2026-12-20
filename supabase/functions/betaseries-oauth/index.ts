// BetaSeries OAuth code exchange.
//
// The authorization-code swap needs the app secret, which must never ship
// in the client. The app sends only { code, redirect_uri } here; the API
// key (client_id) and secret are read from this function's server env
// (BETASERIES_API_KEY / BETASERIES_CLIENT_SECRET) and the access token is
// returned to the caller. Nothing is stored, and the code, token and
// secret are never logged.
//
// Caller verification, honestly: this function does not require a Hutatsu
// user JWT (tracker connect also works signed-out/guest, so requiring one
// would break that flow). The authorization code itself is the credential
// being exchanged — it is single-use, short-lived, useless without the
// server-side secret, and decide.ts pins the redirect URI exactly, so this
// cannot be turned into an open exchange oracle for other callbacks. The
// client additionally binds the callback to the connect it started with a
// random OAuth `state` nonce (betaseries_service.dart). No PKCE: this is a
// confidential-client exchange; the secret never ships in the client.
// See docs/BACKEND-DOBEL-HARDENING.md.
import {
  BETASERIES_REDIRECT_URI,
  credentialsConfigured,
  decideExchange,
} from "./decide.ts";

// CORS-JUSTIFIED: wildcard origin, never Allow-Credentials, no cookies.
// The native app does not need CORS at all; the header only keeps a future
// web build able to call this. It grants nothing: a browser caller still
// needs a real single-use code, and non-browser callers ignore CORS.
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
      signal: AbortSignal.timeout(10000),
      body: new URLSearchParams({
        client_id: apiKey!,
        client_secret: clientSecret!,
        redirect_uri: BETASERIES_REDIRECT_URI,
        code: decision.code,
      }).toString(),
    });
    const tj = await tr.json().catch(() => null);
    const token = tj?.access_token;
    if (!tr.ok || typeof token !== "string" || token.length === 0 || token.length > 4096) {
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
