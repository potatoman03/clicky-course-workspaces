#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
LAUNCH_ARGS=()

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/leanring-buddy.xcodeproj"
SCHEME="leanring-buddy"
CONFIGURATION="${CONFIGURATION:-Debug}"
APP_NAME="Clicky"
BUNDLE_ID="${CLICKY_BUNDLE_ID:-com.jon.clicky.courseworkspaces}"
DERIVED_DATA_PATH="$ROOT_DIR/build/DerivedData"
APP_BUNDLE="$DERIVED_DATA_PATH/Build/Products/$CONFIGURATION/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"
INSTALLED_APP_BUNDLE="${CLICKY_INSTALLED_APP_BUNDLE:-$HOME/Applications/Clicky Course.app}"
APP_ENTITLEMENTS="$ROOT_DIR/leanring-buddy/leanring-buddy.entitlements"
LOCAL_CODESIGN_DIR="$ROOT_DIR/build/codesign"
LOCAL_KEYCHAIN="$LOCAL_CODESIGN_DIR/ClickyLocal.keychain-db"
LOCAL_KEYCHAIN_PASSWORD_FILE="$LOCAL_CODESIGN_DIR/keychain-password"
LOCAL_P12_PASSWORD_FILE="$LOCAL_CODESIGN_DIR/p12-password"
LOCAL_CERT_NAME="${CLICKY_LOCAL_CERT_NAME:-Clicky Local Development}"
OPENSSL_BIN="${OPENSSL_BIN:-$(command -v openssl)}"
SIGNING_MODE="${CLICKY_SIGNING_MODE:-local}"

usage() {
  echo "usage: $0 [run|--debug|--logs|--telemetry|--verify|--course-folder <path>]" >&2
}

stop_running_app() {
  if ! pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    return
  fi

  pkill -TERM -x "$APP_NAME" >/dev/null 2>&1 || true
  for _ in {1..30}; do
    if ! pgrep -x "$APP_NAME" >/dev/null 2>&1; then
      return
    fi
    sleep 0.1
  done

  pkill -KILL -x "$APP_NAME" >/dev/null 2>&1 || true
}

build_app() {
  local build_overrides=(
    "PRODUCT_BUNDLE_IDENTIFIER=$BUNDLE_ID"
    "ENABLE_DEBUG_DYLIB=NO"
  )
  local signing_overrides=()

  if [[ -n "${CLICKY_WORKER_BASE_URL:-}" ]]; then
    build_overrides+=("INFOPLIST_KEY_ClickyWorkerBaseURL=$CLICKY_WORKER_BASE_URL")
  fi

  case "$SIGNING_MODE" in
    adhoc)
      # Passwordless local development signing. This lets Xcode sign the app and
      # nested frameworks correctly without requiring an Apple Developer cert.
      signing_overrides+=(
        "CODE_SIGN_IDENTITY=-"
        "CODE_SIGNING_ALLOWED=YES"
        "CODE_SIGNING_REQUIRED=YES"
      )
      ;;
    local)
      # Legacy stable-requirement signing path. This creates/uses a project
      # keychain and may prompt for a password, so it is intentionally opt-in.
      signing_overrides+=(
        "CODE_SIGN_IDENTITY=-"
        "CODE_SIGNING_ALLOWED=YES"
        "CODE_SIGNING_REQUIRED=YES"
      )
      ;;
    certificate)
      # Legacy escape hatch for unsigned builds. Prefer CLICKY_SIGNING_MODE=local.
      signing_overrides+=(
        "CODE_SIGNING_ALLOWED=NO"
        "CODE_SIGNING_REQUIRED=NO"
        "CODE_SIGN_IDENTITY="
      )
      ;;
    project)
      # Use the project's normal Xcode signing settings.
      ;;
    *)
      echo "Unknown CLICKY_SIGNING_MODE: $SIGNING_MODE (expected adhoc, local, certificate, or project)" >&2
      exit 2
      ;;
  esac

  if [[ ${#signing_overrides[@]} -gt 0 ]]; then
    xcodebuild \
      -project "$PROJECT_PATH" \
      -scheme "$SCHEME" \
      -configuration "$CONFIGURATION" \
      -derivedDataPath "$DERIVED_DATA_PATH" \
      "${build_overrides[@]}" \
      "${signing_overrides[@]}" \
      build
  else
    xcodebuild \
      -project "$PROJECT_PATH" \
      -scheme "$SCHEME" \
      -configuration "$CONFIGURATION" \
      -derivedDataPath "$DERIVED_DATA_PATH" \
      "${build_overrides[@]}" \
      build
  fi
}

read_or_create_secret() {
  local secret_file="$1"

  if [[ ! -f "$secret_file" ]]; then
    /bin/mkdir -p "$(dirname "$secret_file")"
    /usr/bin/uuidgen > "$secret_file"
    /bin/chmod 600 "$secret_file"
  fi

  /usr/bin/tr -d '\n' < "$secret_file"
}

add_local_keychain_to_search_list() {
  local current_keychains=()
  local keychain

  while IFS= read -r keychain; do
    keychain="${keychain#"${keychain%%[![:space:]]*}"}"
    keychain="${keychain#\"}"
    keychain="${keychain%\"}"
    [[ -n "$keychain" ]] && current_keychains+=("$keychain")
  done < <(/usr/bin/security list-keychains -d user)

  for keychain in "${current_keychains[@]}"; do
    if [[ "$keychain" == "$LOCAL_KEYCHAIN" ]]; then
      return
    fi
  done

  /usr/bin/security list-keychains -d user -s "$LOCAL_KEYCHAIN" "${current_keychains[@]}"
}

local_signing_identity_hash() {
  /usr/bin/security find-identity -p codesigning "$LOCAL_KEYCHAIN" \
    | /usr/bin/awk -v name="$LOCAL_CERT_NAME" 'index($0, "\"" name "\"") { print $2; exit }'
}

ensure_local_signing_identity() {
  /bin/mkdir -p "$LOCAL_CODESIGN_DIR"

  local keychain_password
  local p12_password
  keychain_password="$(read_or_create_secret "$LOCAL_KEYCHAIN_PASSWORD_FILE")"
  p12_password="$(read_or_create_secret "$LOCAL_P12_PASSWORD_FILE")"

  if [[ ! -f "$LOCAL_KEYCHAIN" ]]; then
    /usr/bin/security create-keychain -p "$keychain_password" "$LOCAL_KEYCHAIN"
  fi

  /usr/bin/security unlock-keychain -p "$keychain_password" "$LOCAL_KEYCHAIN"
  /usr/bin/security set-keychain-settings -lut 21600 "$LOCAL_KEYCHAIN"
  add_local_keychain_to_search_list

  if [[ -n "$(local_signing_identity_hash)" ]]; then
    return
  fi

  local key_file="$LOCAL_CODESIGN_DIR/clicky-local.key"
  local cert_file="$LOCAL_CODESIGN_DIR/clicky-local.crt"
  local p12_file="$LOCAL_CODESIGN_DIR/clicky-local.p12"

  "$OPENSSL_BIN" req \
    -newkey rsa:2048 \
    -nodes \
    -keyout "$key_file" \
    -x509 \
    -days 3650 \
    -out "$cert_file" \
    -subj "/CN=$LOCAL_CERT_NAME/" \
    -addext "extendedKeyUsage=codeSigning" \
    -addext "keyUsage=digitalSignature" >/dev/null 2>&1

  "$OPENSSL_BIN" pkcs12 \
    -legacy \
    -export \
    -out "$p12_file" \
    -inkey "$key_file" \
    -in "$cert_file" \
    -name "$LOCAL_CERT_NAME" \
    -passout "pass:$p12_password" >/dev/null 2>&1

  /usr/bin/security import "$p12_file" \
    -k "$LOCAL_KEYCHAIN" \
    -P "$p12_password" \
    -A \
    -T /usr/bin/codesign \
    -T /usr/bin/security

  /usr/bin/security set-key-partition-list \
    -S apple-tool:,apple:,codesign: \
    -s \
    -k "$keychain_password" \
    "$LOCAL_KEYCHAIN" >/dev/null 2>&1 || true
}

apply_worker_base_url_override() {
  if [[ -z "${CLICKY_WORKER_BASE_URL:-}" ]]; then
    return
  fi

  local built_info_plist="$APP_BUNDLE/Contents/Info.plist"
  if [[ ! -f "$built_info_plist" ]]; then
    echo "Built Info.plist not found at $built_info_plist" >&2
    exit 1
  fi

  if ! /usr/libexec/PlistBuddy -c "Set :ClickyWorkerBaseURL $CLICKY_WORKER_BASE_URL" "$built_info_plist" >/dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Add :ClickyWorkerBaseURL string $CLICKY_WORKER_BASE_URL" "$built_info_plist"
  fi
}

sign_local_app_if_needed() {
  if [[ "$SIGNING_MODE" != "local" ]]; then
    return
  fi

  if [[ ! -d "$APP_BUNDLE" ]]; then
    echo "Built app bundle not found at $APP_BUNDLE" >&2
    exit 1
  fi

  ensure_local_signing_identity
  local signing_identity
  signing_identity="$(local_signing_identity_hash)"
  if [[ -z "$signing_identity" ]]; then
    echo "Could not find local Clicky signing identity in $LOCAL_KEYCHAIN" >&2
    exit 1
  fi

  local xcode_entitlements="$DERIVED_DATA_PATH/Build/Intermediates.noindex/$SCHEME.build/$CONFIGURATION/$SCHEME.build/$APP_NAME.app.xcent"
  local entitlements_to_sign=""
  if [[ -f "$xcode_entitlements" ]]; then
    entitlements_to_sign="$xcode_entitlements"
  elif [[ -f "$APP_ENTITLEMENTS" ]]; then
    entitlements_to_sign="$APP_ENTITLEMENTS"
  fi

  # Xcode has already signed nested package frameworks with "Sign to Run
  # Locally". Sign only the outer app with the stable local identity so macOS
  # Privacy/TCC sees one durable requirement across rebuilds.
  if [[ -n "$entitlements_to_sign" ]]; then
    /usr/bin/codesign --force --sign "$signing_identity" --keychain "$LOCAL_KEYCHAIN" --entitlements "$entitlements_to_sign" --timestamp=none --generate-entitlement-der "$APP_BUNDLE"
  else
    /usr/bin/codesign --force --sign "$signing_identity" --keychain "$LOCAL_KEYCHAIN" --timestamp=none --generate-entitlement-der "$APP_BUNDLE"
  fi
}

install_app_for_tcc() {
  if [[ ! -d "$APP_BUNDLE" ]]; then
    echo "Built app bundle not found at $APP_BUNDLE" >&2
    exit 1
  fi

  /bin/mkdir -p "$(dirname "$INSTALLED_APP_BUNDLE")"
  /bin/rm -rf "$INSTALLED_APP_BUNDLE"
  /usr/bin/ditto "$APP_BUNDLE" "$INSTALLED_APP_BUNDLE"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$INSTALLED_APP_BUNDLE" >/dev/null 2>&1 || true
}

open_app() {
  if [[ ${#LAUNCH_ARGS[@]} -gt 0 ]]; then
    /usr/bin/open -n "$INSTALLED_APP_BUNDLE" --args "${LAUNCH_ARGS[@]}"
  else
    /usr/bin/open -n "$INSTALLED_APP_BUNDLE"
  fi
}

if [[ "$MODE" == "--course-folder" || "$MODE" == "course-folder" ]]; then
  if [[ $# -lt 2 ]]; then
    usage
    exit 2
  fi
  COURSE_FOLDER_PATH="$2"
  if [[ ! -d "$COURSE_FOLDER_PATH" ]]; then
    echo "Course folder not found: $COURSE_FOLDER_PATH" >&2
    exit 2
  fi
  COURSE_FOLDER_PATH="$(cd "$COURSE_FOLDER_PATH" && pwd)"
  LAUNCH_ARGS=(--course-folder "$COURSE_FOLDER_PATH")
  MODE="run"
fi

stop_running_app
build_app
apply_worker_base_url_override
sign_local_app_if_needed
install_app_for_tcc

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    if [[ ! -x "$APP_BINARY" ]]; then
      echo "Built app binary not found at $APP_BINARY" >&2
      exit 1
    fi
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 2
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    usage
    exit 2
    ;;
esac
