# Oral defence preparation — Monique Emilia Tumewu (ENG-2)

Use this guide to understand the actual code, not as a substitute for running demonstrations.

1. **Why k3s?** Lower overhead than a managed cluster, two nodes per variant. The control plane remains a single point of failure.
2. **How are the nodes isolated?** Dedicated VPC 10.160.0.0/16, public edge VM, private nodes; no public SSH or MySQL ports. SSM access uses the academic instance profile.
3. **Why no ClickHouse?** Personal variant does not require analytics; optional write-event side store remains disabled.
4. **How do roles differ?** admin can change the campus schema; app_rw has SELECT/INSERT/UPDATE/DELETE; app_ro only SELECT. The DB initializer installs validate_password and sets length 15 and at least one symbol.
5. **How does backup work?** CronJob at 02:43 UTC produces gzip logical dump, uploads to private S3, lifecycle deletes after seven days. Restore script requires explicit confirmation.
6. **Why both health checks?** Liveness checks the process, readiness checks MySQL and storage; unready pods stop receiving traffic.
7. **How does HPA work?** CPU utilization target 60% relative to resource request, minimum two and maximum four replicas.
8. **RED metrics?** Request rate, error fraction, p95 duration; alerts >1% 5xx and >600 ms p95 plus database availability.
9. **How do you trace a request?** API returns x-request-id and structured logs record it; Alloy forwards pod logs to Loki; query by ID in Grafana.
10. **How do secrets get into pods?** SSM SecureString values are retrieved by the EC2 IAM role and synced into namespace secrets; secrets not recorded in Terraform.
11. **What is a rollback?** Change deployment back to previous image revision with rollout undo, not latest. MySQL schema compatibility still matters.
12. **What is not yet verified?** Always distinguish the local 9-test run from cloud evidence. Explain any unimplemented tests honestly and demo them only after real deployment.
