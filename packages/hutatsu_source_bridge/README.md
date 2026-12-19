# Hutatsu Source Bridge

A Flutter package for running Mangayomi-compatible JavaScript and Dart
extensions as video, manga, and novel sources inside Hutatsu.

The package reads extension repository indexes, installs source code
locally, and runs each source in its own worker with timeouts and
cancellation. It maps results into shared video, manga-page, and
chapter-text models.

Vendored into the Hutatsu repository (previously a git dependency) so
the bridge is Hutatsu-owned code. Third-party notices: see NOTICE.md
and LICENSES/.
