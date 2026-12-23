# Music Rehearsal Rooms | CSS4003 DevOps 2

Monique Emilia Tumewu — S26078852 — ENG-2. Academic AWS Academy deployment.

Music rehearsal rooms are stored as items, including their equipment and booking notes. The API offers CRUD and file attachments, health/readiness endpoints and Prometheus metrics.

## Local development

```bash
bash ops/local-env.sh
docker compose up --build -d
curl -f http://localhost:8000/readyz
curl -fsS -X POST http://localhost:8000/api/items -H 'Content-Type: application/json' -d '{"title":"Studio A","description":"Drum kit, PA and keyboard"}'
```

API documentation: http://localhost:8000/docs. Never commit .env. Run `python -m pip install -r requirements-dev.txt` and `ruff check . && ruff format --check . && pytest -q`.

## Cloud design

Two private k3s EC2 instances in a dedicated VPC (10.160.0.0/16); a small public edge VM provides HTTP ingress and NAT. SSM replaces public SSH. MySQL is self-hosted, no public listener. S3 stores files and backups; ECR stores immutable images. Secrets are generated in SSM SecureString, outside Terraform state.

Cloud deployment, Terraform convergence, and runtime health have been verified in the Learner Lab. Use only AWS Academy credentials with remaining budget. Do not reset the lab or modify other project resources.

```bash
bash ops/prepare-secrets.sh
cd terraform
terraform init
terraform plan -var=lab_confirmed=true -out=project.tfplan
# review scope and expected academic cost before applying
terraform apply project.tfplan
```

Read the variant in `variant.json`. Evidence collected locally is under `evidence/`. See the verification summary below; release and submission checks remain pending.

## Troubleshooting

On the server via SSM: `sudo journalctl -u k3s --no-pager -n 100`, `sudo k3s kubectl get nodes -o wide`, `sudo k3s kubectl get pods -A`, `sudo ss -lntp`, `curl -f http://127.0.0.1/healthz`.

## Kubernetes deployment

After the Terraform apply and k3s bootstrap, invoke deployment on the server using SSM. Set IMAGE to an existing immutable ECR SHA-tagged image, and supply the two bucket outputs. Clone the repository at the verified release into /opt/music-platform on the server first.

```bash
sudo bash ops/deploy.sh "$IMAGE" "$FILES_BUCKET" "$BACKUP_BUCKET"
sudo bash ops/observability.sh
sudo kubectl -n dv-tumewu-moniqueemil-7242 get deploy,sts,pods,svc,ingress,hpa,cronjob,pvc
```

The CD workflow requires short-lived AWS Academy session credentials as GitHub Environment secrets, refreshed per session, and the server ID, repository URI and bucket names as environment variables. Configure prod approval in GitHub separately. Do not use permanent keys. Rollback: `sudo kubectl -n dv-tumewu-moniqueemil-7242 rollout undo deployment/dv-tumewu-moniqueemil-7242-app`.

Grafana access should use SSM port forwarding instead of a public exposed port. Query Loki for a request using `{namespace="dv-tumewu-moniqueemil-7242"} |= "REQUEST_ID"`. Prometheus alerts: >1% errors, >0.6 s p95, and database down. Scheduled backups: 02:43 UTC daily, S3 retains seven days.

Four design records are in `docs/adr/`. The infrastructure uses two t3.medium nodes and one t3.micro edge VM. This design does not provide database or control-plane HA.

## Architecture

```mermaid
flowchart LR
  U[HTTP client] --> E[Public edge / NAT]
  subgraph VPC[Dedicated VPC]
    E --> K[Private k3s server + agent]
    K --> A[App replicas / HPA]
    A --> M[MySQL StatefulSet / PVC]
    K --> O[Prometheus / Grafana / Loki / Alloy]
  end
  A --> S[S3 files]
  M --> B[S3 backups]
  G[GitHub Actions] --> R[ECR]
  G --> T[SSM deployment]
  T --> K
  R --> K
```

## Verified runtime evidence

- Terraform: no changes after apply and security-group hardening.
- k3s: two Ready private nodes; MySQL StatefulSet and PVC bound; app replicas distributed across nodes.
- HPA: scaled from two to four replicas at a 60% CPU target; 55,596 successful load requests and three errors.
- Rolling update and rollback repeat: 167 successful probes, zero failures; scoped agent evacuation: 31 successful probes, zero failures.
- Backup: manual scheduled-job equivalent completed; gzip verified; isolated restore recovered the deleted test row (1 → 0 → 1).
- Password policy enforced; least-privilege negative tests passed; SSM password rotation verified.
- Loki matched request ID `music-app-check-1798042521`; Prometheus DB alert deliberately fired through an exporter test and recovered.
- Security: blocked Trivy run [51383909284](https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51383909284), corrected image and scoped IaC exceptions documented in `docs/SECURITY-EXCEPTIONS.md`.
- Hardened SHA image `5fa35b9c3cb8543f3085173761bf9f521529a40c` was pushed and deployed; health/readiness passed.

## Releases and submission

- Production [v1.0.0](https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/releases/tag/v1.0.0), approved [deployment run 51390863825](https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51390863825) succeeded.
- [Report source](REPORT_TEMPLATE.md) follows the official course template; the final PDF and captioned evidence walkthrough are submission assets. The video will be published on the final GitHub release when uploaded.
- [Releases and demo assets](https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/releases).
- Known gaps: eight PRs distributed across time, full destructive reproducibility drill and some extra rubric screenshots remain unverified. Never destroy the shared lab or another project's resources.
