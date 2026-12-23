# Music Rehearsal Rooms | CSS4003 DevOps 2

Monique Emilia Tumewu — ENG-2. Academic AWS Academy deployment, in progress.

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

Deployment is **not yet verified**. Use only AWS Academy credentials with remaining budget. Do not reset the lab or modify other project resources.

```bash
bash ops/prepare-secrets.sh
cd terraform
terraform init
terraform plan -var=lab_confirmed=true -out=project.tfplan
# review scope and expected academic cost before applying
terraform apply project.tfplan
```

Read the variant in `variant.json`. Evidence collected locally is under `evidence/`. Full acceptance testing, deployment and operational instructions remain in progress.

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

Four design records are in `docs/adr/`. The proposed infrastructure uses two t3.medium nodes and one t3.micro edge VM; validate the calculator estimate against current rates before provisioning. This design does not provide database or control-plane HA. Not all acceptance criteria are verified: no cloud runtime evidence, registry push, release approval, node/restore/rotation drills, demo recording or final tag yet.
