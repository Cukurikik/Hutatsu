// Tracker OAuth secret gate for the pair-tv `exchange` action (S3).
//
// AniList and Simkl need a client_secret for the auth-code swap. That
// secret lives ONLY in Supabase Edge Function secrets (set by the owner
// through the Supabase dashboard / CLI, never in this repo, never in
// chat). Until the owner installs it, exchange must fail closed with an
// honest, machine-readable error BEFORE any request leaves for the
// tracker — sending an empty secret upstream only produces an opaque
// tracker error and hides the real cause (missing configuration).
//
// MAL uses PKCE with a public client id, so it needs no secret.
//
// The gate returns the secret value to the caller for the token request
// body only. Callers must never log it or put it in a response.

export type TrackerExchangeGate =
  | { ok: true; tracker: string; clientSecret: string | null }
  | {
    ok: false;
    tracker: string;
    error: "tracker_secret_missing" | "bad_tracker";
    // Name of the missing env var (never its value), so the owner can
    // see exactly which secret to install.
    missingEnv?: string;
  };

// Env names are the contract with the owner: these exact names must be
// set as Supabase Edge Function secrets to activate exchange.
export const TRACKER_SECRET_ENV: Record<string, string> = {
  anilist: "ANILIST_TV_CLIENT_SECRET",
  simkl: "SIMKL_CLIENT_SECRET",
};

export function trackerExchangeGate(
  tracker: unknown,
  getEnv: (name: string) => string | undefined,
): TrackerExchangeGate {
  if (tracker === "mal") {
    return { ok: true, tracker, clientSecret: null };
  }
  if (typeof tracker !== "string" || !(tracker in TRACKER_SECRET_ENV)) {
    return {
      ok: false,
      tracker: typeof tracker === "string" ? tracker : "",
      error: "bad_tracker",
    };
  }
  const envName = TRACKER_SECRET_ENV[tracker];
  const secret = getEnv(envName)?.trim() ?? "";
  if (secret.length === 0) {
    return {
      ok: false,
      tracker,
      error: "tracker_secret_missing",
      missingEnv: envName,
    };
  }
  return { ok: true, tracker, clientSecret: secret };
}
