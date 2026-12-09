# Runbooks

Runbooks for problems with the platform. Each one lists the symptoms, the likely causes with the most common first, the checks to run, the fix and how to prevent it.

| Runbook | Use it when |
| --- | --- |
| [Cluster does not start](cluster-does-not-start.md) | `scripts/cluster-up.sh` fails, or kubectl cannot reach the cluster |
| [Argo CD sync failure](argocd-sync-failure.md) | An application does not reach `Synced` and `Healthy`, or keeps going back to `OutOfSync` |
| [Policy rejected a deployment](policy-rejected-deployment.md) | Kyverno denies a Pod or workload in `apps` |
| [Finding a trace](finding-a-trace.md) | The trace of a request does not show in Tempo, or a log line has no `trace_id` |
