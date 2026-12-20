# BE11 — Supabase Realtime Broadcast privacy

Status: client + migration delta ready, **not applied to
production**. Apply
`supabase/migrations/20261219050000_realtime_broadcast_privacy.sql`
through the BE1 safe production path, after the C2 watch-party
privacy migration (`20261219010000_watch_party_privacy.sql`).

Anti-duplication: Broadcast + Presence already existed for Watch
Party only. BE11 adds the missing payload policy
(`lib/features/watch_together/watch_broadcast_policy.dart`):
event allowlist (`host_state`, `chat`), serialized size caps,
forbidden credential/contact keys at any depth, strict chat
schema (exact keys, https-or-empty avatar, no control chars,
live timestamp window), presence key allowlist (identity +
generic state only), receiver rate limit + dedupe with bounded
memory, and sender stamping against the live gate user id.

Gate: `WatchRoomService` now re-reads the shared fail-closed
sync gate before every broadcast send / presence track and on
every received chat message; unwired defaults closed. Kids,
incognito, guest, signed-out and unloaded identity can neither
send nor receive. Channel is private; realtime RLS delta
restricts extension to broadcast/presence, pins the topic to the
exact room-code alphabet, and stops membership probing through
`is_watch_room_member_as`.

Residual: true server-side sender stamping needs a server
broadcast path; a hostile member can still craft payloads with
another member's id at the wire level, bounded by strict schema,
rate limit and member-only channel access.

Base note: this branch predates the C2 gate/changelog files;
merge must keep the C2 controller gate + presence opt-in and
fold the CHANGELOG entry into the merged Unreleased section.
Host-state spoofing by a member is bounded on this branch by
strict receiver validation only; the C2 sequenced host-auth
layer on the merge branch closes it fully.
