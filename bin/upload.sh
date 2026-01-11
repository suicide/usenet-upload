#!/usr/bin/env bash
set -e

# -----------------------------------------------------------------------------
# Usenet Uploader Automation
# -----------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

# Helper function to load .env securely and correctly
load_env() {
  local file="${1:-.env}"
  if [[ ! -f "$file" ]]; then
    return 1
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    # Skip comments, empty lines, or lines without =
    [[ "$line" =~ ^\s*# || -z "$line" || ! "$line" =~ = ]] && continue

    # Strip inline comments (only if preceded by space ' #')
    local clean_line="${line%% #*}"

    # Trim leading whitespace to avoid export errors
    clean_line="${clean_line#"${clean_line%%[![:space:]]*}"}"

    if [[ -n "$clean_line" ]]; then
        export "$clean_line"
    fi
  done < "$file"
}

# 1. Load Configuration
if [ -f "$ROOT_DIR/.env" ]; then
    load_env "$ROOT_DIR/.env"
else
    echo "Warning: .env file not found in $ROOT_DIR. Using defaults/env vars."
fi

# 2. Check for Nyuu Config
NYUU_CONFIG_FILE="$ROOT_DIR/nyuu-config.json"
if [ ! -f "$NYUU_CONFIG_FILE" ]; then
    echo "Error: nyuu-config.json not found in $ROOT_DIR"
    echo "Please copy nyuu-config.json.example to nyuu-config.json and configure your credentials."
    exit 1
fi

# 3. Argument Parsing & Validation
INPUT_PATH=""
DRY_RUN="${DRY_RUN:-false}"

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --dry-run|-n)
            DRY_RUN="true"
            shift # past argument
            ;;
        *)
            if [ -z "$INPUT_PATH" ]; then
                INPUT_PATH="$1"
            else
                echo "Error: Unknown argument '$1'"
                echo "Usage: $0 [--dry-run|-n] <path_to_file_or_directory>"
                exit 1
            fi
            shift # past argument
            ;;
    esac
done

if [ -z "$INPUT_PATH" ]; then
    echo "Usage: $0 [--dry-run|-n] <path_to_file_or_directory>"
    exit 1
fi

if [ ! -e "$INPUT_PATH" ]; then
    echo "Error: Input path '$INPUT_PATH' does not exist."
    exit 1
fi

if [ "$DRY_RUN" = "true" ]; then
    echo "!!! DRY RUN MODE ACTIVE !!!"
    echo "No files will be uploaded. Build artifacts will be preserved."
    KEEP_BUILD_DIR="true"
fi

# Set Defaults if missing
RAR_SIZE="${RAR_SIZE:-50M}"
PAR2_PERCENT="${PAR2_PERCENT:-10}"
KEEP_BUILD_DIR="${KEEP_BUILD_DIR:-true}"
NYUU_GROUPS="${NYUU_GROUPS:-alt.binaries.test}"

# 4. Setup Workspace
# Generate Random ID (8 bytes hex)
RANDOM_ID=$(openssl rand -hex 4) # 4 bytes = 8 hex chars
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BUILD_DIR="$ROOT_DIR/build/${TIMESTAMP}_${RANDOM_ID}"
NZB_DIR="$ROOT_DIR/nzbs"

echo "Initializing Upload Process..."
echo "  Input: $INPUT_PATH"
echo "  ID:    $RANDOM_ID"
echo "  Build: $BUILD_DIR"

mkdir -p "$BUILD_DIR"
mkdir -p "$NZB_DIR"

# 5. Prepare Metadata (NFO)
echo "Preparing Metadata..."
NFO_TARGET="$BUILD_DIR/$RANDOM_ID.nfo"
INPUT_DIR="$(dirname "$INPUT_PATH")"
INPUT_NAME="$(basename "$INPUT_PATH")"
# Try to find an existing NFO with the same name (ignoring case logic for simplicity first, strict match)
EXISTING_NFO="${INPUT_PATH%.*}.nfo"

if [ -f "$EXISTING_NFO" ]; then
    echo "  Found existing NFO: $EXISTING_NFO"
    cp "$EXISTING_NFO" "$NFO_TARGET"
else
    echo "  Generating NFO using MediaInfo..."
    # Switch to input directory so MediaInfo sees only the filename/relative path, not full absolute path
    pushd "$INPUT_DIR" > /dev/null
    mediainfo "$INPUT_NAME" > "$NFO_TARGET"
    popd > /dev/null
fi

# 6. Archive (RAR)
# We don't move the original file. We use RAR to archive it into the build dir.
# -m0: Store (no compression)
# -v: Volume size
# -ep1: Exclude base dir from names
# -o+: Overwrite existing (shouldn't happen in new build dir)
echo "Archiving (RAR)..."
# We need to change directory to the input's parent to avoid storing full absolute paths
# or complex relative paths inside the RAR.
pushd "$INPUT_DIR" > /dev/null
    # If it's a file, just rar the file. If directory, rar the directory content.
    # RAR syntax: rar a [switches] [archive] [files]
    rar a -m0 -v"$RAR_SIZE" -ep1 "$BUILD_DIR/$RANDOM_ID.rar" "$INPUT_NAME"
popd > /dev/null

# 7. Protection (PAR2)
echo "Generating Recovery Files (PAR2)..."
pushd "$BUILD_DIR" > /dev/null
    # par2 c -r[redundancy] [par2_file] [input_files]
    # We include the RAR volumes and the NFO in the recovery set
    par2 c -r"$PAR2_PERCENT" "$RANDOM_ID.par2" "$RANDOM_ID".rar* "$RANDOM_ID.nfo"
popd > /dev/null

# 8. Upload (Nyuu)
echo "Uploading via Nyuu..."
NYUU_CMD="nyuu"

# Build arguments
# Start with config file
NYUU_ARGS=(
    "--config" "$NYUU_CONFIG_FILE"
)

# Append dynamic overrides
NYUU_ARGS+=(
    "--groups" "$NYUU_GROUPS"
    "--out" "$NZB_DIR/$RANDOM_ID.nzb"
)

# Obfuscation (Subject and Filenames in headers)
# -O enables obfuscation
NYUU_ARGS+=("-O")

# Since we want to upload all related files in the directory
# We can pass the glob to nyuu
# Note: Nyuu handles globs well.
NYUU_UPLOAD_TARGET="$BUILD_DIR/$RANDOM_ID."*

echo "  Config File:   $NYUU_CONFIG_FILE"
echo "  Target Groups: $NYUU_GROUPS"
echo "  NZB Output:    $NZB_DIR/$RANDOM_ID.nzb"

# Execution
if [ "$DRY_RUN" = "true" ]; then
    echo "---------------------------------------------------------"
    echo "[DRY RUN] Skipping actual upload."
    echo "[DRY RUN] Command that would be executed:"
    echo "  $NYUU_CMD ${NYUU_ARGS[@]} $NYUU_UPLOAD_TARGET"
    echo ""
    echo "[DRY RUN] Config file content ($NYUU_CONFIG_FILE):"
    # Mask password for display
    jq '.password = "***"' "$NYUU_CONFIG_FILE"
    echo ""
    echo "[DRY RUN] Build artifacts are available at:"
    echo "  $BUILD_DIR"
    echo "---------------------------------------------------------"
    exit 0
else
    # We use the expanded glob in the command execution
    $NYUU_CMD "${NYUU_ARGS[@]}" $NYUU_UPLOAD_TARGET
fi

EXIT_CODE=$?

if [ $EXIT_CODE -eq 0 ]; then
    echo "Upload Complete Successfully!"
    echo "NZB saved to: $NZB_DIR/$RANDOM_ID.nzb"
    
    if [ "$KEEP_BUILD_DIR" = "false" ]; then
        echo "Cleaning up build directory..."
        rm -rf "$BUILD_DIR"
    else
        echo "Build directory retained: $BUILD_DIR"
    fi
else
    echo "Upload Failed! (Exit Code: $EXIT_CODE)"
    exit $EXIT_CODE
fi
