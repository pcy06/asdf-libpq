# asdf-libpq

An [asdf](https://asdf-vm.com/) plugin that installs PostgreSQL client tools
and `libpq` from official PostgreSQL source releases.

This plugin is intentionally client-only. It installs `psql`, `pg_dump`,
`pg_restore`, `pg_dumpall`, `createdb`, `dropdb`, `createuser`, `dropuser`,
`clusterdb`, `vacuumdb`, `reindexdb`, `pg_isready`, `pg_config`, `libpq`, and
the libpq headers. It does not install `postgres`, `pg_ctl`, `initdb`, or create
a data directory.

## Requirements

Required on macOS and Linux:

- `bash`
- `curl` or `wget`
- `tar`
- `make`
- C compiler (`cc`, `clang`, or `gcc`)
- Perl

Recommended:

- OpenSSL development files for TLS connections
- readline development files for interactive `psql` line editing
- zlib development files for compressed dump/restore support

macOS with Homebrew:

```sh
brew install openssl@3 readline
```

Debian/Ubuntu:

```sh
sudo apt-get update
sudo apt-get install -y build-essential curl ca-certificates perl libssl-dev libreadline-dev zlib1g-dev
```

Fedora/RHEL:

```sh
sudo dnf install -y gcc make curl perl openssl-devel readline-devel zlib-devel
```

## Install

```sh
asdf plugin add libpq https://github.com/YOUR_GITHUB_USERNAME/asdf-libpq.git
asdf install libpq latest
asdf global libpq latest
```

Install a specific PostgreSQL client version:

```sh
asdf install libpq 18.4
asdf local libpq 18.4
```

## mise

After publishing, you can use the plugin from mise in either of these styles:

```sh
mise plugin install libpq https://github.com/YOUR_GITHUB_USERNAME/asdf-libpq.git
mise use -g libpq@18.4
```

Or with the explicit asdf backend:

```toml
[tools]
"asdf:YOUR_GITHUB_USERNAME/asdf-libpq" = "18.4"
```

## Configuration

The installer auto-detects OpenSSL, readline, and zlib. If a dependency is not
found, the build falls back to a smaller feature set instead of installing a
server.

Environment variables:

| Variable | Default | Description |
| --- | --- | --- |
| `ASDF_LIBPQ_POSTGRES_MIRROR` | `https://ftp.postgresql.org/pub/source` | PostgreSQL source mirror |
| `ASDF_LIBPQ_MAKE_JOBS` | CPU count | Parallel build jobs |
| `ASDF_LIBPQ_WITH_OPENSSL` | `auto` | `auto`, `1`, or `0` |
| `ASDF_LIBPQ_WITH_READLINE` | `auto` | `auto`, `1`, or `0` |
| `ASDF_LIBPQ_WITH_ZLIB` | `auto` | `auto`, `1`, or `0` |
| `ASDF_LIBPQ_CONFIGURE_OPTIONS` | empty | Extra options passed to `./configure` |
| `OPENSSL_ROOT_DIR` / `OPENSSL_DIR` | auto | OpenSSL prefix override |
| `READLINE_ROOT_DIR` | auto | readline prefix override |
| `ZLIB_ROOT_DIR` | auto | zlib prefix override |

Force TLS support and fail if OpenSSL is missing:

```sh
ASDF_LIBPQ_WITH_OPENSSL=1 asdf install libpq 18.4
```

Disable optional dependencies for a very small build:

```sh
ASDF_LIBPQ_WITH_OPENSSL=0 \
ASDF_LIBPQ_WITH_READLINE=0 \
ASDF_LIBPQ_WITH_ZLIB=0 \
asdf install libpq 18.4
```

## What Gets Built

The plugin runs PostgreSQL `./configure`, then builds and installs only these
source directories:

- `src/interfaces/libpq`
- `src/bin/pg_config`
- `src/bin/psql`
- `src/bin/pg_dump`
- `src/bin/scripts`

Server directories such as `src/backend`, `src/bin/initdb`, and `src/bin/pg_ctl`
are not installed.

## Development

Run syntax and metadata checks:

```sh
./scripts/test
```

Run a full local install smoke test:

```sh
ASDF_LIBPQ_TEST_INSTALL=1 ASDF_LIBPQ_TEST_VERSION=18.4 ./scripts/test
```

The smoke test verifies that `psql` and `pg_config` exist and that server
binaries such as `postgres`, `pg_ctl`, and `initdb` were not installed.
