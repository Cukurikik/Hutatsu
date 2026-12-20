import { assertEquals } from "https://deno.land/std/assert/mod.ts";
import {
  MAX_TRACKER_BLOB_CHARS,
  validPairCode,
  validTrackerBlob,
  validTvSecret,
} from "./validate.ts";

Deno.test("pair code: exactly 8 unambiguous chars", () => {
  assertEquals(validPairCode("ABCD2345"), true);
  for (const bad of ["abcd2345", "ABCD234", "ABCD23456", "ABCO2345", "", 42, null]) {
    assertEquals(validPairCode(bad), false);
  }
});

Deno.test("tv secret: bounded base64url", () => {
  assertEquals(validTvSecret("a".repeat(32)), true);
  for (const bad of ["short", "a".repeat(129), "has space in it......", 42]) {
    assertEquals(validTvSecret(bad), false);
  }
});

Deno.test("tracker blob: bounded non-empty string", () => {
  assertEquals(validTrackerBlob("x"), true);
  assertEquals(validTrackerBlob(""), false);
  assertEquals(validTrackerBlob("x".repeat(MAX_TRACKER_BLOB_CHARS + 1)), false);
});
