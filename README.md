# sfw-buildkite-python-demo

Small Flask service used to show Buildkite CI installing Python packages through the
[Socket Firewall](https://docs.socket.dev) running on AWS ECS Fargate in a private CI VPC.

## Endpoints

| Path | Response |
|---|---|
| `/health` | `{"status":"ok"}` |
| `/id` | a new UUID |
| `/stats?n=3,1,2` | `{"count":3,"sum":6.0,"mean":2.0,"sorted":[1.0,2.0,3.0]}` |

## How the build proves the firewall path

`.buildkite/ci.sh`:

- uses `PIP_INDEX_URL=https://socket-firewall.ci.internal/pypi/simple` (set by the agent boot script)
- installs `requirements.txt` with `--require-hashes`, so every file must match the hash pinned in the repo
- fails if any index page or file came directly from `pypi.org` or `files.pythonhosted.org`,
  or if nothing went through the firewall
- runs `pytest`

The firewall rewrites file links on the index pages to its own host, so file downloads go through it too.
The demo CA for the internal ALB reaches the container through `PIP_CERT`, `SSL_CERT_FILE` and the
read-only `/etc/socket-firewall` mount. The pipeline targets `queue: default` and
`stack: socket-firewall-demo-buildkite`, so it only runs on agents inside the CI VPC.

## Update dependencies

Edit `requirements.in`, then:

```bash
uv pip compile --generate-hashes --python-version 3.13 --no-header requirements.in -o requirements.txt
```

## Run locally

```bash
python -m venv .venv && .venv/bin/pip install --require-hashes -r requirements.txt
.venv/bin/python -m pytest
.venv/bin/python -m app    # http://localhost:8080/stats?n=3,1,2
```
