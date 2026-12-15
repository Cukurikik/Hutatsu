import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/team_section.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('parseCommunity drops core team, ghost + bots, tags Contributor', () {
    final json = [
      {'login': 'Cukurikik', 'html_url': 'h1', 'type': 'User'},
      {'login': 'dependabot', 'html_url': 'ho', 'type': 'Bot'},
      {'login': 'ci[bot]', 'html_url': 'h2', 'type': 'Bot'},
      {'login': 'dependabot[bot]', 'html_url': 'h3', 'type': 'Bot'},
      {'login': 'newHelper', 'avatar_url': 'x', 'html_url': 'hx', 'type': 'User'},
    ];
    final out = parseCommunity(json);

    // Only the genuinely new contributor survives; everyone curated/ghost/bot
    // is filtered out.
    expect(out.map((m) => m.name).toList(), ['newHelper']);
    expect(out.single.role, 'Contributor');
    expect(out.single.avatarUrl, 'x');
  });

  test('parseCommunity is empty when only the core team has contributed', () {
    final json = [
      {'login': 'Cukurikik', 'type': 'User'},
      {'login': 'dependabot[bot]', 'type': 'Bot'},
    ];
    expect(parseCommunity(json), isEmpty);
  });

  test('the core team is ANDIKA alone, lead, via Cukurikik', () {
    expect(kCoreTeam.map((m) => m.name), ['ANDIKA']);
    expect(kCoreTeam.single.role, contains('Lead'));
    expect(kCoreTeam.single.github, 'Cukurikik');
    expect(kCoreTeam.single.link, 'https://github.com/Cukurikik');
  });

  test('a core member is not repeated under Community Contributors', () {
    for (final m in kCoreTeam) {
      final gh = m.github;
      if (gh != null) expect(kExcludedFromCommunity, contains(gh.toLowerCase()));
    }
  });

  test('no hand-listed community members are invented', () {
    expect(kFixedCommunity, isEmpty);
  });

  test('TeamMember.avatar falls back to the GitHub avatar, then empty', () {
    const gh = TeamMember(name: 'x', role: 'r', link: WebUrl('l'), github: 'octocat');
    expect(gh.avatar, 'https://github.com/octocat.png?size=200');
    const manual = TeamMember(name: 'ANDIKA', role: 'r', link: WebUrl('l'));
    expect(manual.avatar, '');
  });
}
