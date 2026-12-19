import { assertEquals } from "https://deno.land/std/assert/mod.ts";
import { decideAccountDeletion } from "./decide.ts";

const base = {
  accountEmail: "user@example.com",
  confirmEmail: "user@example.com",
  aal: "aal1",
  hasVerifiedMfaFactor: false,
  amrTimestamps: [1_000_000],
  nowSeconds: 1_000_300,
};

Deno.test("fresh password re-auth + typed email -> allow", () => {
  assertEquals(decideAccountDeletion(base), { allow: true });
});

Deno.test("typed email mismatch -> deny", () => {
  assertEquals(
    decideAccountDeletion({ ...base, confirmEmail: "other@example.com" }),
    { allow: false, error: "confirmation_mismatch" },
  );
});

Deno.test("missing confirmation -> deny", () => {
  assertEquals(
    decideAccountDeletion({ ...base, confirmEmail: null }),
    { allow: false, error: "confirmation_required" },
  );
});

Deno.test("MFA factor but aal1 -> deny", () => {
  assertEquals(
    decideAccountDeletion({ ...base, hasVerifiedMfaFactor: true }),
    { allow: false, error: "mfa_required" },
  );
});

Deno.test("MFA factor and aal2 -> allow", () => {
  assertEquals(
    decideAccountDeletion({
      ...base,
      hasVerifiedMfaFactor: true,
      aal: "aal2",
    }),
    { allow: true },
  );
});

Deno.test("stale re-auth -> deny", () => {
  assertEquals(
    decideAccountDeletion({ ...base, nowSeconds: 1_000_000 + 601 }),
    { allow: false, error: "reauth_required" },
  );
});

Deno.test("no amr proof -> deny", () => {
  assertEquals(
    decideAccountDeletion({ ...base, amrTimestamps: [] }),
    { allow: false, error: "reauth_required" },
  );
});
