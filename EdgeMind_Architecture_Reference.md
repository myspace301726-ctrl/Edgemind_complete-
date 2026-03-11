# EdgeMind — Architecture & Feature Reference
### Offline-First Agentic RAG Assistant for Android
**Version**: 1.0.0 | **Last Updated**: February 27, 2026

---

## 1. Executive Summary

EdgeMind is a **privacy-first, offline-capable AI assistant** for Android that runs a full Large Language Model (LLM) directly on the user's device. Unlike cloud-based assistants, **no user data ever leaves the phone**. The app features a Triple-Mode Intelligence architecture (Chat, Search, RAG) powered by Google's LiteRT inference engine and a ReAct-based agentic tool system that allows the AI to autonomously perform actions on the device.

---

## 2. User Journeys

### Journey 1: Private Chat (Offline)
> **Persona**: A user who wants a conversational AI that works without internet.

| Step | Action |
|------|--------|
| 1 | User opens the app and types a message (e.g., "Explain quantum computing") |
| 2 | The on-device Gemma 3n LLM processes the prompt using the phone's GPU/NPU |
| 3 | Tokens stream into the chat UI in real-time |
| 4 | **No network call is made.** The entire interaction is local and private |

### Journey 2: Document Q&A (RAG Mode)
> **Persona**: A professional who has uploaded contracts, manuals, or research papers.

| Step | Action |
|------|--------|
| 1 | User attaches a PDF, DOCX, TXT, or XLSX file via the attachment button |
| 2 | The **Document Indexer** extracts text, splits it into semantic chunks, and generates vector embeddings using the **MediaPipe Embedding Engine** |
| 3 | Embeddings are stored in the local **VectorStore** (on-device database) |
| 4 | User asks a question (e.g., "What are the termination clauses?") |
| 5 | The system performs **Hybrid RRF Retrieval** (dense vector search + sparse keyword search) to find the most relevant chunks |
| 6 | Retrieved context is injected into the LLM prompt |
| 7 | The AI generates a grounded, cited answer from the user's own documents |

### Journey 3: Web-Augmented Search
> **Persona**: A user who needs real-time information (weather, news, facts).

| Step | Action |
|------|--------|
| 1 | User asks a question requiring live data (e.g., "What's the latest news on AI?") |
| 2 | The AI's **ReAct Agent** decides it needs external information |
| 3 | The **OnlineSearchHandler** queries DuckDuckGo (privacy-respecting) |
| 4 | Search results are fed back into the LLM as context |
| 5 | The AI synthesizes a coherent answer from the search results |

### Journey 4: Voice Assistant (Hands-Free)
> **Persona**: A user who is driving or multitasking.

| Step | Action |
|------|--------|
| 1 | User taps the microphone button and speaks |
| 2 | **Offline Speech-to-Text (STT)** transcribes the audio locally |
| 3 | The AI processes the query and generates a response |
| 4 | **Offline Text-to-Speech (TTS)** reads the answer aloud |
| 5 | If the AI decides to take an action (e.g., "Open WhatsApp"), it does so automatically |

### Journey 5: Agentic Device Control
> **Persona**: A power user who wants their AI to take actions.

| Step | Action |
|------|--------|
| 1 | User says: "Set an alarm for 7 AM, then send an SMS to Mom saying I'll be late" |
| 2 | The **ReAct Agent Loop** parses this into two tool calls |
| 3 | `AlarmTool` sets the alarm via Android AlarmManager |
| 4 | `SmsTool` sends the SMS via Android SmsManager |
| 5 | The AI confirms both actions to the user |

---

## 3. System Architecture

### 3.1 High-Level Architecture Diagram

```mermaid
graph TD
    classDef flutter fill:#42A5F5,stroke:#fff,stroke-width:2px,color:#fff;
    classDef android fill:#3DDC84,stroke:#fff,stroke-width:2px,color:#000;
    classDef ai fill:#FF9800,stroke:#fff,stroke-width:2px,color:#fff;
    classDef storage fill:#9E9E9E,stroke:#fff,stroke-width:2px,color:#fff;
    classDef tools fill:#9C27B0,stroke:#fff,stroke-width:2px,color:#fff;

    subgraph UI_Layer ["Flutter (Dart) — UI & Orchestration"]
        App[EdgeMind Flutter App]
        ChatUI[Chat Interface]
        ImageProc[Image Processor]
        FileProc[File Processor]
        VoiceSvc[Voice Service STT/TTS]
        ChatUI --> App
        ImageProc --> App
        FileProc --> App
        VoiceSvc --> App
    end

    PlatformChannel{{"MethodChannel + EventChannel"}}
    App <--> PlatformChannel

    subgraph Native_Layer ["Android Native (Kotlin)"]
        
        subgraph RAG_Pipeline ["RAG & Storage System"]
            DocIndexer["DocumentIndexer"]
            DocSync["DocumentSyncEngine<br/>(Background Folder Watcher)"]
            SemanticChunker["SemanticChunker<br/>(Intelligent Text Splitting)"]
            DocRegistry["DocumentRegistry<br/>(SQLite: Hash & Metadata)"]
            VectorDB["VectorStore<br/>(Hybrid Dense + Sparse)"]
            DocIndexer --> SemanticChunker
            DocIndexer --> DocRegistry
            SemanticChunker --> VectorDB
            DocSync --> DocIndexer
        end
        
        subgraph AI_Core ["AI Engines"]
            LiteRTEngine["LiteRT LLM Engine<br/>(Gemma 3n E4B, GPU Accelerated)"]
            EmbedEngine["MediaPipe Embedding Engine<br/>(MiniLM-L6 384D)"]
        end

        subgraph Tool_Registry ["ReAct Agent Tool Registry"]
            ToolHub["ToolRegistry<br/>(JSON Parser & Router)"]
            SysTools["AlarmTool · CalendarTool · ContactsTool"]
            MsgTools["SmsTool · EmailTool · WhatsAppTool"]
            SearchDoc["SearchDocumentsTool"]
            ToolHub --> SysTools
            ToolHub --> MsgTools
            ToolHub --> SearchDoc
        end

        subgraph Peripheral ["Peripheral Engines"]
            STT["OfflineSttEngine"]
            TTS["OfflineTtsEngine"]
            WebSearch["OnlineSearchHandler<br/>(DuckDuckGo)"]
            NetGuard["NetworkGuard<br/>(Connectivity Check)"]
        end
    end

    PlatformChannel <--> RAG_Pipeline
    PlatformChannel <--> AI_Core
    PlatformChannel <--> Tool_Registry
    PlatformChannel <--> Peripheral

    EmbedEngine --> VectorDB
    ToolHub <--> LiteRTEngine
    LiteRTEngine -->|"Generates JSON"| ToolHub
    VectorDB -.->|"Context"| LiteRTEngine
    SearchDoc --> VectorDB

    class UI_Layer,App,ChatUI,ImageProc,FileProc,VoiceSvc flutter;
    class Native_Layer,DocIndexer,DocSync,SemanticChunker android;
    class DocRegistry,VectorDB storage;
    class AI_Core,LiteRTEngine,EmbedEngine ai;
    class Tool_Registry,ToolHub,SysTools,MsgTools,SearchDoc tools;
```

### 3.2 Layer Breakdown

| Layer | Language | Responsibility |
|-------|----------|----------------|
| **UI Layer** | Dart (Flutter) | Chat interface, file/image pickers, settings, auth screens, history |
| **Platform Bridge** | Flutter MethodChannel + EventChannel | Bidirectional communication between Dart UI and Kotlin native code |
| **AI Core** | Kotlin + MediaPipe SDK | LLM inference (LiteRT), text embeddings (MiniLM), ReAct agent loop |
| **RAG Pipeline** | Kotlin + SQLite | Document indexing, semantic chunking, hybrid vector search |
| **Tool Registry** | Kotlin | 7 agentic tools for device control (alarms, SMS, email, etc.) |
| **Peripheral Engines** | Kotlin + Android SDK | Offline STT, TTS, web search, network guard |

---

## 4. Libraries & Dependencies

### 4.1 Android Native (Kotlin) Dependencies

| Library | Version | Purpose |
|---------|---------|---------|
| `com.google.mediapipe:tasks-genai` | 0.10.32 | **Core LLM inference engine** — runs Gemma 3n E4B on-device via GPU/NNAPI |
| `com.google.mediapipe:tasks-text` | 0.10.32 | **Text embedding** — generates 384-dimensional MiniLM vectors for RAG |
| `com.google.mediapipe:tasks-vision` | 0.10.32 | **Vision encoding** — image feature extraction for multimodal inputs |
| `org.tensorflow:tensorflow-lite` | 2.16.1 | TFLite runtime (internal dependency for MediaPipe) |
| `org.tensorflow:tensorflow-lite-gpu` | 2.16.1 | GPU delegate for hardware-accelerated inference |
| `com.squareup.okhttp3:okhttp` | 4.12.0 | HTTP client for web search (guarded by `NetworkGuard`) |
| `com.tom-roush:pdfbox-android` | 2.0.27.0 | PDF text extraction for document indexing |
| `org.apache.poi:poi-ooxml` | 5.2.5 | DOCX/XLSX parsing for Office document indexing |
| `androidx.multidex:multidex` | 2.0.1 | Multidex support for large APK method counts |
| `kotlinx-coroutines-android` | 1.7.3 | Structured concurrency for async AI operations |

### 4.2 Flutter (Dart) Dependencies

| Library | Version | Purpose |
|---------|---------|---------|
| `flutter_animate` | 4.5.0 | Smooth UI animations and micro-interactions |
| `google_fonts` | 6.1.0 | Premium typography (Inter, Roboto, etc.) |
| `shared_preferences` | 2.2.2 | Lightweight key-value storage for app settings |
| `path_provider` | 2.1.1 | Access to device file system paths |
| `sqflite` | 2.3.3 | SQLite database for chat history and document registry |
| `flutter_secure_storage` | 9.2.2 | Encrypted storage for PIN/authentication data |
| `crypto` | 3.0.3 | SHA-256 hashing for document deduplication |
| `http` | 1.6.0 | HTTP client for model downloading |
| `speech_to_text` | 7.0.0 | Offline speech recognition integration |
| `flutter_tts` | 3.8.5 | Offline text-to-speech synthesis |
| `file_picker` | 8.0.0 | Native file picker for document import |
| `image_picker` | 1.1.2 | Camera/gallery image selection |
| `syncfusion_flutter_pdf` | 24.1.41 | Advanced PDF rendering and parsing |
| `permission_handler` | 11.3.1 | Runtime permission management |

---

## 5. Optimizations

### 5.1 Inference Optimizations

| Optimization | Description |
|-------------|-------------|
| **INT4 Quantization** | The Gemma 3n E4B model is quantized to 4-bit integers, reducing memory from ~16GB to ~4.9GB while maintaining >95% quality |
| **GPU/NNAPI Delegation** | LiteRT automatically delegates compute to the device's GPU or Neural Processing Unit (NPU) via Vulkan/NNAPI, achieving 2-5x speedup over CPU-only inference |
| **arm64-v8a Only** | The APK targets only 64-bit ARM architecture, eliminating unnecessary 32-bit binaries and reducing APK size |
| **ProGuard + R8 Minification** | Release builds use aggressive code shrinking and obfuscation, reducing final APK size and improving load times |

### 5.2 RAG Pipeline Optimizations

| Optimization | Description |
|-------------|-------------|
| **Semantic Chunking** | Documents are split by semantic boundaries (paragraphs, sections) instead of fixed character counts, preserving meaning across chunk boundaries |
| **Hybrid RRF Retrieval** | Combines dense vector similarity search with sparse keyword (BM25-style) matching using Reciprocal Rank Fusion — much more accurate than either method alone |
| **Document Deduplication** | SHA-256 hash-based `DocumentRegistry` prevents re-indexing identical files, saving compute and battery |
| **Session-Scoped Vectors** | Each chat session has isolated document context via `targetSessionId`, preventing cross-session data leakage |
| **Background Sync Engine** | `DocumentSyncEngine` watches for file changes in the background and only reprocesses modified documents |

### 5.3 Memory & Battery Optimizations

| Optimization | Description |
|-------------|-------------|
| **Lazy Initialization** | All heavy engines (`LiteRTEngine`, `EmbeddingEngine`, `VectorStore`, `TTS`) use Kotlin `by lazy` delegates — only loaded when first accessed |
| **Coroutine-Based Concurrency** | All AI operations run on `Dispatchers.Default` via Kotlin Coroutines, preventing UI thread blocking without the overhead of manual thread management |
| **Streaming Token Delivery** | Responses are streamed token-by-token via `EventChannel`, so the user sees output immediately instead of waiting for full generation |
| **ReAct Step Limit** | The agent loop is capped at 5 reasoning steps (`MAX_REACT_STEPS = 5`) to prevent infinite tool-call loops that would drain battery |
| **NetworkGuard** | All network operations are gated by a connectivity check to prevent hanging requests on airplane mode |

### 5.4 Security Optimizations

| Optimization | Description |
|-------------|-------------|
| **Encrypted Auth Storage** | User PINs and credentials stored via `flutter_secure_storage` (Android Keystore-backed AES encryption) |
| **No Cloud Telemetry** | Zero analytics, crash reporting, or usage tracking — fully offline by default |
| **Document Type Filtering** | Only `PDF`, `TXT`, `DOC`, `DOCX`, `XLS`, `XLSX` files are accepted for indexing, preventing malicious file injection |
| **Privacy-Respecting Search** | Web search uses DuckDuckGo instead of Google, minimizing user tracking |

---

## 6. Native Module Inventory

### 6.1 Core Kotlin Modules (15 files)

| Module | File | Purpose |
|--------|------|---------|
| **Entry Point** | `MainActivity.kt` | Flutter ↔ Android bridge, routes all MethodChannel calls |
| **Pipeline Orchestrator** | `AiPipelineHandler.kt` | Lazy-initializes all engines, coordinates AI pipeline |
| **LLM Engine** | `LiteRTEngine.kt` | Gemma 3n inference + ReAct agent loop (5-step max) |
| **Embedding Engine** | `EmbeddingEngine.kt` | MediaPipe MiniLM-L6 text embeddings (384-dim vectors) |
| **Vector Store** | `VectorStore.kt` | Hybrid dense + sparse search with RRF ranking |
| **Document Indexer** | `DocumentIndexer.kt` | Orchestrates text extraction → chunking → embedding → storage |
| **Semantic Chunker** | `SemanticChunker.kt` | Intelligent document splitting by semantic boundaries |
| **Document Registry** | `DocumentRegistry.kt` | SQLite-backed hash registry for deduplication |
| **Document Sync** | `DocumentSyncEngine.kt` | Background file watcher for incremental re-indexing |
| **Vision Encoder** | `MediaPipeVisionEncoder.kt` | Image feature extraction for multimodal inputs |
| **Search Handler** | `OnlineSearchHandler.kt` | DuckDuckGo web search integration |
| **Network Guard** | `NetworkGuard.kt` | Connectivity gating for all network operations |
| **STT Engine** | `OfflineSttEngine.kt` | Offline speech-to-text using Android SpeechRecognizer |
| **TTS Engine** | `OfflineTtsEngine.kt` | Offline text-to-speech using Android TextToSpeech |
| **App Control** | `AppControlHandler.kt` | Fuzzy app launcher (by name or package) |

### 6.2 Agent Tools (9 files)

| Tool | File | Capability |
|------|------|-----------|
| **Base Interface** | `AgentTool.kt` | Abstract interface for all tools (`name`, `description`, `execute`) |
| **Tool Router** | `ToolRegistry.kt` | Parses LLM JSON output, routes to correct tool, returns observation |
| **Alarm** | `AlarmTool.kt` | Set device alarms via AlarmManager |
| **Calendar** | `CalendarTool.kt` | Create calendar events via CalendarProvider |
| **Contacts** | `ContactsTool.kt` | Search/read contacts via ContactsContract |
| **SMS** | `SmsTool.kt` | Send text messages via SmsManager |
| **Email** | `EmailTool.kt` | Compose emails via Intent |
| **WhatsApp** | `WhatsAppTool.kt` | Send WhatsApp messages via Intent |
| **Document Search** | `SearchDocumentsTool.kt` | RAG retrieval from VectorStore during agent reasoning |

---

## 7. Technology Stack Summary

```mermaid
pie title Technology Distribution
    "Flutter/Dart (UI)" : 30
    "Kotlin (Native AI)" : 40
    "MediaPipe/LiteRT (ML)" : 20
    "SQLite/Storage" : 10
```

| Category | Technology |
|----------|-----------|
| **Frontend** | Flutter 3.x (Dart) |
| **Native Backend** | Kotlin (JVM 17) |
| **AI Inference** | Google MediaPipe LiteRT (GenAI 0.10.32) |
| **Default Model** | Gemma 3n E4B IT (INT4, 4.9GB) |
| **Embeddings** | MediaPipe MiniLM-L6 (384-dimensional) |
| **Vector Search** | Custom Hybrid RRF (Dense + Sparse) |
| **Document DB** | SQLite via sqflite |
| **Build Target** | Android API 26+ (arm64-v8a only) |
| **Minimum OS** | Android 8.0 (Oreo) |
