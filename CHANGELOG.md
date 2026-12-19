# Changelog

All notable changes to Hutatsu are documented here, following
Keep a Changelog and Semantic Versioning. The newest entries
are on top; history is kept.

## [Unreleased]

### Security

- Watch-party realtime broadcast privacy: the room channel is
  private (host and joined members only), broadcast payloads
  follow an allowlist with size caps and forbidden credential
  keys, chat is strictly validated, sender-stamped, rate-limited
  and deduplicated, and Kids profiles, incognito, guests and
  unloaded identities can neither send nor receive room
  broadcast. The realtime authorization migration delta still
  needs the safe production apply path.
