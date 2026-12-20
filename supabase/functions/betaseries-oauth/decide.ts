// Pure request validation for the betaseries-oauth Edge Function.
// Kept separate from index.ts so it is unit-testable without a server.

export const BETASERIES_REDIRECT_URI = "hutatsu://auth/betaseries";

export type ExchangeDecision =
  | { ok: true; code: string }
  | { ok: false; status: number; error: string };

/// Validate the client's exchange request. The redirect URI must match the
/// registered callback exactly — anything else is rejected before the
/// secret is ever used, so this function cannot be turned into an open
/// code-exchange oracle for other redirect URIs.
export function decideExchange(body: unknown): ExchangeDecision {
  if (typeof body !== "object" || body === null) {
    return { ok: false, status: 400, error: "bad_request" };
  }
  const { code, redirect_uri } = body as Record<string, unknown>;
  if (redirect_uri !== BETASERIES_REDIRECT_URI) {
    return { ok: false, status: 400, error: "bad_redirect" };
  }
  if (
    typeof code !== "string" || code.length === 0 || code.length > 512 ||
    code.trim() !== code || /[\u0000-\u0020\u007f]/.test(code)
  ) {
    return { ok: false, status: 400, error: "bad_code" };
  }
  return { ok: true, code };
}

/// Whether the server-side credentials are present. Missing env fails
/// closed (503) instead of attempting an exchange that cannot succeed.
export function credentialsConfigured(
  apiKey: string | undefined,
  clientSecret: string | undefined,
): boolean {
  return Boolean(apiKey && apiKey.trim()) &&
    Boolean(clientSecret && clientSecret.trim());
}
