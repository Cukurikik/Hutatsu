// Pure decision for the delete-account Edge Function. The
// caller must prove, in the JWT itself, a FRESH authentication
// (the app re-authenticates with password, plus TOTP when MFA
// is enabled, immediately before calling) and must type the
// account email back. Anything missing fails closed.

export type DeleteDecisionInput = {
  /** Email on the verified auth user. */
  accountEmail: string | null;
  /** Email the user typed back in the app. */
  confirmEmail: string | null;
  /** JWT `aal` claim: "aal1" | "aal2" | null when absent. */
  aal: string | null;
  /** A verified MFA factor exists on the account. */
  hasVerifiedMfaFactor: boolean;
  /** JWT `amr` timestamps (seconds) of authentication methods. */
  amrTimestamps: number[];
  /** Now, seconds since epoch. */
  nowSeconds: number;
};

export type DeleteDecision =
  | { allow: true }
  | { allow: false; error: string };

/** Fresh re-auth window: the password/TOTP proof must be new. */
export const MAX_REAUTH_AGE_SECONDS = 600;

export function decideAccountDeletion(
  i: DeleteDecisionInput,
): DeleteDecision {
  if (!i.accountEmail || !i.confirmEmail) {
    return { allow: false, error: "confirmation_required" };
  }
  if (
    i.confirmEmail.trim().toLowerCase() !==
      i.accountEmail.trim().toLowerCase()
  ) {
    return { allow: false, error: "confirmation_mismatch" };
  }
  if (i.hasVerifiedMfaFactor && i.aal !== "aal2") {
    return { allow: false, error: "mfa_required" };
  }
  const latest = i.amrTimestamps.length
    ? Math.max(...i.amrTimestamps)
    : null;
  if (latest === null || !Number.isFinite(latest)) {
    return { allow: false, error: "reauth_required" };
  }
  const age = i.nowSeconds - latest;
  if (age < -60 || age > MAX_REAUTH_AGE_SECONDS) {
    return { allow: false, error: "reauth_required" };
  }
  return { allow: true };
}
