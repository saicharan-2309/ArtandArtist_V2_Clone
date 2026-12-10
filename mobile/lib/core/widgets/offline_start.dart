import 'package:flutter/material.dart';

/// Shown while the app can't start because it can't reach the sign-in
/// service (no internet, or a very slow connection). The app replaces it by
/// itself as soon as the connection is back, so there's nothing to tap.
class OfflineStart extends StatelessWidget {
  const OfflineStart({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Art and Artist',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF2F2F4),
        fontFamily: 'PlusJakartaSans',
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0E0E10),
        fontFamily: 'PlusJakartaSans',
      ),
      home: const _OfflinePage(),
    );
  }
}

class _OfflinePage extends StatelessWidget {
  const _OfflinePage();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = dark ? Colors.white : const Color(0xFF0B1A24);
    final text2 = dark ? const Color(0xFFB4B4BC) : const Color(0xFF55555E);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Center(
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/images/brand/logo.png',
                    width: 72,
                    height: 72,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(height: 28),
                  Text(
                    "Can't connect",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Check that you're online. Art and Artist opens by "
                    'itself as soon as the connection is back.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, height: 1.4, color: text2),
                  ),
                  const SizedBox(height: 28),
                  SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: text2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
