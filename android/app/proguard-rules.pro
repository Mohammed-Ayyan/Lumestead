# Preserve Flutter embedding, plugin JNI, and MediaKit native callbacks under R8 minification.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep <methods>;
}

# media_kit / libmpv native hooks
-keep class com.alexmercerind.media_kit_libs_android_video.** { *; }
-keep class com.alexmercerind.media_kit_video.** { *; }
-keep class is.xyz.mpv.** { *; }

# sqlite3 native bridge & flutter_secure_storage Tink crypto
-keep class eu.simonbinder.sqlite3_flutter_libs.** { *; }
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.google.crypto.tink.**

# Flutter deferred components optional Play Core references (unused in standard APK/AAB)
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
