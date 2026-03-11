# MediaPipe keep rules
-keep class com.google.mediapipe.** { *; }
-dontwarn com.google.mediapipe.**

# Flutter
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

# OkHttp
-dontwarn okhttp3.**
-keep class okhttp3.** { *; }

# JSON
-keep class org.json.** { *; }

# Apache POI (optional)
-keep class org.apache.poi.** { *; }
-keep class org.openxmlformats.** { *; }
-dontwarn org.apache.poi.**
-dontwarn org.openxmlformats.**

# PDFBox
-keep class com.tom_roush.pdfbox.** { *; }
-dontwarn com.tom_roush.pdfbox.**

# MediaPipe / AutoValue / Javax (Resolves R8 missing class errors)
-dontwarn javax.lang.model.**
-dontwarn autovalue.shaded.**
-dontwarn aQute.bnd.annotation.spi.**
-dontwarn javax.xml.stream.**
-dontwarn net.sf.saxon.**
-dontwarn org.osgi.framework.**
-dontwarn org.apache.xmlbeans.**
-dontwarn org.apache.logging.log4j.**
-dontwarn java.awt.**
-dontwarn com.graphbuilder.**

# Fix for Flogger / MediaPipe Graph "no caller found on the stack"
-keepattributes SourceFile,LineNumberTable
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,Exceptions

-keep class com.google.common.** { *; }
-dontwarn com.google.common.**

-keep class com.google.protobuf.** { *; }
-keepclassmembers class com.google.protobuf.** { *; }
-dontwarn com.google.protobuf.**

# TensorFlow Lite
-keep class org.tensorflow.lite.** { *; }
-dontwarn org.tensorflow.lite.**

# MediaPipe
-keep class com.google.mediapipe.** { *; }
-dontwarn com.google.mediapipe.**
-keepclassmembers class com.google.mediapipe.** { *; }

# EdgeMind Native Engine
-keep class com.finaledgemind.final_edge_mind.LlamaVlmEngine { *; }
-keepclassmembers class com.finaledgemind.final_edge_mind.LlamaVlmEngine { *; }

# LiteRT-LM (Critical: JNI requires unobfuscated class/method names)
-keep class com.google.ai.edge.litertlm.** { *; }
-keepclassmembers class com.google.ai.edge.litertlm.** { *; }
-dontwarn com.google.ai.edge.litertlm.**
