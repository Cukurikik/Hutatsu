// In-app account deletion. The app re-authenticates fresh
// (password, plus TOTP when MFA is enabled) and the user types
// their email back before this is called; decide.ts verifies
// that proof from the JWT claims. Order is deliberate:
//   1. tombstone first (sync writes for this account are
//      refused from this moment, even if a later step fails),
//   2. delete the user's rows in every user-data table,
//   3. delete the auth user last (cascades anything left).
// Every step is idempotent, so a retry after a partial failure
// converges. A failure returns ok:false with the stage — the
// app then honestly reports the account as NOT deleted.
// Service-role key stays server-side; it never ships in the app.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { decideAccountDeletion } from "./decide.ts";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { autoRefreshToken: false, persistSession: false } },
);

// [table, owner column] — user_key tables hold auth.uid()::text.
const USER_KEY_TABLES = [
  "profile_mylist_categories",
  "profile_list_categories",
  "profile_mylist",
  "profile_history",
  "profile_reading_history",
  "viewer_profiles",
  "mylist",
  "history",
  "reading_history",
  "backups",
  "subscriptions",
  "notifications",
  "series_groups",
] as const;
const USER_ID_TABLES = [
  "sync_items",
  "sync_mutations",
  "sync_user_state",
  "profile_sync_leases",
] as const;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

function jwtClaims(token: string): Record<string, unknown> {
  const part = token.split(".")[1] ?? "";
  const padded = part.replace(/-/g, "+").replace(/_/g, "/")
    .padEnd(Math.ceil(part.length / 4) * 4, "=");
  return JSON.parse(atob(padded));
}

async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text),
  );
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

Deno.serve(async (req) => {
  try {
    if (req.method !== "POST") return json({ ok: false, error: "method" }, 405);
    const authHeader = req.headers.get("authorization") ?? "";
    const token = authHeader.replace(/^Bearer\s+/i, "");
    if (!token) return json({ ok: false, error: "unauthorized" }, 401);

    const { data: userData, error: userError } =
      await admin.auth.getUser(token);
    const user = userData?.user;
    if (userError || !user) {
      return json({ ok: false, error: "unauthorized" }, 401);
    }

    const body = await req.json().catch(() => ({}));
    const claims = jwtClaims(token);
    const amr = Array.isArray(claims.amr) ? claims.amr : [];
    const decision = decideAccountDeletion({
      accountEmail: user.email ?? null,
      confirmEmail: typeof body.confirm_email === "string"
        ? body.confirm_email
        : null,
      aal: typeof claims.aal === "string" ? claims.aal : null,
      hasVerifiedMfaFactor: (user.factors ?? []).some(
        (f) => f.status === "verified",
      ),
      amrTimestamps: amr
        .map((e) => (e as { timestamp?: unknown })?.timestamp)
        .filter((t): t is number => typeof t === "number"),
      nowSeconds: Math.floor(Date.now() / 1000),
    });
    if (!decision.allow) return json({ ok: false, error: decision.error }, 403);

    const uid = user.id;

    // 1. Tombstone first.
    const emailHash = await sha256Hex(
      `hutatsu-account-tombstone:${(user.email ?? "").trim().toLowerCase()}`,
    );
    const { error: tombError } = await admin
      .from("account_tombstones")
      .upsert(
        { user_id: uid, email_hash: emailHash },
        { onConflict: "user_id" },
      );
    if (tombError) {
      return json({ ok: false, error: "tombstone_failed" }, 500);
    }

    // 2. Delete rows everywhere. Any failure stops before the
    // auth user is touched; the tombstone already refuses new
    // sync writes, and a retry resumes idempotently.
    for (const table of USER_KEY_TABLES) {
      const { error } = await admin.from(table).delete().eq("user_key", uid);
      if (error) return json({ ok: false, error: `delete_failed:${table}` }, 500);
    }
    for (const table of USER_ID_TABLES) {
      const { error } = await admin.from(table).delete().eq("user_id", uid);
      if (error) return json({ ok: false, error: `delete_failed:${table}` }, 500);
    }
    {
      const { error } = await admin.from("watch_rooms").delete()
        .eq("host_key", uid);
      if (error) return json({ ok: false, error: "delete_failed:watch_rooms" }, 500);
    }
    {
      const { error } = await admin.from("tv_pairings").delete()
        .eq("app_user_id", uid);
      if (error) return json({ ok: false, error: "delete_failed:tv_pairings" }, 500);
    }
    {
      const { error } = await admin.from("profiles").delete().eq("id", uid);
      if (error) return json({ ok: false, error: "delete_failed:profiles" }, 500);
    }

    // Avatar objects under the user's prefix (best-effort list,
    // hard failure only on an actual remove error).
    const avatarPaths: string[] = [];
    const { data: objects } = await admin.storage.from("avatars")
      .list(uid, { limit: 1000 });
    for (const o of objects ?? []) avatarPaths.push(`${uid}/${o.name}`);
    const { data: legacy } = await admin.storage.from("avatars")
      .list("legacy", { limit: 1000 });
    for (const o of legacy ?? []) {
      if (o.name.startsWith(`${uid}.`) || o.name.startsWith(`${uid}/`)) {
        avatarPaths.push(`legacy/${o.name}`);
      }
    }
    if (avatarPaths.length > 0) {
      const { error } = await admin.storage.from("avatars")
        .remove(avatarPaths);
      if (error) return json({ ok: false, error: "delete_failed:avatars" }, 500);
    }

    // 3. Auth user last; deleting it also revokes sessions.
    // Existing access tokens stay valid until expiry (short
    // JWT lifetime), but the tombstone + deleted rows mean
    // they can no longer read or resurrect anything.
    const { error: deleteError } = await admin.auth.admin.deleteUser(uid);
    if (deleteError) {
      return json({ ok: false, error: "auth_delete_failed" }, 500);
    }

    return json({ ok: true });
  } catch (_) {
    return json({ ok: false, error: "server_error" }, 500);
  }
});
