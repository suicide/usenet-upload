# Usenet Upload Automation

A lightweight, reproducible automation tool for packaging, obfuscating, and uploading content to Usenet. Built with Nix Flakes to ensure all dependencies (Nyuu, RAR, Par2, MediaInfo) are perfectly versioned and available without system-wide installation.

## Features

- **Automated Packaging**: Archives content into uncompressed RAR volumes (`-m0`) to prepare for posting.
- **Obfuscation**: Generates random hexadecimal Release IDs for filenames and obfuscates headers using Nyuu (`-O`).
- **Protection**: Generates PAR2 recovery files automatically based on a configurable redundancy percentage.
- **Metadata**: Auto-generates `.nfo` files using MediaInfo if one doesn't exist.
- **Uploading**: Uploads to your preferred Usenet provider using Nyuu with SSL support.
- **Reproducible**: Uses Nix Flakes to provide the exact binary environment needed, regardless of host OS (Linux).

## Prerequisites

- **Nix Package Manager**: You must have Nix installed with Flakes enabled.
  - [Install Nix](https://nixos.org/download.html)
  - Enable Flakes by adding `experimental-features = nix-command flakes` to your `nix.conf`.

## Installation & Setup

1. **Clone the repository:**
   ```bash
   git clone <repository-url>
   cd usenet-upload
   ```

2. **Configure Environment:**
   Copy the example configuration files:
   ```bash
   cp .env.example .env
   cp nyuu-config.json.example nyuu-config.json
   ```

3. **Edit Configurations:**
   * Edit `.env` for script settings (groups, sizes).
   * Edit `nyuu-config.json` for your Usenet provider credentials and server details.

4. **Enter the Environment:**
   Run the following command to download dependencies and enter the shell:
   ```bash
   nix develop
   ```
   *Note: The first run may take a moment to download the `nyuu` binary and other tools.*

## Configuration

This tool uses two configuration files:
1. `.env`: Controls the packaging logic (RAR size, PAR2 percentage) and target newsgroups.
2. `nyuu-config.json`: Controls the `nyuu` uploader (credentials, connection details, posting headers).

### Script Settings (.env)

Edit `.env` to configure how the content is packaged and where it is posted.

| Variable | Description | Default / Example |
|----------|-------------|-------------------|
| `NYUU_GROUPS` | Newsgroups to post to | `alt.binaries.test` |
| `RAR_SIZE` | Size of split RAR volumes | `50M` |
| `PAR2_PERCENT` | Redundancy percentage | `10` |
| `KEEP_BUILD_DIR` | Keep artifacts after upload | `true` |

### Nyuu Credentials (nyuu-config.json)

Edit `nyuu-config.json` to set your Usenet provider details. This file follows the standard Nyuu configuration format.

Required fields typically include:
- `host`: Usenet provider hostname
- `port`: Port (usually 563 for SSL)
- `ssl`: true/false
- `user`: Your username
- `password`: Your password
- `from`: The "From" header (Name <email>)

See `nyuu-config.json.example` for a complete template.

## Usage

Once inside the `nix develop` shell and with `nyuu-config.json` configured, use the `bin/upload.sh` script to process and upload a file or directory.

```bash
./bin/upload.sh "path/to/movie.mkv"
```

### Dry Run

To test the packaging process without actually uploading, use the `--dry-run` or `-n` flag:

```bash
./bin/upload.sh --dry-run "path/to/movie.mkv"
```

This will:
- Perform all packaging steps (NFO generation, RAR archiving, PAR2 creation).
- **Skip** the actual Nyuu upload process.
- Print the exact `nyuu` command that would have been executed.
- Force `KEEP_BUILD_DIR=true` so you can inspect the generated artifacts in the `build/` directory.

### What happens next?

1. **Workspace Creation**: A temporary build directory is created in `./build/` with a random release ID.
2. **NFO Generation**: If no `.nfo` file exists alongside your input, one is generated using `mediainfo`.
3. **Archiving**: The content is split into uncompressed RAR volumes.
4. **Protection**: PAR2 files are generated for the RAR set.
5. **Uploading**: Nyuu uploads the files to the configured newsgroups using credentials from `nyuu-config.json`.
6. **Cleanup**: The resulting `.nzb` is saved to `./nzbs/`. The build directory is kept or deleted based on `KEEP_BUILD_DIR`.

## Directory Structure

```
.
├── bin/
│   └── upload.sh            # Main automation script
├── build/                   # Temporary artifacts (RARs, PAR2s) created here
├── nzbs/                    # Final NZB files are saved here
├── .env                     # Script configuration (git-ignored)
├── .env.example             # Template script configuration
├── nyuu-config.json         # Nyuu credentials (git-ignored)
├── nyuu-config.json.example # Template Nyuu configuration
├── flake.nix                # Nix flake definition (dependencies)
└── flake.lock               # Dependency lock file
```

## Troubleshooting

- **"rar: command not found"**: Ensure you ran `nix develop` to enter the environment.
- **Upload Failures**: Check your `nyuu-config.json` credentials and ensure your provider allows posting to the selected group defined in `NYUU_GROUPS`.
- **Permissions**: Ensure `bin/upload.sh` is executable (`chmod +x bin/upload.sh`). The flake shell hook attempts to do this automatically.
