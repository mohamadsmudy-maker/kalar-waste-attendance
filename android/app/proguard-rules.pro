# ئەگەر لە داهاتوودا R8 هەڵبکرێتەوە: ML Kit و Play Services ـی تایبەت بە ڕووخسار مەسڕەوە
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_** { *; }
-keep class com.google.android.odml.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-keep class com.google_mlkit_face_detection.** { *; }
-dontwarn com.google.mlkit.**
