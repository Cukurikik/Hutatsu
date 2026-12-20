// Pure input validation for the official pair-tv Edge Function (MB10).
// Kept separate from index.ts so it is unit-testable without a server.
// Every action validates before any database query: malformed codes,
// secrets or blobs never reach tv_pairings.

export const PAIR_CODE_PATTERN = /^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{8}$/;
export const MAX_TRACKER_BLOB_CHARS = 65536;

export function validPairCode(value: unknown): value is string {
  return typeof value === "string" && PAIR_CODE_PATTERN.test(value);
}

export function validTvSecret(value: unknown): value is string {
  return typeof value === "string" &&
    value.length >= 16 &&
    value.length <= 128 &&
    /^[A-Za-z0-9_-]+={0,2}$/.test(value);
}

export function validTrackerBlob(value: unknown): value is string {
  return typeof value === "string" &&
    value.length > 0 &&
    value.length <= MAX_TRACKER_BLOB_CHARS;
}
