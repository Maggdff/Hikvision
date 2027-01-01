import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/colors.dart';
import 'core/config.dart';
import 'ui/auth_screen.dart';
import 'ui/account_profile_gate.dart';
import 'ui/shell.dart';
import 'ui/app_patch.dart';
import 'ui/tabletop/view.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TableGraphics.restore();
  String? initError;
  if (!Config.firebaseConfigured) {
    initError = 'إعدادات Firebase غير موجودة في هذا الإصدار';
  } else {
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: Config.fbApiKey,
          appId: Config.fbAppId,
          messagingSenderId: Config.fbSenderId,
          projectId: Config.fbProjectId,
          authDomain: '${Config.fbProjectId}.firebaseapp.com',
          storageBucket: Config.fbStorageBucket,
        ),
      );
    } catch (e) {
      initError = 'تعذّر تهيئة Firebase';
    }
  }
  runApp(VoiceUpApp(initError: initError));
}

class VoiceUpApp extends StatelessWidget {
  final String? initError;
  const VoiceUpApp({super.key, this.initError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VoiceUp',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        fontFamily: 'Tajawal',
        brightness: Brightness.dark,
        scaffoldBackgroundColor: C.ink,
        colorScheme: const ColorScheme.dark(primary: C.amber, onPrimary: C.onAmber, surface: C.surface),
        useMaterial3: true,
      ),
      builder: (context, child) => ValueListenableBuilder<Color?>(
        valueListenable: appAccent,
        child: child,
        builder: (context, accent, content) {
          final theme = Theme.of(context);
          return Theme(
            data: accent == null ? theme : theme.copyWith(
              colorScheme: theme.colorScheme.copyWith(primary: accent,
                onPrimary: accent.computeLuminance() > .4 ? Colors.black : Colors.white),
            ), child: content!,
          );
        },
      ),
      home: initError != null
          ? Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(initError!, style: plex(14, color: C.muted)))))
          : StreamBuilder<User?>(
              stream: FirebaseAuth.instance.authStateChanges(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Scaffold(body: Loading());
                }
                final user = snap.data;
                return user == null
                    ? const AuthScreen()
                    : AccountProfileGate(key: ValueKey(user.uid), uid: user.uid, child: const Shell());
              },
            ),
    );
  }
}
