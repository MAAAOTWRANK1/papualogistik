# ProGuard / R8 rules untuk PapuaLogistik Digital (Release Production Build)

# Pertahankan Flutter Wrapper & Engine JNI callbacks
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Pertahankan mobile_scanner, CameraX, dan Google ML Kit Barcode Scanning
-keep class dev.steenbakker.mobile_scanner.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-keep class androidx.camera.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn androidx.camera.**

# Pertahankan path_provider dan plugin penyimpanan lokal (Sembast IO)
-keep class io.flutter.plugins.pathprovider.** { *; }

# Pertahankan kelas jaringan / TLS / OkHttp jika dipakai oleh plugin Android
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn javax.annotation.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**

# Pertahankan informasi baris stack trace untuk diagnosis crash
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
