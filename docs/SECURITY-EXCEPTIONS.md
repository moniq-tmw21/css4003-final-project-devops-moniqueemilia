# Security exceptions

The first successful CI runner reached Gitleaks and flagged a Kubernetes `existingSecret` object name in `deploy/observability/monitoring-values.yaml` (line 18, rule `generic-api-key`). The identifier `dv-tumewu-moniqueemil-7242-secrets` is a public Kubernetes resource name, not a password, token, or secret value. The exact historical finding fingerprint is listed in `.gitleaksignore`. All other findings remain blocking. The secret value is generated in SSM and never committed.

CI run: https://github.com/moniq-tmw21/css4003-final-project-devops-moniqueemilia/actions/runs/51370484185

No image or IaC vulnerabilities have been accepted; these scans are pending.
