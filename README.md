# jmeter-perf-starter-kit

JMeter performance testing **starter kit** — config-driven, รองรับทั้ง **VUs-based** และ **RPS-based** load model, per-environment properties, mock server, GitLab CI พร้อมใช้

> Clone repo นี้แล้ว rename เป็นชื่อโปรเจกต์ของคุณ → แก้ `config/*.properties` ชี้ไปที่ API ของคุณ → เพิ่ม endpoints ใน `test-plans/*.jmx` → run

## Project Structure

```
├── config/                   # Per-environment properties
│   ├── default.properties    # Shared defaults
│   ├── dev.properties
│   ├── staging.properties
│   └── prod.properties
├── test-plans/               # JMeter test plans (.jmx)
│   ├── smoke.jmx             # 1 thread, ~30s, /health only
│   ├── load.jmx              # multi-endpoint user flow
│   └── stress.jmx            # aggressive ramp
├── data/
│   └── testData.csv          # Sample CSV for parameterization
├── mock/
│   └── server.js             # Local mock server (Node, no deps)
├── lib/                      # Optional JMeter plugin JARs
├── reports/                  # Auto-generated (gitignored)
├── scripts/
│   └── run.sh                # CLI runner
├── .gitlab-ci.yml            # GitLab CI/CD pipeline
└── package.json              # npm script wrappers
```

## Prerequisites

- **Apache JMeter 5.5+** — `brew install jmeter` (macOS) or [download](https://jmeter.apache.org/download_jmeter.cgi)
- **Java 11+** (JMeter requirement)
- **Node.js** (only needed for the mock server, optional)

## Quick Start

```bash
# 1) Start the mock server in one terminal
node mock/server.js
# → listening on http://localhost:3000

# 2) Run smoke test in another terminal
npm run test:smoke

# 3) Open the dashboard
open reports/dashboard-smoke-dev-*/index.html
```

## CLI Usage

### npm scripts

| Command                | Description                          |
|------------------------|--------------------------------------|
| `npm run test:smoke`   | Smoke test (dev, 1 thread, 30s)      |
| `npm run test:load`    | Load test (dev, VUs mode)            |
| `npm run test:stress`  | Stress test (dev, aggressive ramp)   |
| `npm run test:dev`     | Load test → dev                      |
| `npm run test:staging` | Load test → staging                  |
| `npm run test:prod`    | Load test → prod                     |
| `npm run test:rps`     | Load test → RPS mode                 |
| `npm run test:vus`     | Load test → VUs mode                 |
| `npm run mock`         | Start the local mock server          |

### Direct runner

```bash
./scripts/run.sh <test> <env> <load_model>

# Examples
./scripts/run.sh smoke dev
./scripts/run.sh load staging rps
./scripts/run.sh stress prod vus
```

### ENV variable overrides

```bash
BASE_URL=https://my-api.com \
THREADS=50 \
DURATION=300 \
LOAD_MODEL=rps \
RPS=200 \
ENV=staging \
./scripts/run.sh load
```

| Variable      | Description                                    | Default       |
|---------------|------------------------------------------------|---------------|
| `ENV`         | Environment config (dev/staging/prod)          | `dev`         |
| `LOAD_MODEL`  | Load model (`rps` or `vus`)                    | `vus`         |
| `BASE_URL`    | Override target URL (full, with scheme + port) | from config   |
| `THREADS`     | Concurrent users (VUs mode)                    | from config   |
| `RAMP_UP`     | Ramp-up seconds                                | from config   |
| `DURATION`    | Test duration (seconds)                        | from config   |
| `RPS`         | Target req/s (RPS mode)                        | —             |
| `RPS_THREADS` | Threads to provision in RPS mode               | from config   |

## Load Models

### VUs-based (default)

ควบคุม **concurrency** — N virtual users วน loop ตลอด `duration`

```bash
npm run test:vus
# หรือ
LOAD_MODEL=vus THREADS=20 DURATION=120 ./scripts/run.sh load
```

ทำงานผ่าน JMeter `ThreadGroup` ตรงๆ — `target.throughput=0` ทำให้ Constant Throughput Timer ปิดอยู่

### RPS-based

ควบคุม **throughput** ตายตัว (req/s) — ใช้ `Constant Throughput Timer`

```bash
npm run test:rps
# หรือ
LOAD_MODEL=rps RPS=200 RPS_THREADS=100 DURATION=300 ./scripts/run.sh load
```

> JMeter ใช้หน่วย **samples/นาที** — `run.sh` จะแปลง `RPS` → `target.throughput = RPS × 60` ให้อัตโนมัติ
> ต้องมี threads มากพอที่จะ produce throughput ที่ขอ ถ้า threads น้อยไป จะวิ่งไม่ถึง target

## Adding Endpoints

แก้ `test-plans/load.jmx` (หรือเปิดใน JMeter GUI) เพิ่ม **HTTP Request Sampler** ใต้ Thread Group ตัวอย่าง endpoint ที่มีอยู่แล้ว

```xml
<HTTPSamplerProxy testname="GET /api/v1/orders">
  <stringProp name="HTTPSampler.path">/api/v1/orders</stringProp>
  <stringProp name="HTTPSampler.method">GET</stringProp>
  ...
</HTTPSamplerProxy>
```

แนะนำให้เปิดใน **JMeter GUI** เพื่อ edit (drag-drop, autocomplete) แล้ว save กลับเป็น `.jmx`

## Properties & Substitution

ทุก field ใน JMX อ่านค่าจาก property ผ่าน `${__P(name,default)}` เช่น

```xml
<stringProp name="HTTPSampler.domain">${__P(base.host,localhost)}</stringProp>
```

Order การ override:

1. `config/default.properties` — base
2. `config/<ENV>.properties` — env-specific
3. `-J<key>=<value>` CLI — runtime (ทำโดย `run.sh`)

## Reporting

ทุกครั้งที่รัน test จะได้

- **Console + jmeter.log** — real-time summary (ทุก 30s)
- **JTL** — `reports/results-<run-id>/results.jtl` (raw CSV ของทุก request)
- **HTML Dashboard** — `reports/dashboard-<run-id>/index.html` (charts, percentiles, errors)

เปิด dashboard:

```bash
open reports/dashboard-*/index.html
```

## Mock Server

Mock server (Node, no external deps) — ใช้ smoke ระบบให้ครบก่อนต่อ API จริง

```bash
node mock/server.js          # :3000
PORT=4000 node mock/server.js
```

| Endpoint              | Response                                  |
|-----------------------|-------------------------------------------|
| `GET /health`         | `200 { status: "ok" }`                    |
| `POST /login`         | `200 { token }` if body has user+pass     |
| `GET /api/v1/profile` | `200 { id, name, email }` (20–80ms latency) |
| `GET /api/v1/products`| `200 [items]` (30–150ms latency)          |

## GitLab CI/CD

Pipeline ออกแบบให้ **รับ variable จาก UI ตอน Run Pipeline** — ไม่ต้องแก้ไฟล์

### Run from GitLab UI

1. ไปที่ **CI/CD → Pipelines → Run Pipeline**
2. ตั้งค่า variables:

| Variable      | Default | Description                          |
|---------------|---------|--------------------------------------|
| `TEST_TYPE`   | `load`  | `smoke` / `load` / `stress`          |
| `ENV`         | `dev`   | `dev` / `staging` / `prod`           |
| `LOAD_MODEL`  | `vus`   | `vus` / `rps`                        |
| `BASE_URL`    | —       | Override target URL                  |
| `THREADS`     | —       | Concurrent users                     |
| `DURATION`    | —       | Seconds                              |
| `RPS`         | —       | RPS mode only                        |
| `RPS_THREADS` | —       | RPS mode only                        |

3. กด **Run Pipeline** → ดู results จาก artifacts (JTL + HTML dashboard)

### Trigger via API

```bash
curl -X POST \
  --form "token=<TRIGGER_TOKEN>" \
  --form "ref=main" \
  --form "variables[TEST_TYPE]=stress" \
  --form "variables[ENV]=staging" \
  --form "variables[LOAD_MODEL]=rps" \
  --form "variables[RPS]=500" \
  https://<your-gitlab>/api/v4/projects/<PROJECT_ID>/trigger/pipeline
```

### Schedule (cron)

ตั้ง schedule ที่ **CI/CD → Schedules** เช่น
- รัน smoke test ทุกวัน: `TEST_TYPE=smoke`, `ENV=staging`
- รัน load test ทุกสัปดาห์: `TEST_TYPE=load`, `ENV=prod`

### Pipeline Stages

```
validate → performance_test → collect_report
```

- **validate** — ตรวจว่า `.jmx` และ `<env>.properties` มีอยู่จริง
- **performance_test** — รัน JMeter ผ่าน `scripts/run.sh`
- **collect_report** — list artifacts ที่ pipeline เก็บไว้ 30 วัน

## Forking for Your Project

1. `git clone … && rm -rf .git && git init`
2. Update `name` ใน `package.json` และ `project=` ใน `config/default.properties`
3. แก้ `config/{dev,staging,prod}.properties` ชี้ไปที่ API จริง
4. เพิ่ม endpoints ใน `test-plans/load.jmx` (เปิด JMeter GUI ก็ได้)
5. ลบ/แก้ `mock/server.js` ตามต้องการ (จะใช้ก็ได้ ไม่ใช้ก็ได้)
6. รัน `npm run test:smoke` เพื่อ verify framework ก่อน

## Troubleshooting

**`jmeter: command not found`** → install JMeter หรือใช้ docker `docker run --rm -v "$PWD":/app -w /app justb4/jmeter:latest -n -t test-plans/smoke.jmx -l results.jtl`

**Constant Throughput Timer ไม่ throttle** → ตรวจว่าตั้ง `target.throughput` > 0 และมี threads พอ (ใช้ `RPS_THREADS=N` ตั้งให้สูงกว่า peak concurrency คาดไว้)

**Dashboard ว่างเปล่า** → JTL ต้องมี `timeStamp` column — `jmeter.save.saveservice.output_format=csv` (default config มีอยู่แล้ว)

## License

MIT
