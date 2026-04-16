FROM python:3.12-slim
WORKDIR /app
COPY app/generator.py .
USER 1000:1000
CMD ["python", "-u", "generator.py"]
