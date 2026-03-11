plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.finaledgemind.final_edge_mind"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    defaultConfig {
        applicationId = "com.finaledgemind.final_edge_mind"
        minSdk = 26          // MediaPipe LlmInference requires API 26+
        targetSdk = 34
        versionCode = 1
        versionName = "1.0.0"
        multiDexEnabled = true

        ndk {
            abiFilters.clear()
            abiFilters.add("arm64-v8a")
        }

    }



    buildTypes {
        release {
            isMinifyEnabled = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    packaging {
        resources {
            excludes += setOf(
                "META-INF/DEPENDENCIES",
                "META-INF/LICENSE",
                "META-INF/NOTICE"
            )
        }
    }
}

dependencies {
    // ── MediaPipe AI Stack (Official Gemma Runtime) ────────────────────
    // ── Llama.cpp AI Stack (Optimized GGUF Runtime for S25 Ultra) ──────
    // Native bridge used via JNI
    
    // ── MediaPipe Vision & Text (Keep for Image Encoding & Embeddings) ───────
    implementation("com.google.mediapipe:tasks-vision:0.10.32")
    implementation("com.google.mediapipe:tasks-text:0.10.32")
    
    // ── LiteRT-LM (Official runtime for .litertlm models — same as Google AI Edge Gallery) ──────
    implementation("com.google.ai.edge.litertlm:litertlm-android:0.9.0-alpha05")

    // ── TFLite Core (Internal use by MediaPipe) ─────────────────────────
    implementation("org.tensorflow:tensorflow-lite:2.16.1")
    implementation("org.tensorflow:tensorflow-lite-gpu:2.16.1")

    // ── Networking (guarded by NetworkGuard) ────────────────────────────
    implementation("com.squareup.okhttp3:okhttp:4.12.0")

    // ── Multidex ────────────────────────────────────────────────────────
    implementation("androidx.multidex:multidex:2.0.1")

    // ── Document parsing (enabled for full RAG support) ─────────────
    implementation("com.tom-roush:pdfbox-android:2.0.27.0")
    implementation("org.apache.poi:poi-ooxml:5.2.5") {
        exclude(group = "stax", module = "stax-api")
    }
    
    // ── Offline OCR (ML Kit) ────────────────────────────────────────────
    implementation("com.google.mlkit:text-recognition:16.0.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.7.3")

    // ── Offline OCR High-Fidelity (Tesseract for RAG Table Parsing) ─────
    implementation("com.github.adaptech-cz.Tesseract4Android:tesseract4android:4.9.0")

    // ── Core Android ────────────────────────────────────────────────────
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.7.3")
}
