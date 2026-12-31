# Flutter & Dart Wrapper
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn com.google.android.play.core.**

# audio_service / Android Auto MediaBrowserService & MediaButtonReceiver
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.just_audio.** { *; }
-keep class androidx.media.** { *; }
-keep class androidx.media3.** { *; }

# photo_manager & Glide / Coil media loaders
-keep class com.fluttercandies.photo_manager.** { *; }
-dontwarn com.bumptech.glide.**

# Android WebView JavaScript bridge
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
