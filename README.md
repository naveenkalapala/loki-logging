# Synthetic Log Generator

A lightweight Python application that emits high-volume structured JSON logs to stdout. Designed for deployment on Kubernetes where Grafana Alloy collects and forwards logs to Loki.

## Log Format

Every log line is a single JSON object:

```json
{
  "timestamp": "2026-04-16T14:23:01.123456+00:00",
  "level": "INFO",
  "logger": "order-service.http",
  "message": "Request processed successfully",
  "service": "order-service",
  "environment": "dev",
  "region": "us-east-1",
  "cluster": "eks-dev-cluster",
  "namespace": "logging",
  "pod": "log-generator-a1b2c3d4",
  "app": "log-generator",
  "http": {
    "method": "GET",
    "path": "/api/v1/orders",
    "status_code": 200,
    "response_time_ms": 42
  },
  "trace_id": "b6f3c9...",
  "span_id": "a1e4f2...",
  "user_id": "usr_12345",
  "caller": "handler.go:128",
  "request_id": "uuid",
  "db": {
    "operation": "SELECT",
    "table": "orders",
    "duration_ms": 12,
    "rows_affected": 5
  }
}
```

## Configuration

All settings are controlled via environment variables:

| Variable | Default | Description |
|---|---|---|
| `LOGS_PER_SECOND` | `10` | Number of log lines emitted per second |
| `ERROR_RATE` | `0.05` | Fraction of logs at ERROR level |
| `WARN_RATE` | `0.10` | Fraction of logs at WARN level |
| `DEBUG_RATE` | `0.10` | Fraction of logs at DEBUG level |
| `APP_NAME` | `log-generator` | Value for the `app` field |
| `ENVIRONMENT` | `dev` | Environment label |
| `REGION` | `us-east-1` | Region label |
| `CLUSTER` | `eks-dev-cluster` | Cluster name |
| `NAMESPACE` | `logging` | Kubernetes namespace |
| `POD_NAME` | auto-generated | Pod identifier |

## Run Locally

```bash
python app/generator.py                        # 10 logs/s default
LOGS_PER_SECOND=100 python app/generator.py    # crank it up
```

## Build & Push Docker Image

```bash
docker build -t log-generator:latest .
docker tag log-generator:latest <ACCOUNT>.dkr.ecr.<REGION>.amazonaws.com/log-generator:latest
docker push <ACCOUNT>.dkr.ecr.<REGION>.amazonaws.com/log-generator:latest
```

## Deploy to Kubernetes

```bash
# Add Grafana Helm repo
helm repo add grafana https://grafana.github.io/helm-charts
helm repo update

# Create namespace and install Loki (SingleBinary mode)
helm install loki grafana/loki -n logging --create-namespace -f loki/loki-values.yaml

# Wait for Loki to be ready
kubectl rollout status statefulset/loki -n logging --timeout=120s

# Apply Alloy ConfigMap and install Alloy
kubectl apply -f alloy/configmap.yaml
helm install alloy grafana/alloy -n logging -f alloy/alloy-values.yaml

# Deploy log-generator
kubectl apply -f k8s/deployment.yaml

# Verify
kubectl get pods -n logging
```

Scale for more volume:
```bash
kubectl -n logging scale deployment log-generator --replicas=10
```
With 10 replicas x 50 logs/s each = **500 logs/second**.

## Alloy Integration

A reference Alloy config is provided in `alloy/config.alloy`. It:

1. Discovers pods with `app=log-generator` in the `logging` namespace
2. Parses each JSON log line
3. Promotes key fields to Loki **labels**: `level`, `service_name`, `environment`, `region`, `cluster`, `http_method`, `http_status_code`
4. Stores `trace_id`, `user_id`, `http_path` as **structured metadata** (Loki 3.x)

Merge this config into your existing Alloy pipeline or deploy it standalone.

## Useful Loki Queries

```logql
# All errors from payment-service
{service_name="payment-service", level="ERROR"}

# 5xx responses across all services
{http_status_code=~"5.."}

# Rate of logs per service over 5m
sum by (service_name) (rate({app="log-generator"} [5m]))

# Slow requests (parse response_time_ms from JSON)
{app="log-generator"} | json | http_response_time_ms > 1000

# Errors with DB context
{level="ERROR"} | json | db_operation != ""
```
