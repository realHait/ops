
#!/usr/bin/env bash

set -Eeuo pipefail
umask 077

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

CONF="$ROOT/openssl.cnf"

CA="$ROOT/ca"
KEY="$CA/private/ca.key"
CRT="$CA/certs/ca.crt"
DB="$CA/index.txt"
CRL="$CA/crl/ca.crl"

CERTS="$ROOT/certs"
TMP="$ROOT/.tmp"
LOCK="$ROOT/.pki.lock"

CA_DAYS=3650
DAYS=397
PASS=""
WORK=""

die() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }
log() { printf '[INFO] %s\n' "$*"; }
file() { [[ -f "$1" ]] || die "File not found: $1"; }
ca()   { file "$CONF"; file "$KEY"; file "$CRT"; }

cleanup() {
    unset PASS
    [[ -z "$WORK" || ! -d "$WORK" ]] || rm -rf -- "$WORK"
    [[ ! -d "$LOCK" ]] || rmdir "$LOCK" 2>/dev/null || true
}
trap cleanup EXIT

lock() {
    mkdir "$LOCK" 2>/dev/null || die "PKI is locked"
}

password() {
    [[ -t 0 ]] || die "Interactive terminal required"
    IFS= read -r -s -p "CA password: " PASS
    printf '\n'
    [[ -n "$PASS" ]] || die "Empty password"
}

valid_name() {
    [[ "$1" =~ ^[a-zA-Z0-9._-]+$ ]] || die "Invalid name: $1"
}

valid_days() {
    [[ "$1" =~ ^[0-9]+$ ]] &&
        (( 10#$1 >= 1 && 10#$1 <= 397 )) ||
        die "Days must be 1-397"
}

valid_dns() {
    local d="${1#*.}"

    [[ "$d" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)*$ ]] &&
        ((${#d} <= 253)) ||
        die "Invalid DNS: $1"

    [[ "$1" != *"*"* || "$1" == \*.$d ]] ||
        die "Invalid wildcard: $1"
}

usage() {
    cat <<'EOF'
Private PKI Manager

Usage:
  pki.sh init-ca
  pki.sh issue --name NAME [--dns DNS] [--ip IP] [--days DAYS]
  pki.sh verify NAME
  pki.sh info NAME
  pki.sh list
  pki.sh revoke NAME
  pki.sh gen-crl
  pki.sh export-ca

Options:
  --name NAME
  --dns DNS       Repeatable
  --ip IP         Repeatable
  --days DAYS     1-397
EOF
}

# Initialize CA
init_ca() {
    file "$CONF"
    [[ ! -e "$KEY" && ! -e "$CRT" ]] || die "CA already exists"

    lock

    mkdir -p "$CA"/{private,certs,newcerts,crl} "$CERTS" "$TMP"
    chmod 700 "$CA" "$CA/private"

    touch "$DB"
    openssl rand -hex 16 > "$CA/serial"
    openssl rand -hex 16 > "$CA/crlnumber"

    password

    openssl genpkey -algorithm RSA \
        -pkeyopt rsa_keygen_bits:4096 \
        -aes-256-cbc -pass stdin \
        -out "$KEY" <<< "$PASS"

    chmod 400 "$KEY"

    openssl req -new -x509 -sha256 \
        -days "$CA_DAYS" \
        -config "$CONF" \
        -key "$KEY" -passin stdin \
        -extensions v3_ca \
        -subj "/C=GB/O=Private PKI/CN=Private Root CA" \
        -out "$CRT" <<< "$PASS"

    unset PASS
    chmod 444 "$CRT"

    openssl verify -CAfile "$CRT" "$CRT"
    log "Root CA initialized"
}

# Issue certificate
issue() {
    ca

    local n="" d="$DAYS" san i out
    local -a dns=() ips=()

    while (($#)); do
        case "$1" in
            --name|--dns|--ip|--days)
                (($# >= 2)) || die "Missing value: $1"

                case "$1" in
                    --name) n="$2" ;;
                    --dns)  dns+=("$2") ;;
                    --ip)   ips+=("$2") ;;
                    --days) d="$2" ;;
                esac
                shift 2
                ;;
            *) die "Unknown option: $1" ;;
        esac
    done

    [[ -n "$n" ]] || die "--name required"

    valid_name "$n"
    valid_days "$d"

    ((${#dns[@]} + ${#ips[@]} > 0)) || die "DNS/IP SAN required"

    for san in "${dns[@]}"; do valid_dns "$san"; done

    out="$CERTS/$n"
    [[ ! -e "$out" ]] || die "Already exists: $out"

    lock
    mkdir -p "$TMP"
    WORK="$(mktemp -d "$TMP/issue.XXXXXX")"

    openssl genpkey -algorithm RSA \
        -pkeyopt rsa_keygen_bits:3072 \
        -out "$WORK/ssl.key"

    chmod 400 "$WORK/ssl.key"

    openssl req -new -sha256 \
        -key "$WORK/ssl.key" \
        -subj "/CN=$n" \
        -out "$WORK/ssl.csr"

    cp "$CONF" "$WORK/openssl.cnf"

    {
        printf '\n[ alt_names ]\n'

        i=1
        for san in "${dns[@]}"; do
            printf 'DNS.%d = %s\n' "$i" "$san"
            ((i+=1))
        done

        i=1
        for san in "${ips[@]}"; do
            printf 'IP.%d = %s\n' "$i" "$san"
            ((i+=1))
        done
    } >> "$WORK/openssl.cnf"

    password

    openssl ca -batch \
        -config "$WORK/openssl.cnf" \
        -passin stdin \
        -extensions server_cert \
        -days "$d" -md sha256 -notext \
        -in "$WORK/ssl.csr" \
        -out "$WORK/ssl.crt" <<< "$PASS"

    unset PASS

    cp "$CRT" "$WORK/ca.crt"

    chmod 444 "$WORK/ssl.crt" "$WORK/ca.crt"

    openssl verify -CAfile "$CRT" \
        -purpose sslserver "$WORK/ssl.crt"

    mv "$WORK" "$out"
    WORK=""

    log "Certificate issued: $out"
}

# Verify certificate
verify() {
    (($# == 1)) || die "Usage: verify NAME"

    valid_name "$1"
    ca

    local cert="$CERTS/$1/ssl.crt"
    file "$cert"

    openssl verify -CAfile "$CRT" \
        -purpose sslserver \
        -verify_hostname "$1" "$cert"
}

# Certificate information
info() {
    (($# == 1)) || die "Usage: info NAME"

    valid_name "$1"

    local cert="$CERTS/$1/ssl.crt"
    file "$cert"

    openssl x509 -in "$cert" -noout \
        -subject -issuer -serial -dates \
        -fingerprint -sha256 -ext subjectAltName
}

# List certificates
list() {
    file "$DB"

    local status serial subject

    while IFS=$'\t' read -r status _ _ serial _ subject; do
        [[ -n "$status" ]] || continue

        case "$status" in
            V) status=VALID ;;
            R) status=REVOKED ;;
        esac

        printf '%-10s %-24s %s\n' "$status" "$serial" "$subject"
    done < "$DB"
}

# Revoke certificate
revoke() {
    (($# == 1)) || die "Usage: revoke NAME"

    ca
    valid_name "$1"

    local cert="$CERTS/$1/ssl.crt"
    file "$cert"

    lock
    password

    openssl ca -config "$CONF" \
        -passin stdin -revoke "$cert" <<< "$PASS"

    unset PASS
    log "Certificate revoked: $1"
}

# Generate CRL
gen_crl() {
    ca
    lock
    password

    openssl ca -config "$CONF" \
        -passin stdin -gencrl \
        -crlexts crl_ext -out "$CRL" <<< "$PASS"

    unset PASS
    chmod 444 "$CRL"

    openssl crl -in "$CRL" \
        -CAfile "$CRT" -verify -noout

    log "CRL generated"
}

# Export CA
export_ca() {
    file "$CRT"

    mkdir -p "$ROOT/out"
    cp "$CRT" "$ROOT/out/ca.crt"
    chmod 444 "$ROOT/out/ca.crt"

    log "CA exported"
}

(($#)) || { usage; exit 1; }

cmd="$1"
shift

case "$cmd" in
    init-ca)   init_ca "$@" ;;
    issue)     issue "$@" ;;
    verify)    verify "$@" ;;
    info)      info "$@" ;;
    list)      list "$@" ;;
    revoke)    revoke "$@" ;;
    gen-crl)   gen_crl "$@" ;;
    export-ca) export_ca "$@" ;;
    help|-h|--help) usage ;;
    *) die "Unknown command: $cmd" ;;
esac