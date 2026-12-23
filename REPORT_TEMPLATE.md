# CSS4003 · Final Project Report — Monique Emilia Tumewu

| | |
|---|---|
| Student | Monique Emilia Tumewu, S26078852, ENG-2 |
| Repository | https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia |
| Final commit / tag | v1.0.0 → c3d90fa6506620db2819046ce6abd5547166edad (verified production); v1.0.1 → 2bdaa0360a817e0a460e514b0ffd83bbfc9b6e9b (release created); final tag pending |
| Track | AWS Academy Learner Lab, us-east-1 |
| Demo video | Companion evidence walkthrough; repository upload pending |
| Live URL | http://98.94.105.102 (AWS lab session dependent) |

## 0. My variant

| Field | My value | Where it is applied |
|---|---|---|
| theme | Music rehearsal rooms | variant.json; app configuration |
| resource_prefix | dv-tumewu-moniqueemil-7242 | terraform/main.tf; k8s/platform.yaml |
| vpc_cidr | 10.160.0.0/16 | terraform/main.tf |
| db_engine | mysql | k8s/platform.yaml; ops/mysql-init.sh |
| clickhouse_required | no | variant.json; analytics disabled |
| cluster | k3s-2-nodes | terraform/node.sh.tftpl |
| logging_stack | loki-alloy | deploy/observability/ |
| password_min_length | 15 | ops/mysql-init.sh; app/security.py |
| password_require_symbol | yes | ops/mysql-init.sh; app/security.py |
| hpa_cpu_target | 60% | k8s/platform.yaml |
| alert_error_rate_pct | 1% | deploy/observability/rules.yaml |
| alert_p95_ms | 600 | deploy/observability/rules.yaml |
| backup_cron_utc | 43 2 * * * | k8s/platform.yaml |
| backup_retention_days | 7 | terraform/main.tf |

## 1. Architecture
Users access HTTP through a small public edge EC2 instance. The edge also provides private-subnet egress without a paid managed NAT gateway. Two private EC2 instances run one k3s server and one agent; Traefik forwards traffic to at least two app replicas. MySQL is self-hosted as a StatefulSet with a local-path 8 GiB PVC, S3 holds objects and backups, and ECR holds immutable images. SSM SecureString supplies secrets; GitHub Actions deploy via SSM; Prometheus/Grafana and Loki/Alloy provide observability.

```
Internet -> public edge (10.160.0.0/24)
                |
        private subnet (10.160.10.0/24)
          k3s server <-> k3s agent
                | Traefik / Service
            App replicas -> MySQL / PVC
                | -> S3 files
         Backup CronJob -> S3 backups
     Prometheus / Grafana | Loki / Alloy
GitHub Actions -> ECR + SSM -> k3s
SSM SecureString -> Kubernetes Secrets
```

## 2. Linux operations
- Scripts: ops/backup.sh, ops/restore.sh, ops/healthcheck.sh; use strict Bash mode and fail nonzero.
- Schedule: 43 2 * * *, Etc/UTC. The manual CronJob run completed and its backup object was gzip validated.
- Bootstrap: terraform/node.sh.tftpl and terraform/edge.sh automate provisioning.
- Evidence: /healthz returned {"status":"ok"} and /readyz returned {"ready":true,"checks":{"db":true,"storage":true}}. A deliberately failing healthcheck was not separately captured.

## 3. Git workflow
- Protected main: strict required checks test and terraform, enforce_admins true, PR required, force pushes and deletion disabled. Required approval count is zero for this solo repository; production approval is separate.
- Merged PRs: #1 and #2. The required eight PRs distributed over time were not met; no history was fabricated.
- Releases: v1.0.0 and v1.0.1; CHANGELOG.md. Third semver release and final tag pending.
- Gitleaks CI passes using exact fingerprints for two documented non-secret fixtures, not broad exclusions. CI run 51389708837 passed after the first corrections.

## 4. Cloud & network
VPC vpc-0ce8b377ed32aa5c9 (10.160.0.0/16); public subnet 10.160.0.0/24; private subnet 10.160.10.0/24. Server at 10.160.10.10, agent at 10.160.10.11. LabInstanceProfile is attached to EC2; no static cloud credentials are provisioned to nodes.

| Rule | Source / destination | Port | Purpose |
|---|---|---|---|
| Edge ingress | internet | TCP 80 | Public HTTP |
| Edge ingress | private subnet | all | NAT forwarding |
| Node ingress | node security group | all | k3s internal traffic |
| Node ingress | edge SG | TCP 80 | Traefik |
| Egress | VPC | all | Internal traffic |
| Egress | internet | TCP 80, 443 | Updates / AWS APIs |

No public SSH or MySQL listener; the database Service is ClusterIP on 3306. A failed direct connection from a laptop and node identity command output are not separately recorded. HTTP is intentionally used in the lab; TLS is not implemented.

## 5. Docker & registry
Dockerfile uses a multi-stage Alpine build and a non-root application UID 10001. ECR production image compressed size: 59,504,428 bytes (59.5 MB). SHA and semver point to the same image: c3d90fa6506620db2819046ce6abd5547166edad and v1.0.0; digest sha256:58dc8dcc70162e55f997ae3baafef690fd1fd9f9b1ee5f177524e4f84cd11789. compose.yaml exists for local MySQL development; full Compose execution and live id output not separately evidenced.

## 6. Orchestration (cluster)
- Two real EC2 nodes, server and agent Ready; app initially 2/2 Running on separate nodes; MySQL 1/1 and 8Gi PVC Bound. Service uses port 8000, Traefik ingress port 80.
- App requests CPU 100m, memory 128Mi; limits 500m and 350Mi; liveness /healthz and readiness /readyz. ConfigMaps and Secret references in k8s/platform.yaml.
- HPA min 2, max 4, CPU target 60%; actual load: 55,596 successes and 3 errors; peak measured CPU 448% of request; scaled 2 to 4.
- First rolling test found seven failed probes. Graceful shutdown, readiness and termination settings were corrected. Repeat produced 167 successful probes and zero failures through rolling update and rollback.
- Scoped agent evacuation rescheduled app pods to server, 31 successful probes with zero failures; agent uncordoned. This was a controlled app-pod evacuation, not a complete VM outage.
- Commands and procedures: ops/verify-scale.sh and ops/verify-resilience.sh. Control plane and local database volume remain single points of failure.

## 7. Database: roles, policy, backups
MySQL 8.4.6 StatefulSet. ops/mysql-init.sh configures admin (DDL), app_rw (DML), app_ro (SELECT); actual negative tests: app_ro INSERT denied, app_rw DROP denied. validate_password.length=15 and special_char_count=1. API rejected weak and symbol-free examples and accepted a strong example. The database plugin policy is configured, but a weak SQL password change was not separately captured.
Backup at 02:43 UTC to private S3; encryption AES256 and public access blocked; lifecycle expiration after seven days. Manual job verified campus-20261223T161146Z.sql.gz. Isolated restore test: before=1, after_delete=0, restored=1. The live schema was not deleted. ClickHouse is not required and remains disabled.

## 8. Secret management
SSM SecureString stores generated DB, application, k3s and Grafana secrets. ops/prepare-secrets.sh generates values outside Terraform; ops/sync-secrets.sh delivers them to Kubernetes Secrets, which are referenced by app and DB. Rotation: SSM version 2, MySQL dual-password transition, application rollout and successful readiness; old password discarded after verification. The DB restarted briefly during rotation. IAM instance profile is provided by Learner Lab; permissions are broader than an ideal dedicated role. Git and image secret protection: Gitleaks, .gitignore, runtime injected values; image history not separately captured.

## 9. Security checks (CI gates)

| Gate | Tool | Workflow | Blocking |
|---|---|---|---|
| Secrets | Gitleaks | .github/workflows/ci.yml | yes |
| Image | Trivy HIGH/CRITICAL | ci.yml | yes |
| Dependencies | pip-audit | ci.yml | yes |
| IaC | trivy config | ci.yml | yes |
| Password policy | pytest endpoint tests | ci.yml | yes |

Trivy blocked run 51383909284. The Debian image was replaced by an Alpine runtime, unnecessary dependencies removed and Kubernetes security contexts hardened. No CVE exception was accepted. Scoped IaC exceptions for KSV-0109 (false-positive policy/setup fields) and AWS-0104 (restricted TCP 80/443 egress) are documented in docs/SECURITY-EXCEPTIONS.md, expiring 2027-01-07. PR #2's example password triggered generic-api-key; only its exact public test-fixture fingerprint was allowed.

## 10. Monitoring
Prometheus scraped both application replica targets and MySQL exporter UP; node metrics are collected via monitoring stack. Grafana dashboard exported at deploy/observability/dashboard.json; RED, restarts, node CPU/memory and DB health. Alerts: RehearsalHighErrorRate >1%, RehearsalHighLatency >0.6s p95 and RehearsalDatabaseUnavailable. Controlled exporter test moved DB check inactive -> pending -> firing -> inactive; mysql_up returned 1. Database itself remained online. Error and latency rules configured, not deliberately triggered.

## 11. Logging
Loki single-binary and Grafana Alloy collect pod logs, retention 168h (seven days), appropriate to the academic demonstration. Query: {namespace="dv-tumewu-moniqueemil-7242",container="app"} |= "music-app-check-1798042521". Actual matching JSON: request_id=music-app-check-1798042521, method=GET, path=/healthz, status=200, duration_ms=0.6. Query was verified through Loki API, not a Grafana screenshot.

## 12. CI/CD
Workflows .github/workflows/ci.yml and cd.yml. PR CI: https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51389708837
Main CD: https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51390037911 (expired AWS token on attempt one; refreshed short-lived credentials, attempt two success).
Production tag CD: https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51390863825 (v1.0.0, approved, completed successfully).
Actual public release smoke test: version v1.0.0, git_sha c3d90fa6506620db2819046ce6abd5547166edad; ready true; PASS create/read/update/upload/download/delete/404; PASS password checks.
Rollback: kubectl -n dv-tumewu-moniqueemil-7242 rollout undo deployment/dv-tumewu-moniqueemil-7242-app. Repeat showed zero failures as documented above.
AWS Learner Lab temporary session secrets are GitHub Environment secrets in staging and prod; prod requires approval. No long-lived AWS keys.

## 13. Infrastructure as code
terraform/main.tf, node.sh.tftpl, edge.sh, ensure-bucket.sh. Terraform manages VPC, routes, SG, instances, ECR, S3 encryption, public access block, lifecycle and secret-path placeholder. S3 bucket creation uses idempotent CLI helper because Learner Lab denies GetBucketObjectLockConfiguration; other S3 settings remain Terraform-managed. Terraform validate succeeded. Hardening apply: 0 added, 3 changed, 0 destroyed. Subsequent plan: No changes. Your infrastructure matches the configuration.
State is local in CloudShell, ignored by Git; protect it. Full destroy/re-apply not performed because live evidence and other academic workloads must remain available. This is a documented unmet criterion, not evidence of reproducibility.

## 14. Decisions (ADRs)

| # | Decision | Alternatives | Why |
|---|---|---|---|
| 0001 | k3s on EC2 | EKS | variant, lower overhead |
| 0002 | SSM sync | ESO | simpler Learner Lab integration |
| 0003 | Loki + Alloy | Cloud logging | assigned stack, query by ID |
| 0004 | logical S3 dumps | snapshots | portable and easy isolated restore |

## 15. Cost and teardown
Illustrative on-demand compute estimate, 730 hours: 2 x t3.medium at USD 0.0418/h plus t3.micro at USD 0.0104/h = USD 68.62/month before EBS, S3, ECR, IPv4, transfer and burst charges. Source: https://aws.amazon.com/ec2/instance-types/t3/. AWS Calculator: https://calculator.aws/ (no saved calculator quote was generated). This is not a bill or a request to use personal funds. Academic credit only; keep runtime short and verify remaining lab balance. No project teardown authorized or performed. Preserve CSS4005 resources; when instructed, review project-specific destroy plan and S3 cleanup before applying.

## 16. Reflection
The hardest problems were Learner Lab's explicit S3 Object Lock API restriction, CloudShell storage quota, failing security checks and rollout interruptions. The remedies were a project-scoped idempotent S3 helper, temporary Terraform data storage, Alpine image and scoped hardening, and graceful pod termination. Future work: add TLS, dedicated IAM permissions, remote state, replicated database/control plane, complete all remaining acceptance evidence, and build a longer authentic PR history. The tests are genuine but the report records missing evidence rather than claiming full rubric completion.
