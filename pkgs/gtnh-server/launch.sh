set -euo pipefail
mkdir -p -- "$DATA_DIR"
cd -- "$DATA_DIR"
exec 9>.gtnh.lock
flock -n 9 || { echo "GTNH data directory already in use: $PWD" >&2; exit 1; }
python3 "$GTNH_PREPARE"
if [[ -n "${GTNH_CONFIGURE:-}" ]]; then "$GTNH_CONFIGURE"; fi

# Accept the previous standalone wrapper's JVM_FLAGS as a fallback.
read -ra jvm_opts <<< "${JVM_OPTS:-${JVM_FLAGS:-}}"
if [[ "$FORGE_JAR" == lwjgl3ify-forgePatches.jar ]]; then
  jvm_opts+=(@java9args.txt)
else
  jvm_opts+=(-XX:+UseStringDeduplication -XX:+UseCompressedOops -XX:+UseCodeCacheFlushing)
fi
exec "$JAVA_BIN" "${jvm_opts[@]}" -Dfml.readTimeout=180 -jar "$FORGE_JAR" nogui "$@"
