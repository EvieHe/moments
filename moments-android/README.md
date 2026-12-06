# Moments Android
Independent branch feat/moments-android. Initial phase: requirements, architecture and portable Kotlin lift/drop gate. Not an installable app yet. Read AGENTS.md, docs/PRODUCT-ARCHITECTURE.md and docs/ACCEPTANCE.md. Native Gradle project and model spike are next. Run the portable tests with Kotlin/JDK:
```sh
kotlinc core/src/main/kotlin/moments/core/LiftSession.kt core/src/test/kotlin/moments/core/LiftSessionCheck.kt -include-runtime -d /tmp/moments-lift.jar
java -jar /tmp/moments-lift.jar
```
No personal data, backend, or iOS source modified. CI for this branch is portable only, not Android build or acceptance.
