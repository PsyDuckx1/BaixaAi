# youtubedl-android & FFmpeg (junkfood02)
-keep class com.yausername.** { *; }
-keep class io.github.junkfood02.** { *; }
-keep class org.apache.commons.compress.** { *; }
-dontwarn org.apache.commons.compress.**

# Jackson / JSON serialization used internally by youtubedl-android
-keep class com.fasterxml.jackson.** { *; }
-dontwarn com.fasterxml.jackson.**

# App native classes (MethodChannel, Services, Activities)
-keep class com.socialdownloader.app.** { *; }

# Native methods
-keepclasseswithmembernames class * {
    native <methods>;
}
