FROM python:3.12-slim-bookworm AS base

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    NOVELLE_DATA_DIR=/var/lib/novelle

# FileResponse uses /etc/mime.types to identify WebP covers on Python 3.12.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ffmpeg media-types \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 10001 --no-create-home novelle \
    && install -d -o novelle -g novelle /var/lib/novelle

WORKDIR /app
COPY requirements.txt .
RUN python -m pip install --no-cache-dir -r requirements.txt
COPY *.py ./
COPY migrations ./migrations

FROM base AS test
RUN python -m pip install --no-cache-dir 'httpx>=0.27,<1'
USER novelle
# run_postgres_tests.py runs the same suites against a disposable PostgreSQL database.
CMD ["python", "-m", "unittest", "-v", "test_app", "test_dbconfig"]

FROM base AS runtime
USER novelle
EXPOSE 8765
CMD ["python", "-m", "uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8765", "--no-access-log", "--proxy-headers", "--forwarded-allow-ips", "*"]
