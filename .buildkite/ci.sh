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
  if grep -qE "403|[Bb]locked" pip.log; then
    echo "^^^ +++"
    echo ":no_entry: Socket Firewall blocked a Python package:"
    grep -E "403|[Bb]locked" pip.log | head -5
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
