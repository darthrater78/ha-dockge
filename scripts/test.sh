#!/usr/bin/env bash
# Run the pytest suite in a throwaway Python container (Home Assistant's test
# harness needs a newer Python than most hosts ship). CI runs this same script.
set -euo pipefail

# Pinned by digest for reproducible runs. To update it:
#   docker pull python:3.14-slim
#   docker image inspect python:3.14-slim --format '{{index .RepoDigests 0}}'
PYTHON_IMAGE="python:3.14-slim@sha256:51dafde81dbdb6ebde285137a295cf18a47ca95234fe388a343719cb97305b3d"

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

docker run --rm -e AUDIT -e PYTHONDONTWRITEBYTECODE=1 -v "$repo_root":/src -w /src "$PYTHON_IMAGE" bash -c '
  set -euo pipefail
  pip install --quiet --root-user-action=ignore --disable-pip-version-check -r requirements_test.txt
  # homeassistant pins Pillow==12.3.0, which has open advisories (PYSEC-2026-4326
  # to 4343 and others, fixed in 13.0.0). Test with the fixed release until HA
  # bumps it.
  pip install --quiet --root-user-action=ignore --disable-pip-version-check pillow==13.0.0 2>&1 \
    | grep -v "dependency conflicts\|requires Pillow\|requires pillow" || true
  if [ "${AUDIT:-0}" = 1 ]; then
    pip install --quiet --root-user-action=ignore --disable-pip-version-check pip-audit
    # orjson (pulled in by homeassistant) has advisories with no fixed release
    # yet: last_affected is 3.13.0, the newest on PyPI. Drop these ignores and
    # install the fixed orjson once one ships.
    # CVE-2026-137940 (Pillow ImageMath crash, medium) has no fixed release yet
    # either, and nothing here uses ImageMath. Drop it and bump pillow above once
    # a release newer than 13.0.0 ships.
    pip-audit --progress-spinner off \
      --ignore-vuln PYSEC-2026-4403 \
      --ignore-vuln PYSEC-2026-4405 \
      --ignore-vuln PYSEC-2026-4406 \
      --ignore-vuln CVE-2026-137940
  fi
  python -m pytest -q -p no:cacheprovider "$@"
' test "$@"
