# Moments Android
Independent branch feat/moments-android. Initial phase: requirements, architecture and portable Kotlin lift/drop gate. Native project added with a partial calendar/primary-note flow; no release acceptance. Read AGENTS.md, docs/PRODUCT-ARCHITECTURE.md and docs/ACCEPTANCE.md. Native build uses JDK 17, Gradle 8.13 and Android SDK 36. Run gradle :app:assembleDebug :app:lintDebug, then :app:connectedDebugAndroidTest with an emulator. No wrapper binary yet. Segmentation spike is next. Run the portable tests with Kotlin/JDK:
```sh
kotlinc core/src/main/kotlin/moments/core/LiftSession.kt core/src/test/kotlin/moments/core/LiftSessionCheck.kt -include-runtime -d /tmp/moments-lift.jar
java -jar /tmp/moments-lift.jar
```
No personal data, backend, or iOS source modified. Portable and native checkpoint CI are separate; confirm actual results for each SHA.
