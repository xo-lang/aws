#!/bin/sh
# Tests check-public.sh's email rule (decision 0007): an address at a
# reserved documentation domain (RFC 2606: example.com, example.org,
# example.net and their subdomains) passes; any other address, or a
# domain that only starts like one, fails. Runs a copy of the script in
# a scratch tree on one file per case (check-public.sh DIR mode), with a
# stand-in gitleaks, so nothing here is scanned or written.
# Usage: scripts/check-public-test.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/check-public-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/repo/scripts" "$tmp/bin"
cp "$here/check-public.sh" "$here/public-placeholders.tsv" "$here/gitleaks-extra.toml" "$tmp/repo/scripts/"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/gitleaks"
chmod +x "$tmp/bin/gitleaks"
(cd "$tmp/repo" && git init -q .)

fails=0
n=0
# check WANT LINE: WANT is ok (no email finding) or flag
check() {
  n=$((n + 1))
  d="$tmp/repo/case$n"
  mkdir -p "$d"
  printf '%s\n' "$2" > "$d/doc.xo"
  # a second file: grep -n on one file prints no file name, and the
  # script's checks read hits as file:line:text
  printf '\n' > "$d/other.xo"
  out=$(cd "$tmp/repo" && PATH="$tmp/bin:$PATH" scripts/check-public.sh "case$n" 2>&1)
  if echo "$out" | grep -q 'check-public: email addresses'; then got=flag; else got=ok; fi
  if [ "$got" != "$1" ]; then
    echo "FAIL: want $1, got $got: $2"
    echo "$out" | sed 's/^/    /' | head -5
    fails=$((fails + 1))
  fi
}

# the addresses are written with ${at}, so this file holds none for
# check-public itself to flag
at=@
# reserved documentation domains pass
check ok   "/// Reply-To: Example Support <support${at}example.com>."
check ok   "/// mail to jane.doe+tag${at}example.org, then"
check ok   "/// user${at}example.net"
# a subdomain of one (AWS's sesv2 model, 2026-12-09)
check ok   "/// support-kNq7z3xQ1FbTvY8m_cPqRs2LwXaHdEuJgVoTiZbK${at}mail.example.com . When"
check ok   "/// <code>support${at}mail.example.com</code>."
check ok   "/// a${at}sub.deep.example.org, b${at}x.example.net."
# AWS's cited placeholders still pass
check ok   "/// Grantees${at}email.com"
# other addresses are flagged
check flag "/// write to someone${at}gmail.com"
check flag "/// a${at}notexample.com"
check flag "/// a${at}example.com.evil.io"
check flag "/// a${at}mail.example.community"
check flag "/// a${at}example.co"
# an allowed address does not hide another on the same line
check flag "/// a${at}example.com, b${at}real-company.io"

if [ $fails -ne 0 ]; then
  echo "check-public-test: $fails of $n cases failed"
  exit 1
fi
echo "check-public-test: ok ($n cases)"
