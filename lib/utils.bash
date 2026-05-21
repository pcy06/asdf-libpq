#!/usr/bin/env bash

set -euo pipefail

POSTGRES_MIRROR="${ASDF_LIBPQ_POSTGRES_MIRROR:-https://ftp.postgresql.org/pub/source}"

msg() {
  printf 'asdf-libpq: %s\n' "$*" >&2
}

fail() {
  msg "error: $*"
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "missing required command: $1"
}

plugin_dir() {
  local source="${BASH_SOURCE[0]}"
  while [ -L "$source" ]; do
    local dir
    dir="$(cd -P "$(dirname "$source")" >/dev/null 2>&1 && pwd)"
    source="$(readlink "$source")"
    [[ "$source" != /* ]] && source="$dir/$source"
  done
  cd -P "$(dirname "$source")/.." >/dev/null 2>&1 && pwd
}

download_tool() {
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$@"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- "$@"
  else
    fail "curl or wget is required"
  fi
}

fetch_to_file() {
  local url="$1"
  local output="$2"

  if command -v curl >/dev/null 2>&1; then
    curl -fL "$url" -o "$output"
  elif command -v wget >/dev/null 2>&1; then
    wget -O "$output" "$url"
  else
    fail "curl or wget is required"
  fi
}

version_sort_key() {
  awk -F. '
    /^[0-9]+([.][0-9]+)*$/ {
      printf "%08d.%08d.%08d.%08d %s\n", $1, $2, $3, $4, $0
    }
  ' | sort | awk '{ print $2 }'
}

list_versions_newline() {
  download_tool "$POSTGRES_MIRROR/" \
    | sed -n 's/.*href="v\([0-9][0-9.]*\)\/".*/\1/p' \
    | version_sort_key
}

version_url() {
  local version="$1"
  printf '%s/v%s/postgresql-%s.tar.gz' "$POSTGRES_MIRROR" "$version" "$version"
}

checksum_url() {
  local version="$1"
  printf '%s/v%s/postgresql-%s.tar.gz.sha256' "$POSTGRES_MIRROR" "$version" "$version"
}

sha256_file() {
  local file="$1"

  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file" | awk '{ print $1 }'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{ print $1 }'
  else
    fail "sha256sum or shasum is required for checksum verification"
  fi
}

verify_sha256() {
  local file="$1"
  local checksum_file="$2"
  local expected
  local actual

  expected="$(awk '{ print $1; exit }' "$checksum_file")"
  actual="$(sha256_file "$file")"

  [ -n "$expected" ] || fail "empty checksum file: $checksum_file"
  [ "$actual" = "$expected" ] || fail "checksum mismatch for $(basename "$file")"
}

download_postgres_source() {
  local version="$1"
  local download_path="$2"
  local tarball="$download_path/postgresql-$version.tar.gz"
  local checksum="$tarball.sha256"

  mkdir -p "$download_path"

  if [ ! -s "$tarball" ]; then
    msg "downloading $(version_url "$version")"
    fetch_to_file "$(version_url "$version")" "$tarball"
  fi

  msg "downloading checksum"
  fetch_to_file "$(checksum_url "$version")" "$checksum"
  verify_sha256 "$tarball" "$checksum"

  printf '%s\n' "$tarball"
}

make_jobs() {
  if [ -n "${ASDF_LIBPQ_MAKE_JOBS:-}" ]; then
    printf '%s\n' "$ASDF_LIBPQ_MAKE_JOBS"
  elif command -v nproc >/dev/null 2>&1; then
    nproc
  elif command -v sysctl >/dev/null 2>&1; then
    sysctl -n hw.ncpu
  else
    printf '1\n'
  fi
}

find_brew_prefix() {
  local formula="$1"
  local brew_cmd=""

  if command -v brew >/dev/null 2>&1; then
    brew_cmd="brew"
  elif [ -x /opt/homebrew/bin/brew ]; then
    brew_cmd="/opt/homebrew/bin/brew"
  elif [ -x /usr/local/bin/brew ]; then
    brew_cmd="/usr/local/bin/brew"
  fi

  [ -n "$brew_cmd" ] || return 1
  "$brew_cmd" --prefix "$formula" 2>/dev/null || return 1
}

prefix_has_header() {
  local prefix="$1"
  local header="$2"
  [ -f "$prefix/include/$header" ]
}

prefix_has_lib() {
  local prefix="$1"
  local lib="$2"
  compgen -G "$prefix/lib/lib$lib."'*' >/dev/null
}

append_unique_path() {
  local current="$1"
  local item="$2"

  [ -d "$item" ] || {
    printf '%s\n' "$current"
    return
  }

  if [ -z "$current" ]; then
    printf '%s\n' "$item"
    return
  fi

  case ":$current:" in
    *":$item:"*) printf '%s\n' "$current" ;;
    *) printf '%s:%s\n' "$current" "$item" ;;
  esac
}

add_prefix_flags() {
  local prefix="$1"

  [ -d "$prefix" ] || return 0

  CPPFLAGS="${CPPFLAGS:-} -I$prefix/include"
  LDFLAGS="${LDFLAGS:-} -L$prefix/lib"
  PKG_CONFIG_PATH="$(append_unique_path "${PKG_CONFIG_PATH:-}" "$prefix/lib/pkgconfig")"

  export CPPFLAGS LDFLAGS PKG_CONFIG_PATH
}

detect_openssl_prefix() {
  local candidate
  for candidate in \
    "${OPENSSL_ROOT_DIR:-}" \
    "${OPENSSL_DIR:-}" \
    "$(find_brew_prefix openssl@3 || true)" \
    "$(find_brew_prefix openssl || true)" \
    /opt/homebrew/opt/openssl@3 \
    /usr/local/opt/openssl@3 \
    /opt/local \
    /usr/local \
    /usr
  do
    [ -n "$candidate" ] || continue
    prefix_has_header "$candidate" "openssl/ssl.h" || continue
    prefix_has_lib "$candidate" "ssl" || continue
    prefix_has_lib "$candidate" "crypto" || continue
    printf '%s\n' "$candidate"
    return 0
  done

  return 1
}

detect_readline_prefix() {
  local candidate
  for candidate in \
    "${READLINE_ROOT_DIR:-}" \
    "$(find_brew_prefix readline || true)" \
    /opt/homebrew/opt/readline \
    /usr/local/opt/readline \
    /opt/local \
    /usr/local \
    /usr
  do
    [ -n "$candidate" ] || continue
    prefix_has_header "$candidate" "readline/readline.h" || continue
    if prefix_has_lib "$candidate" "readline" || prefix_has_lib "$candidate" "edit"; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done

  return 1
}

detect_zlib_prefix() {
  local candidate
  for candidate in \
    "${ZLIB_ROOT_DIR:-}" \
    "$(find_brew_prefix zlib || true)" \
    /opt/homebrew/opt/zlib \
    /usr/local/opt/zlib \
    /opt/local \
    /usr/local \
    /usr
  do
    [ -n "$candidate" ] || continue
    prefix_has_header "$candidate" "zlib.h" || continue
    prefix_has_lib "$candidate" "z" || continue
    printf '%s\n' "$candidate"
    return 0
  done

  return 1
}

truthy() {
  case "${1:-}" in
    1 | yes | true | on) return 0 ;;
    *) return 1 ;;
  esac
}

falsy() {
  case "${1:-}" in
    0 | no | false | off) return 0 ;;
    *) return 1 ;;
  esac
}
