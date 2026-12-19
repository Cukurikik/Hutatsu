import { assertEquals } from "https://deno.land/std/assert/mod.ts";
import { trackerExchangeGate } from "./secrets.ts";

const noEnv = (_name: string) => undefined;

Deno.test("anilist without secret fails closed, naming the env var", () => {
  assertEquals(trackerExchangeGate("anilist", noEnv), {
    ok: false,
    tracker: "anilist",
    error: "tracker_secret_missing",
    missingEnv: "ANILIST_TV_CLIENT_SECRET",
  });
});

Deno.test("simkl without secret fails closed, naming the env var", () => {
  assertEquals(trackerExchangeGate("simkl", noEnv), {
    ok: false,
    tracker: "simkl",
    error: "tracker_secret_missing",
    missingEnv: "SIMKL_CLIENT_SECRET",
  });
});

Deno.test("blank/whitespace secret counts as missing", () => {
  const gate = trackerExchangeGate("anilist", () => "   ");
  assertEquals(gate.ok, false);
  if (!gate.ok) assertEquals(gate.error, "tracker_secret_missing");
});

Deno.test("installed secret passes through for the token request only", () => {
  const gate = trackerExchangeGate(
    "simkl",
    (name) => name === "SIMKL_CLIENT_SECRET" ? "test-value" : undefined,
  );
  assertEquals(gate, { ok: true, tracker: "simkl", clientSecret: "test-value" });
});

Deno.test("mal needs no secret (PKCE public client)", () => {
  assertEquals(trackerExchangeGate("mal", noEnv), {
    ok: true,
    tracker: "mal",
    clientSecret: null,
  });
});

Deno.test("unknown or non-string tracker is rejected", () => {
  assertEquals(trackerExchangeGate("kitsu", noEnv).ok, false);
  assertEquals(trackerExchangeGate(undefined, noEnv).ok, false);
  assertEquals(trackerExchangeGate(42, noEnv).ok, false);
});
