#!/usr/bin/env bash
set -euo pipefail
: "${KEYSTORE_BASE64:?Missing GitHub secret KEYSTORE_BASE64}"
: "${KEYSTORE_PASSWORD:?Missing GitHub secret KEYSTORE_PASSWORD}"
: "${KEY_ALIAS:?Missing GitHub secret KEY_ALIAS}"
: "${KEY_PASSWORD:?Missing GitHub secret KEY_PASSWORD}"
mkdir -p android/app
printf '%s' "$KEYSTORE_BASE64" | base64 --decode > android/app/upload-keystore.jks
cat > android/key.properties <<EOF
storePassword=$KEYSTORE_PASSWORD
keyPassword=$KEY_PASSWORD
keyAlias=$KEY_ALIAS
storeFile=app/upload-keystore.jks
EOF
python3 scripts/patch-gradle-signing.py
