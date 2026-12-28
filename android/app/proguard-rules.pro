# Keep Flutter engine and plugin reflection entry points intact under R8
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn com.google.android.play.core.**

# Keep flutter_local_notifications receivers and Gson/notification models
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# Keep flutter_secure_storage & Tink crypto classes
# Broad Tink -dontwarn retained for optional runtime/annotation refs until exact R8 output is verified
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**
-dontwarn org.joda.time.**
-dontwarn javax.annotation.**

# Keep sqflite plugin classes
-keep class com.tekartik.sqflite.** { *; }

# Strip verbose debug logs in release builds
-assumenosideeffects class android.util.Log {
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
