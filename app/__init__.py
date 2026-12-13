"""Small Flask service used to demo Buildkite installs through the Socket Firewall."""

from __future__ import annotations

import logging
import statistics
import uuid

from flask import Flask, jsonify, request

log = logging.getLogger(__name__)


def parse_numbers(raw: str) -> list[float]:
    """Parse "3,1,2" into [3.0, 1.0, 2.0]. Empty parts are skipped; anything else non-numeric raises ValueError."""
    return [float(part) for part in raw.split(",") if part.strip()]


def create_app() -> Flask:
    app = Flask(__name__)

    @app.get("/health")
    def health():
        return jsonify(status="ok")

    @app.get("/id")
    def new_id():
        return jsonify(id=str(uuid.uuid4()))

    @app.get("/stats")
    def stats():
        try:
            numbers = parse_numbers(request.args.get("n", ""))
        except ValueError:
            log.info("rejected /stats input: %r", request.args.get("n"))
            return jsonify(error="n must be a comma-separated list of numbers"), 400
        if not numbers:
            return jsonify(error="n is required, e.g. /stats?n=3,1,2"), 400
        return jsonify(
            count=len(numbers),
            sum=sum(numbers),
            mean=statistics.fmean(numbers),
            sorted=sorted(numbers),
        )

    return app

