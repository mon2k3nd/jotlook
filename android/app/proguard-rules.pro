# Jotlook Android Release R8 / ProGuard Rules

# Preserve generic signatures, annotations, and inner-class metadata required by
# Gson (flutter_local_notifications), CameraX, and reflection-based plugins.
-keepattributes Signature,InnerClasses,EnclosingMethod,*Annotation*

# Keep Flutter engine, embedding, and plugin bridge classes
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**
-dontwarn io.flutter.plugins.**

# Keep all Jotlook native Android classes (PlatformView, MethodChannels,
# MediaStore bridge, MP4 Slideshow exporter, and Home Screen AppWidget providers)
-keep class com.phd.jotlook.** { *; }

# CameraX & Camera2 interop (used by JotlookNativeCameraView + camera plugin)
-keep class androidx.camera.** { *; }
-keep class * extends androidx.camera.core.impl.CameraConfigProvider { *; }
-keep class * implements androidx.camera.core.CameraXConfig$Provider { *; }

# HomeWidget plugin & AppWidgetProvider receivers
-keep class es.antonborri.home_widget.** { *; }
-keep class * extends android.appwidget.AppWidgetProvider { *; }

# flutter_local_notifications & Gson scheduled-notification serialization
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep public class * implements java.lang.reflect.Type

# Biometric / LocalAuth, SQLite, Location (Geolocator/Geocoding) & Permissions
-keep class androidx.biometric.** { *; }
-keep class io.flutter.plugins.localauth.** { *; }
-keep class com.tekartik.sqflite.** { *; }
-keep class com.baseflow.geolocator.** { *; }
-keep class com.baseflow.geocoding.** { *; }
-keep class com.baseflow.permissionhandler.** { *; }
-keep class com.google.android.gms.location.** { *; }
-keep class com.google.android.gms.common.** { *; }
-dontwarn com.google.android.gms.**

# Suppress benign warnings from optional / compile-only annotations in R8
-dontwarn javax.annotation.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn com.google.j2objc.annotations.**
