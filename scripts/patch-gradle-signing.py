from pathlib import Path
p = Path("android/app/build.gradle.kts")
if not p.exists():
    raise SystemExit("Android Gradle Kotlin file was not generated")
s = p.read_text()
if 'create("release")' not in s:
    prefix = "import java.util.Properties\n\nval keystoreProperties = Properties()\nval keystorePropertiesFile = rootProject.file(\"key.properties\")\nif (keystorePropertiesFile.exists()) { keystoreProperties.load(keystorePropertiesFile.inputStream()) }\n\n"
    s = prefix + s
    marker = "    buildTypes {"
    signing = "    signingConfigs {\n        create(\"release\") {\n            keyAlias = keystoreProperties[\"keyAlias\"] as String\n            keyPassword = keystoreProperties[\"keyPassword\"] as String\n            storeFile = file(keystoreProperties[\"storeFile\"] as String)\n            storePassword = keystoreProperties[\"storePassword\"] as String\n        }\n    }\n\n"
    if marker not in s:
        raise SystemExit("Could not find buildTypes in Gradle file")
    s = s.replace(marker, signing + marker, 1)
    s = s.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")', 1)
    p.write_text(s)
