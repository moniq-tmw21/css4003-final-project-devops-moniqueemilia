# ADR 4 — MySQL logical dumps to S3
Status: proposed, runtime validation pending.
The daily 02:43 UTC CronJob generates a compressed, validated SQL dump from the private MySQL service using a read-only account. S3 lifecycle expires backups after seven days. Restore uses an explicitly selected object and root authentication inside the DB pod. Logical backups suit a small application, but are slower than snapshots for large databases; this is not point-in-time recovery.
