# R8 rules for release builds (minify + obfuscation enabled in build.gradle.kts).
# Flutter's own rules are applied automatically by the Flutter Gradle plugin.

# flutter_secure_storage / Tink (EncryptedSharedPreferences)
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**

# just_audio / ExoPlayer
-keep class com.google.android.exoplayer2.** { *; }
-dontwarn com.google.android.exoplayer2.**

# Play Core (deferred components referenced by the Flutter embedding)
-dontwarn com.google.android.play.core.**
