# Security exceptions

The first successful CI runner reached Gitleaks and flagged a Kubernetes `existingSecret` object name in `deploy/observability/monitoring-values.yaml` (line 18, rule `generic-api-key`). The identifier `dv-tumewu-moniqueemil-7242-secrets` is a public Kubernetes resource name, not a password, token, or secret value. The exact historical finding fingerprint is listed in `.gitleaksignore`. All other findings remain blocking. The secret value is generated in SSM and never committed.

CI run: https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51370484185

## Trivy findings and remediation

- [Blocked run 51383909284](https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51383909284) reported 53 HIGH OS package findings, 15 Kubernetes HIGH findings, and 3 AWS configuration findings. This was an actual failed security gate.
- The runtime was changed to Alpine and only variant-required dependencies retained. The subsequent [run 51387179737](https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51387179737) passed the image vulnerability gate with **no CVE exceptions**. The Kubernetes security contexts were hardened and internet egress restricted to TCP 80/443; automatic public IP assignment was disabled for the public subnet. The edge has an explicitly assigned public IP. The changes were applied and Terraform reported no drift; app and storage readiness remained healthy.
- The student explicitly accepted the two remaining **IaC-only** exceptions: KSV-0109 on `k8s/platform.yaml` (public policy integer and shell variable reference, no secret values), and AWS-0104 on `terraform/main.tf` (internet egress on TCP 80/443 is necessary for dynamic AWS APIs, software packages and registries, while internal traffic remains in the dedicated VPC). They expire on 2027-01-07. The path-scoped rules also suppress future instances of these same rule IDs in the same files, so changes to those files require review and re-scanning; all other findings remain blocking. No CVEs are ignored in the image scan.

This is a temporary academic deployment. Review egress destinations and the exception expiry before continued use.
