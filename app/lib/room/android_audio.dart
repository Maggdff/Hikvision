import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

/// Android chooses WebRTC playback attributes when creating its shared
/// audio device. Initialise it with media even if a private call comes first.
Future<void> configureVoiceAudio({required bool privateCall}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final media = rtc.AndroidAudioConfiguration.media;
  await rtc.WebRTC.initialize(options: {
    'androidAudioConfiguration': media.toMap(),
  });
  await rtc.Helper.setAndroidAudioConfiguration(
    privateCall ? rtc.AndroidAudioConfiguration.communication : media,
  );
}
