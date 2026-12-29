#!/usr/bin/env bash
set -euo pipefail
: "${RUNNER_TEMP:?}" "${ANDROID_HOME:?}" "${GITHUB_ENV:?}" "${GITHUB_PATH:?}"
[[ ${GITHUB_ACTIONS:-} == true ]]
cd "$RUNNER_TEMP"
fetch() {
  curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 "$1" -o "$2"
  printf '%s  %s\n' "$3" "$2" | sha256sum --check -
}
fetch 'https://cdn.azul.com/zulu/bin/zulu21.54.201-ca-jdk21.0.13.1-linux_x64.tar.gz' jdk.tgz \
  510696f7da795e08b48432268173b060a49a6a3b05430690e776b5f3ddecac5e
mkdir pili-java pili-pub pili-gradle
tar -xzf jdk.tgz -C pili-java --strip-components=1
export JAVA_HOME="$RUNNER_TEMP/pili-java"
export PATH="$JAVA_HOME/bin:$PATH"
java -version
sdkmanager="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -f "$sdkmanager" || ! -x "$sdkmanager" ]]; then
  sdkmanager=$(command -v sdkmanager || true)
  if [[ ! -f "$sdkmanager" || ! -x "$sdkmanager" ]]; then
    echo '::error::No executable sdkmanager in ANDROID_HOME/cmdline-tools/latest/bin or PATH' >&2
    exit 1
  fi
fi
"$sdkmanager" --sdk_root="$ANDROID_HOME" 'platforms;android-37.2' 'build-tools;37.0.0' 'ndk;30.0.16248370'
test -f "$ANDROID_HOME/platforms/android-37.2/android.jar"
test -f "$ANDROID_HOME/ndk/30.0.16248370/source.properties"
for tool in apksigner aapt2 zipalign; do
  test -x "$ANDROID_HOME/build-tools/37.0.0/$tool"
done
fetch https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.4-stable.tar.xz flutter.tar.xz \
  42e2c5ae1fb14b1653570b17d5f7b30d11cc3fb412d03e695ef8150bb8abf468
tar -xJf flutter.tar.xz
[[ $(git -C flutter rev-parse HEAD) == fd84ba6db81a704a5cc59ea539c3ecc244c930b3 ]]
[[ -z $(git -C flutter status --porcelain --untracked-files=no) ]]
printf '%s\n' "$JAVA_HOME/bin" "$RUNNER_TEMP/flutter/bin" >> "$GITHUB_PATH"
printf '%s\n' "JAVA_HOME=$JAVA_HOME" "FLUTTER_ROOT=$RUNNER_TEMP/flutter" \
  "PUB_CACHE=$RUNNER_TEMP/pili-pub" "GRADLE_USER_HOME=$RUNNER_TEMP/pili-gradle" >> "$GITHUB_ENV"
