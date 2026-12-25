FROM python:3.12-slim

RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg ca-certificates && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir av edge-tts gTTS

WORKDIR /app
COPY remux-server/start_remuxer.py /app/remux-server/start_remuxer.py
COPY docs /app/docs

# Hugging Face Spaces utilise le port 7860 par défaut (Render/Koyeb injectent PORT)
ENV PORT=7860
ENV PINCEFLIX_CLOUD=1
EXPOSE 7860

CMD ["python", "/app/remux-server/start_remuxer.py"]
