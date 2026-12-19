import { assertEquals } from "https://deno.land/std/assert/mod.ts";
import { credentialsConfigured, decideExchange } from "./decide.ts";

Deno.test("exact redirect + code -> ok", () => {
  assertEquals(
    decideExchange({
      code: "abc",
      redirect_uri: "hutatsu://auth/betaseries",
    }),
    { ok: true, code: "abc" },
  );
});

Deno.test("other redirect uri -> rejected before secret use", () => {
  const d = decideExchange({
    code: "abc",
    redirect_uri: "hutatsu://auth/other",
  });
  assertEquals(d.ok, false);
});

Deno.test("missing/empty/oversized code -> rejected", () => {
  for (const code of [undefined, "", "x".repeat(513), 42]) {
    const d = decideExchange({
      code,
      redirect_uri: "hutatsu://auth/betaseries",
    });
    assertEquals(d.ok, false);
  }
});

Deno.test("non-object body -> rejected", () => {
  assertEquals(decideExchange(null).ok, false);
  assertEquals(decideExchange("code").ok, false);
});

Deno.test("missing server credentials -> not configured (503 path)", () => {
  assertEquals(credentialsConfigured(undefined, "s"), false);
  assertEquals(credentialsConfigured("k", undefined), false);
  assertEquals(credentialsConfigured(" ", "s"), false);
  assertEquals(credentialsConfigured("k", "s"), true);
});
