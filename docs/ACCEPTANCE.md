# Acceptance testing — Music Rehearsal Rooms

Status: implementation draft. Do not represent commands below as passed until their output is collected. Work only with AWS Academy, us-east-1, and the project namespace/tag dv-tumewu-moniqueemil-7242.

## Preflight (AWS CloudShell)
```bash
aws sts get-caller-identity
aws ec2 describe-instances --region us-east-1 --filters Name=tag:Project,Values=dv-tumewu-moniqueemil-7242 --query 'Reservations[].Instances[].[InstanceId,State.Name,PrivateIpAddress]' --output table
aws iam get-instance-profile --instance-profile-name LabInstanceProfile --query 'InstanceProfile.InstanceProfileName'
git clone --branch feat/music-rehearsal-platform https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia.git music-platform
cd music-platform
terraform -chdir=terraform init
terraform -chdir=terraform validate
terraform -chdir=terraform plan -var=lab_confirmed=true -out=project.tfplan
```

Review the plan; do not apply if it changes or deletes another project's resources. Check lab balance and instance quotas. Generate secrets with `bash ops/prepare-secrets.sh` before applying. Terraform state stays local and must not be committed. After apply, record outputs and verify SSM managed nodes. Install Docker and use CloudShell for ECR push if learner-instance-role push is denied. Check both private nodes reach Ready.

## Runtime verification (server)
```bash
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
NS=dv-tumewu-moniqueemil-7242
kubectl get nodes -o wide
kubectl -n "$NS" get pods,svc,ingress,hpa,cronjob,pvc
kubectl -n "$NS" rollout status deploy/"$NS-app"
kubectl -n "$NS" exec "$NS-mysql-0" -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -e "SHOW VARIABLES LIKE '\''validate_password.%'\''; SHOW GRANTS FOR '\''app_rw'\''@'\''%'\''; SHOW GRANTS FOR '\''app_ro'\''@'\''%'\'';"'
```
For the least-privilege drill, attempt an INSERT using app_ro and DROP TABLE of a **temporary test table only** using app_rw. Expect denial; do not use actual application data for destructive tests. Record real command output.

## Application, scale, rollback and logs
- Run `bash ops/healthcheck.sh URL`; use a test room and attach a harmless sample file.
- Generate load against the API; watch HPA and pods, then stop load. Record actual replica counts.
- Run rolling deployment with parallel request probes, then rollback to the previous immutable image. Count errors.
- Drain only the agent after verifying app replicas and DB on server; confirm service readiness and uncordon agent.
- Repeat a request with known x-request-id and query Loki for it.
- Trigger a controlled test alert through a temporary rule or isolated test outage and restore configuration afterwards.
- Execute backup CronJob manually, verify S3 object gzip, restore into a safe test target and compare rows. For actual restore, obtain approval and snapshot first.
- Rotate an app_rw password through SSM and SQL using a dual-password transition; restart app and prove readiness; discard old password only after verification.

## Git evidence
The draft PR is #1. CI first failed during runner setup because the Trivy version tag was invalid; the correction uses the v-prefixed published tag. This is a workflow setup failure, not proof a vulnerability gate detected a vulnerable artifact. Do not count this as the assignment's security gate example. Eight meaningful merged PRs over time, three semver releases, protected main, and the final tag remain separate future work. Do not fabricate history.
