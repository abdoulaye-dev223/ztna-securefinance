FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
RUN useradd -r -u 10002 honeypot
USER honeypot
EXPOSE 8080
# 1 seul worker : la détection de scan garde son état en mémoire
CMD ["gunicorn", "-b", "0.0.0.0:8080", "-w", "1", "--threads", "8", "--worker-tmp-dir", "/tmp", "--timeout", "120", "app:app"]
