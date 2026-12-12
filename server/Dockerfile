FROM python:3.11-slim

# yara-python and androguard compile or need build tools on some platforms.
# tesseract-ocr(+eng/hin data) reads the text in screenshots for /analyze-image.
RUN apt-get update && apt-get install -y --no-install-recommends build-essential libssl-dev \
        tesseract-ocr tesseract-ocr-eng tesseract-ocr-hin \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

ENV PORT=8000
# One Tesseract thread: on a shared 0.1-CPU host extra threads only add overhead.
ENV OMP_THREAD_LIMIT=1
EXPOSE 8000
CMD ["sh", "-c", "uvicorn main:app --host 0.0.0.0 --port ${PORT}"]
