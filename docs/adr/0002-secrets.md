# ADR 2 — SSM SecureString and direct sync
Status: proposed, runtime validation pending.
Learner Lab already provides LabInstanceProfile. Generate passwords before Terraform using SSM SecureString; synchronize into namespaced Kubernetes Secrets over the private cluster. Do not commit values or put them in Terraform state. MySQL password rotation requires a coordinated database ALTER USER and secret update, followed by deployment rollout. The role is pre-created and broader than an ideal production IAM role.
