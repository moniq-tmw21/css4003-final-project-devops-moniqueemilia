# Changelog

## 1.0.1 (planned)

- Add a release smoke check covering CRUD, attachment integrity, readiness, release identity and password-policy rejection.

## 1.0.0

- Deploy Music Rehearsal Rooms on two private k3s nodes in AWS Academy using Terraform.
- Provide MySQL, S3 attachments and backup retention, HPA, Loki/Alloy and Prometheus/Grafana.
- Harden runtime containers and network, enforce CI checks on main, and deploy immutable ECR images through SSM with production approval.
- First production release: GitHub Actions run 51390863825 succeeded.
