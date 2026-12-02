FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
RUN useradd -u 10001 studio
USER studio
CMD ["sh","-c","alembic upgrade head && python seed.py && uvicorn main:app --host 0.0.0.0 --port 8000"]
