import 'package:artonym/core/router/incoming_links.dart';
import 'package:artonym/core/router/routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? open(String url) => IncomingLinks.pathFor(Uri.parse(url));

  test('website links open their page in the app', () {
    expect(
      open('https://www.artandartist.co.in/person/abc123'),
      '/person/abc123',
    );
    expect(open('https://www.artandartist.co.in/org/h1/'), '/org/h1');
    expect(open('https://artandartist.co.in/post/p_9'), '/post/p_9');
    for (final k in ['project', 'opportunity', 'event']) {
      expect(open('https://www.artandartist.co.in/$k/x1'), '/$k/x1');
    }
  });

  test('anything else is left alone', () {
    expect(open('https://www.artandartist.co.in/'), isNull);
    expect(open('https://www.artandartist.co.in/privacy'), isNull);
    expect(open('https://www.artandartist.co.in/settings/data'), isNull);
    expect(open('https://www.artandartist.co.in/person/a/credits'), isNull);
    expect(open('https://www.artandartist.co.in/person/a%2Fb'), isNull);
    expect(open('https://evil.example/person/abc'), isNull);
    expect(open('http://www.artandartist.co.in/person/abc'), isNull);
    expect(open('in.artonym.artonym://sso-callback?x=1'), isNull);
  });

  test('shared links now use www, and older ones still show as cards', () {
    expect(Paths.web('/person/a'), 'https://www.artandartist.co.in/person/a');
    for (final host in [
      'www.artandartist.co.in',
      'artandartist.co.in',
      'artandartist.in',
    ]) {
      final s = Paths.shared('Asha · https://$host/person/a1');
      expect(s?.path, '/person/a1', reason: host);
      expect(s?.label, 'Asha');
    }
  });
}
