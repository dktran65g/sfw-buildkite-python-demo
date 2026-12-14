#!/bin/sh
# Install Python packages through the Socket Firewall, prove nothing bypassed it, then run the tests.
# Runs inside python:3.13-slim on a Buildkite Elastic CI Stack agent in the CI VPC.
set -eu

# The agent boot script exports PIP_INDEX_URL and PIP_CERT; fall back to the firewall URL.
export PIP_INDEX_URL="${PIP_INDEX_URL:-${SOCKET_FIREWALL_URL:?SOCKET_FIREWALL_URL is not set on this agent}/pypi/simple}"
export PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1 PIP_ROOT_USER_ACTION=ignore

echo "--- :socket: Python package index"
echo "PIP_INDEX_URL=${PIP_INDEX_URL}"

echo "--- :python: pip install (hash-checked)"
python -m venv .venv
if ! .venv/bin/pip install --require-hashes -r requirements.txt --log pip.log; then
  # Real HTTP 403s only: "403" also appears inside package hash paths in pip.log.
  if grep -qE "HTTP error 403|403 Client Error|403 Forbidden" pip.log; then
    echo "^^^ +++"
    echo ":no_entry: Socket Firewall blocked a Python package:"
    grep -E "HTTP error 403|403 Client Error|403 Forbidden" pip.log | head -5
  fi
  # With metadata filtering on, blocked versions are removed from the index page, so pip
  # reports "No matching distribution" instead of a 403. Ask the firewall why.
  missing=$(grep -oE "No matching distribution found for [A-Za-z0-9_.-]+" pip.log | awk '{print $NF}' | sort -u)
  if [ -n "$missing" ]; then
    echo "^^^ +++"
    echo ":no_entry: Socket Firewall removed blocked versions from the index:"
    for pkg in $missing; do
      .venv/bin/python - "$PIP_INDEX_URL" "$pkg" <<'PY'
import re, ssl, sys, urllib.request
index, pkg = sys.argv[1].rstrip("/"), sys.argv[2]
name = re.sub(r"[-_.]+", "-", pkg).lower()
# Chain and hostname are still verified (SSL_CERT_FILE has the demo CA). Python 3.13 also
# enforces strict X.509 fields, and the demo ALB certificate has no Authority Key Identifier.
ctx = ssl.create_default_context()
ctx.verify_flags &= ~ssl.VERIFY_X509_STRICT
with urllib.request.urlopen(f"{index}/{name}/", timeout=30, context=ctx) as resp:
    h = {k.lower(): v for k, v in resp.headers.items()}
print(f"  {pkg}: decision={h.get('x-socket-decision', 'none')}, "
      f"removed {h.get('x-socket-filtered-count', '0')} version(s), "
      f"reason: {h.get('x-socket-block-reason', 'none')}")
print(f"    versions: {h.get('x-socket-filtered-versions', '')}")
PY
    done
  fi
  exit 1
fi

via_firewall=$(grep -cE "https://socket-firewall\.ci\.internal/pypi/" pip.log || true)
direct=$(grep -cE "https://(pypi\.org/simple|files\.pythonhosted\.org)/" pip.log || true)
echo "Index and file requests via Socket Firewall: ${via_firewall}; direct to pypi.org: ${direct}"
if [ "$direct" -ne 0 ] || [ "$via_firewall" -eq 0 ]; then
  echo "^^^ +++"
  echo ":warning: some Python packages did not go through the Socket Firewall"
  exit 1
fi

echo "--- :test_tube: pytest"
.venv/bin/python -m pytest -v
