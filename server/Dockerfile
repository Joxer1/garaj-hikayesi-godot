FROM python:3.12-slim
ENV PYTHONUNBUFFERED=1 PORT=8000 GARAGE_HOST=0.0.0.0 GARAGE_DB=/data/garage.sqlite3
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && useradd --system --uid 10001 garage && mkdir /data && chown garage:garage /data
COPY app.py run.sh ./
USER garage:garage
VOLUME ["/data"]
EXPOSE 8000
CMD ["./run.sh"]
