# ☸️ Kubernetes **CronJob** Terraform Module

> Provisions a single `kubernetes_cron_job_v1` keystone that schedules `terraform-kubernetes-job`'s Pod
> template on a cron cadence, wrapping it one level deeper inside `spec.job_template`. Targets
> `hashicorp/kubernetes ~> 3.2`.

## Badge row

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC)
![Provider](https://img.shields.io/badge/kubernetes-~%3E3.2-326CE5)
![Module Version](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![Module Type](https://img.shields.io/badge/type-composite-8957E5)
![Resources](https://img.shields.io/badge/resources-1_keystone-2E7D32)
![Posture](https://img.shields.io/badge/posture-plan--only-1A2C4E)

## 🧩 Overview

- Manages exactly one `kubernetes_cron_job_v1` keystone resource named `this`.
- Reuses `terraform-kubernetes-job`'s `containers`/`init_containers`/`volumes` `for_each` map shape
 **verbatim**, rendered one level deeper at `spec.job_template.spec.template.spec` — confirmed
 byte-for-byte identical against the live provider schema.
- Genuinely new surface over `terraform-kubernetes-job`: `schedule` (cron expression), `timezone`,
 `concurrency_policy` (`Allow`/`Forbid`/`Replace`), `suspend`, `starting_deadline_seconds`,
 `successful_jobs_history_limit` (default `3`), `failed_jobs_history_limit` (default `1`).
- The Job-spec-level scalars (`backoff_limit`, `completions`, `parallelism`,
 `active_deadline_seconds`, `ttl_seconds_after_finished`, `completion_mode`, `restart_policy`) are
 bundled one level deeper into a single `job_template` object variable — every other Pod-template
 variable stays flat, identical in name and shape to `terraform-kubernetes-job`.
- `schedule` gets a syntax-shape `validation {}` block (5 whitespace-separated fields, or a leading
 `"@"` macro) — Terraform cannot validate cron semantics, so an invalid-but-plausible schedule
 (e.g. `"99 99 * * *"`) still plans clean and is rejected by the Kubernetes API only at `apply` time.
- `timeouts` on this resource supports **only `delete`** — confirmed via the live schema there is no
 `create`/`update` pair the way `kubernetes_job_v1` has, and no `wait_for_completion`-equivalent
 top-level argument exists at all (a CronJob has no single "completion" to wait for).
- Every container carries a **required** `resources.requests`/`resources.limits` block and the same
 secure `security_context` defaults as every workload module in this library.

> 💡 **Why it matters:** this module's own plan sanity check surfaced a genuinely dangerous provider
> quirk not documented anywhere upstream — leaving `starting_deadline_seconds` unset does not omit
> the attribute, it renders a concrete wire-level `0`, which in real Kubernetes semantics gives the
> controller a zero-second window to start each firing. A CronJob relying on the "unset" default can
> `plan` and `apply` cleanly and then never successfully create a single Job. See "✅ Provider /
> Versions" and "🔍 Troubleshooting" — this is the headline gotcha for this module, distinct from the
> asymmetric-mutability gotcha inherited from the `terraform-kubernetes-job` comparison.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits

```mermaid
graph LR
 NS["terraform-kubernetes-namespace"]:::sibling
 SA["terraform-kubernetes-service-account"]:::sibling
 CM["terraform-kubernetes-config-map"]:::sibling
 SEC["terraform-kubernetes-secret"]:::sibling
 PVC["terraform-kubernetes-persistent-volume-claim"]:::sibling
 PC["terraform-kubernetes-priority-class"]:::sibling
 JOB["terraform-kubernetes-job"]:::sibling
 CRON["terraform-kubernetes-cron-job"]:::thismodule
 PDB["terraform-kubernetes-pod-disruption-budget"]:::sibling

 NS -- "name -> metadata.namespace" --> CRON
 SA -- "name -> service_account_name" --> CRON
 CM -- "name -> env_from / volumes.config_map.name" --> CRON
 SEC -- "name -> env.value_from.secret_key_ref.name / volumes.secret.secret_name" --> CRON
 PVC -- "name -> volumes.persistent_volume_claim.claim_name" --> CRON
 PC -- "name -> priority_class_name" --> CRON
 JOB -. "containers/init_containers/volumes shape copied one level deeper".-> CRON
 CRON -. "pod_template_labels (shape reference, not a live selector)".-> PDB

 classDef thismodule fill:#326CE5,color:#ffffff,stroke:#1A2C4E,stroke-width:2px
 classDef sibling fill:#E8EAED,color:#1A2C4E,stroke:#8895A7,stroke-width:1px
```

*(Validated via the Mermaid Chart MCP before embedding.)*

## 🧬 What this builds

```mermaid
graph TD
 CRON["kubernetes_cron_job_v1.this"]:::keystone
 SCAL["spec scalars
schedule / timezone / concurrency_policy
suspend / starting_deadline_seconds
successful_jobs_history_limit
failed_jobs_history_limit"]:::attr
 JT["spec.job_template
JobTemplateSpec"]:::child
 JTSCAL["job_template spec scalars
backoff_limit / completions / parallelism
active_deadline_seconds
ttl_seconds_after_finished
completion_mode / restart_policy"]:::attr
 TMPL["job_template.spec.template
Pod template"]:::attr
 CONT["container
for_each var.containers
keyed by container name"]:::grandchild
 INIT["init_container
for_each var.init_containers
keyed by container name"]:::grandchild
 VOL["volume
for_each var.volumes
keyed by volume name"]:::grandchild
 ENV["env / env_from / ports
volume_mounts / probes"]:::greatgrandchild
 CMVOL["config_map / secret / empty_dir
persistent_volume_claim / host_path"]:::greatgrandchild

 CRON --> SCAL
 CRON --> JT
 JT --> JTSCAL
 JT --> TMPL
 TMPL --> CONT
 TMPL --> INIT
 TMPL --> VOL
 CONT --> ENV
 VOL --> CMVOL

 classDef keystone fill:#1A2C4E,color:#ffffff,stroke:#326CE5,stroke-width:2px
 classDef attr fill:#E8EAED,color:#1A2C4E,stroke:#8895A7,stroke-width:1px
 classDef child fill:#326CE5,color:#ffffff,stroke:#1A2C4E,stroke-width:2px
 classDef grandchild fill:#326CE5,color:#ffffff,stroke:#1A2C4E,stroke-width:2px,stroke-dasharray: 3 3
 classDef greatgrandchild fill:#E8EAED,color:#1A2C4E,stroke:#8895A7,stroke-width:1px,stroke-dasharray: 3 3
```

*(Validated via the Mermaid Chart MCP before embedding.)*

**Resource inventory:** one keystone (`kubernetes_cron_job_v1.this`), rendered from 37 top-level input
variables (7 additional Job-spec-level scalars are bundled one level deeper inside the `job_template`
object). Zero, one, or many `container`/`init_container`/`volume` blocks per `apply`, driven entirely
by the size of `var.containers` / `var.init_containers` / `var.volumes`.

## ✅ Provider / Versions

| | |
|---|---|
| Terraform floor | `>= 1.12.0` |
| Provider | `hashicorp/kubernetes ~> 3.2` (pinned `3.2.1` at authoring time) |
| Provider block | None — the caller configures cluster auth (see this suite's Authentication model convention) |

**Schema notes that bite** (verified against the live provider schema, not assumed
from a sibling provider):

- **`spec.starting_deadline_seconds` empirically renders `0` when left unset — EMPIRICALLY CONFIRMED
 by this module's own plan sanity check, including the raw `terraform show -json` output.** The
 live docstring gives no "Defaults to X" phrase for this field (unlike
 `successful_jobs_history_limit`/`failed_jobs_history_limit` below, which explicitly document their
 defaults), yet a bare CronJob with this field entirely absent from the HCL still rendered
 `starting_deadline_seconds = 0` in the plan diff. In real Kubernetes semantics, a `0`-second
 starting deadline gives the controller essentially no window to start a firing before it counts as
 missed — this can silently prevent the CronJob from ever creating a Job. A follow-up plan with an
 explicit `starting_deadline_seconds = 300` confirmed the field IS honored correctly when set, so
 the defect is specific to the absent/null case. This module cannot suppress the coercion at the HCL
 level. **Callers should always set an explicit, generous value rather than relying on the unset
 default.** See "🔍 Troubleshooting."
- **`spec.job_template.spec.completions` empirically coerces to `1` even when left `null`/absent —
 re-confirmed here after `terraform-kubernetes-job`'s original discovery.** The live docstring claims an
 absent/nil `completions` means "the success of any pod signals the success of all pods," but this
 module's own plan sanity check against the nested `job_template.spec.completions` attribute showed
 the identical `1`-coercion Job's authoring found — the same shared JobSpec Go struct backs both
 resources. This module bakes in the empirically-observed value (`optional(number, 1)` inside the
 `job_template` object) rather than the naive `null`.
- **`timeouts` on this resource declares only `delete` — CONFIRMED DIFFERENT from
 `terraform-kubernetes-job`.** There is no `create`/`update` pair, and there is no
 `wait_for_completion`-equivalent top-level argument on `kubernetes_cron_job_v1` at all. A CronJob
 has no single "completion" state for the provider to block `apply` on the way a one-shot Job does.
- **`spec.concurrency_policy` is a genuine closed three-value enum** (`Allow`/`Forbid`/`Replace`,
 default `Allow`) — confirmed via the live docstring plus the provider's own Example Usage block
 (which exercises `concurrency_policy = "Replace"`). Validated in this module's `variables.tf`.
- **`spec.timezone` is a real field this module exposes that this module's original scaffold note did
 not call out.** Falls through to the kube-controller-manager process's local timezone when unset —
 a cluster-operator concern outside any caller's control, which is why this module surfaces it as a
 caller-facing knob rather than leaving it implicit.
- **`spec.job_template.spec.ttl_seconds_after_finished` is typed `String`, not `Number`, in the live
 schema** — the same wire-level quirk as `kubernetes_job_v1.spec.ttl_seconds_after_finished`. This
 module accepts it as `number` (inside `job_template`) for caller ergonomics and force-casts with
 `tostring` only when non-null.
- **`spec.job_template.spec.template.spec.restart_policy` only accepts `"OnFailure"`/`"Never"`** — a
 CronJob's `job_template` creates a real Job under the hood, so the Kubernetes API server rejects
 `"Always"` for the identical reason it does on `terraform-kubernetes-job`'s Pod template. Enforced by
 this module's `job_template.restart_policy` validation.
- **`spec.job_template.metadata` (the JobTemplateSpec's own ObjectMeta) is a required block
 (Min:1/Max:1) but every field inside it is optional** — distinct from both this CronJob's own
 `metadata` and the Pod template's `spec.job_template.spec.template.metadata`. This module renders
 it as a bare empty `metadata {}` (matching the provider's own Example Usage) and does not expose it
 as a variable in v1 — a candidate v2 addition (`job_template_labels`/`job_template_annotations`) for
 a caller who wants distinct labels on the Jobs this CronJob spawns.
- **`manual_selector`/`spec.job_template.spec.selector`, `backoff_limit_per_index`,
 `max_failed_indexes`, and `pod_failure_policy`** are all confirmed present in the live schema but
 deliberately out of scope for v1, for the identical reasons `terraform-kubernetes-job` excludes them —
 see `variables.tf`'s file-level comment.
- **Asymmetric mutability versus `terraform-kubernetes-job`**: a live Job's `spec.template` is immutable
 after creation, but this CronJob's `spec.job_template` **is mutable in place**. Updating
 containers/volumes/etc. here updates cleanly and takes effect on the **next scheduled firing** —
 it does not retroactively change Jobs/Pods already spawned by prior firings. See "🧠 Architecture
 Notes" and "🔍 Troubleshooting."

## 🔑 Required RBAC Permissions

Namespaced Role granting `get`, `list`, `watch`, `create`, `update`, `patch`, `delete` on `cronjobs`
in the `batch` API group, scoped to the target namespace. This module's Terraform execution identity
does not need any additional permission on the Jobs/Pods the in-cluster CronJob controller spawns at
each firing — those are created by the controller at runtime, not by Terraform; this module's RBAC
surface is limited to the CronJob object itself.

## Kubernetes Prerequisites

Target namespace must exist. Any ConfigMap/Secret/PersistentVolumeClaim/PriorityClass referenced by
name must exist before `apply` — `plan` cannot validate cross-object references against live cluster
state, so a typo'd reference name plans clean and fails only at `apply`. `spec.schedule` must be a
syntactically valid cron expression (or `"@..."` macro) — Terraform's type system treats it as an
opaque string, so a malformed schedule plans clean and is rejected by the Kubernetes API only at
`apply` time. The in-cluster CronJob controller itself must be running; it ships as a built-in
controller-manager component in every supported Kubernetes version this library targets, so this is
a low-risk prerequisite relative to, say, an HPA's metrics-server dependency, but it is stated
explicitly since Terraform cannot verify controller-manager health from a `plan`.

## 📁 Module Structure

```
terraform-kubernetes-cron-job/
├── providers.tf # terraform + required_providers block, no provider "kubernetes" {}
├── variables.tf # 37 typed input variables (job_template bundles 7 Job-spec scalars one level deeper)
├── main.tf # kubernetes_cron_job_v1.this + all dynamic blocks
├── outputs.tf # 9 outputs, id first (primary_output)
├── README.md # this file
├── SCOPE.md # design intent, consumes/emits, RBAC, prerequisites, provider gotchas
└── examples/
```

## ⚙️ Quick Start

```hcl
# Caller configures the kubernetes provider (including exec auth) before invoking this module —
# never inside the module itself, per this suite's Authentication model convention.

module "nightly_report" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "nightly-report"
    namespace = "reporting"
  }

  schedule                  = "0 2 * * *"
  starting_deadline_seconds = 300 # always set explicitly — see "✅ Provider / Versions"

  job_template = {
    restart_policy = "OnFailure"
  }

  containers = {
    worker = {
      image   = "internal-registry.example.com/report-generator:2.1.0"
      command = ["/bin/generate-report"]

      resources = {
        requests = { cpu = "250m", memory = "256Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}
```

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `metadata.namespace` | `string` | `terraform-kubernetes-namespace` (`name` output) |
| `service_account_name` | `optional(string)` | `terraform-kubernetes-service-account` (`name` output) |
| `containers[*].env[*].value_from.secret_key_ref.name` | `string` | `terraform-kubernetes-secret` (`name` output) |
| `containers[*].env_from[*].config_map_ref.name` | `string` | `terraform-kubernetes-config-map` (`name` output) |
| `volumes[*].secret.secret_name` | `string` | `terraform-kubernetes-secret` (`name` output) |
| `volumes[*].config_map.name` | `string` | `terraform-kubernetes-config-map` (`name` output) |
| `volumes[*].persistent_volume_claim.claim_name` | `string` | `terraform-kubernetes-persistent-volume-claim` (`name` output) |
| `priority_class_name` | `optional(string)` | `terraform-kubernetes-priority-class` (`name` output) |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | Terraform resource id — **primary_output** | any module cross-referencing this CronJob |
| `uid` | Kubernetes API server UID, survives Terraform-side replace | audit/observability tooling |
| `name` | `metadata.name` | rarely a live cross-reference target — CronJob-spawned Jobs are not addressable by the CronJob's own name; audit/observability tooling |
| `namespace` | `metadata.namespace` | any sibling module needing this CronJob's namespace |
| `labels` | CronJob object's own `metadata.labels` | audit/observability |
| `annotations` | CronJob object's own `metadata.annotations` | audit/observability |
| `pod_template_labels` | `var.pod_template_labels` passthrough — **not** a selector; `spec.job_template.spec.selector` is left entirely system-generated | `terraform-kubernetes-pod-disruption-budget` (shape reference only, if a caller wants to bound disruption for Pods spawned by this CronJob's Jobs) |
| `schedule` | rendered `spec.schedule` | audit/observability tooling verifying actual vs. intended firing cadence |
| `completion_mode` | rendered `spec.job_template.spec.completion_mode` (`"NonIndexed"` or `"Indexed"`) | callers scripting external completion-tracking logic |

## 📚 Example Library

<details><summary><strong>1 · Minimal single-container CronJob</strong></summary>

The smallest valid call. `resources.requests`/`resources.limits` are required even here, and
`starting_deadline_seconds` is set explicitly rather than relying on the unset default — see "✅
Provider / Versions" for why leaving it unset is not actually safe on this pinned provider version.

```hcl
module "minimal" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "hello-cron"
    namespace = "sandbox"
  }

  schedule                  = "*/15 * * * *"
  starting_deadline_seconds = 120

  containers = {
    worker = {
      image   = "busybox:1.36"
      command = ["echo", "hello from a CronJob"]
      resources = {
        requests = { cpu = "50m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
    }
  }
}
```

> ⚠️ `job_template.restart_policy` defaults `"OnFailure"` if omitted — this example relies on that
> default; see example 2 for the explicit form.
</details>

<details><summary><strong>2 · @macro schedule shorthand</strong></summary>

`schedule` accepts the standard `"@hourly"`/`"@daily"`/`"@weekly"`/`"@monthly"` macros in addition to
5-field cron expressions — this module's `validation {}` block accepts both shapes.

```hcl
module "daily_macro" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "daily-macro-job"
    namespace = "batch"
  }

  schedule                  = "@daily"
  starting_deadline_seconds = 300

  job_template = {
    restart_policy = "OnFailure"
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/daily-batch:1.0.0"
      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "250m", memory = "256Mi" }
      }
    }
  }
}
```

> ℹ️ A syntactically-invalid schedule (wrong field count, unrecognized macro) fails this module's
> `validate` step. A syntactically-plausible-but-semantically-wrong schedule (e.g. `"99 99 * * *"`)
> passes `validate`/`plan` and is rejected by the Kubernetes API only at `apply` — Terraform cannot
> check cron semantics.
</details>

<details><summary><strong>3 · concurrency_policy = "Forbid" for a non-overlapping ETL run</strong></summary>

Skips a new firing entirely if the previous run is still in progress — appropriate for a workload
where two concurrent runs against the same target would corrupt data.

```hcl
module "non_overlapping_etl" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "etl-no-overlap"
    namespace = "data-platform"
  }

  schedule                  = "0 */4 * * *"
  concurrency_policy        = "Forbid"
  starting_deadline_seconds = 600

  job_template = {
    restart_policy = "OnFailure"
    backoff_limit  = 2
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/etl-worker:4.0.1"
      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}
```

> 💡 With `"Forbid"`, a firing that is skipped because the previous run overran is NOT retried later
> — it is simply missed. Pair with `starting_deadline_seconds` and monitoring on Job creation counts
> if missed firings need to be caught.
</details>

<details><summary><strong>4 · concurrency_policy = "Replace" for a latest-wins metrics refresh</strong></summary>

Cancels an in-flight run and starts a fresh one — appropriate for a workload where only the most
recent data matters and a stale in-progress run should be abandoned.

```hcl
module "latest_wins_refresh" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "metrics-refresh"
    namespace = "data-platform"
  }

  schedule                  = "*/5 * * * *"
  concurrency_policy        = "Replace"
  starting_deadline_seconds = 60

  job_template = {
    restart_policy = "Never"
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/metrics-refresh:1.2.0"
      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "250m", memory = "256Mi" }
      }
    }
  }
}
```

> ⚠️ `"Replace"` sends a termination signal to the in-flight Job's Pods — the workload should be safe
> to interrupt mid-run (idempotent or checkpointed) before using this policy.
</details>

<details><summary><strong>5 · suspend = true to pause firings without deleting the CronJob</strong></summary>

Preserves the CronJob object (and its firing history) while temporarily halting new Job creation —
useful during a maintenance window without losing `successful_jobs_history_limit` history.

```hcl
module "paused_maintenance_job" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "maintenance-window-job"
    namespace = "batch"
  }

  schedule                  = "0 3 * * *"
  suspend                   = true
  starting_deadline_seconds = 300

  containers = {
    worker = {
      image = "internal-registry.example.com/maintenance-task:1.0.0"
      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "250m", memory = "256Mi" }
      }
    }
  }
}
```

> 💡 `suspend` only affects future scheduled firings — it does not stop an already-running Job. Flip
> back to `false` to resume the normal schedule.
</details>

<details><summary><strong>6 · Explicit timezone for a regulated reporting cutoff</strong></summary>

Pins the schedule's evaluation timezone rather than relying on the kube-controller-manager process's
implicit local timezone — important for a financial reporting job with a business-defined cutoff
time.

```hcl
module "eod_cutoff_report" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "eod-cutoff-report"
    namespace = "reporting"
  }

  schedule                  = "0 18 * * MON-FRI"
  timezone                  = "America/Chicago"
  starting_deadline_seconds = 300

  job_template = {
    restart_policy = "OnFailure"
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/eod-report:3.1.0"
      resources = {
        requests = { cpu = "250m", memory = "256Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}
```

> 🔒 Leaving `timezone` unset ties this schedule's real-world firing time to an implicit
> cluster-operator setting (the kube-controller-manager process's local timezone) that this module's
> caller does not control — set it explicitly for any schedule with a business-meaningful cutoff.
</details>

<details><summary><strong>7 · History-limit tuning for a high-frequency job</strong></summary>

Reduces retained Job history for a job that fires every minute, to avoid API-server object clutter,
while keeping slightly more failed-Job history than successful for troubleshooting.

```hcl
module "high_frequency_poller" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "high-frequency-poller"
    namespace = "batch"
  }

  schedule                      = "* * * * *"
  concurrency_policy            = "Forbid"
  successful_jobs_history_limit = 1
  failed_jobs_history_limit     = 3
  starting_deadline_seconds     = 30

  job_template = {
    restart_policy = "Never"
    backoff_limit  = 0
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/status-poller:1.0.0"
      resources = {
        requests = { cpu = "50m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
    }
  }
}
```

> 💡 This module's defaults (`successful_jobs_history_limit = 3`, `failed_jobs_history_limit = 1`)
> are the confirmed provider defaults — this example intentionally inverts the failed/successful
> ratio for a workload where failure diagnostics matter more than successful-run history.
</details>

<details><summary><strong>8 · Multi-container job_template at scale (3 containers, 2 volumes)</strong></summary>

Showcases the `for_each`-at-scale pattern copied verbatim from `terraform-kubernetes-job` — a main
worker alongside a log shipper and a metrics exporter, sharing an `empty_dir` scratch volume and a
ConfigMap-backed settings volume, all rendered one level deeper inside `job_template`.

```hcl
module "scheduled_etl_with_sidecars" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "scheduled-etl-run"
    namespace = "data-platform"
  }

  schedule                  = "0 1 * * *"
  concurrency_policy        = "Forbid"
  starting_deadline_seconds = 900

  job_template = {
    restart_policy = "OnFailure"
    backoff_limit  = 2
  }

  volumes = {
    scratch = {
      empty_dir = { medium = "" }
    }
    settings = {
      config_map = { name = "etl-settings" }
    }
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/etl-worker:4.0.1"
      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
      volume_mounts = {
        "/scratch" = { name = "scratch" }
        "/etc/etl" = { name = "settings", read_only = true }
      }
    }
    log-shipper = {
      image = "internal-registry.example.com/log-shipper:1.8.0"
      resources = {
        requests = { cpu = "50m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
      volume_mounts = {
        "/scratch" = { name = "scratch", read_only = true }
      }
    }
    metrics-exporter = {
      image = "internal-registry.example.com/metrics-exporter:2.3.0"
      resources = {
        requests = { cpu = "50m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
    }
  }
}
```
</details>

<details><summary><strong>9 · Init container for pre-flight data staging</strong></summary>

An init container downloads/validates input data into a shared `empty_dir` volume before the main
worker container starts — identical shape to `terraform-kubernetes-job`'s equivalent example, one level
deeper.

```hcl
module "staged_scheduled_etl" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "staged-scheduled-etl"
    namespace = "data-platform"
  }

  schedule                  = "30 0 * * *"
  starting_deadline_seconds = 600

  job_template = {
    restart_policy = "OnFailure"
  }

  volumes = {
    staging = {
      empty_dir = {}
    }
  }

  init_containers = {
    stage-input = {
      image   = "internal-registry.example.com/data-fetcher:1.2.0"
      command = ["/bin/fetch-and-validate"]
      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "250m", memory = "256Mi" }
      }
      volume_mounts = {
        "/staging" = { name = "staging" }
      }
    }
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/etl-worker:4.0.1"
      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
      volume_mounts = {
        "/staging" = { name = "staging", read_only = true }
      }
    }
  }
}
```
</details>

<details><summary><strong>10 · Permissive variant for a legacy image needing root</strong></summary>

The secure defaults require explicit opt-out — shown here for a legacy image that writes to its own
filesystem and needs root, contrasted with the locked-down default from example 1.

```hcl
module "legacy_scheduled_batch" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "legacy-scheduled-batch"
    namespace = "batch"
  }

  schedule                  = "0 4 * * *"
  starting_deadline_seconds = 300

  job_template = {
    restart_policy = "OnFailure"
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/legacy-cobol-bridge:0.9.0"

      security_context = {
        run_as_non_root           = false
        read_only_root_filesystem = false
      }

      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}
```

> ⚠️ Setting `run_as_non_root = false` and `read_only_root_filesystem = false` widens this
> container's attack surface — reserve this pattern for images that genuinely cannot be modified to
> run as non-root with a read-only filesystem, and document the exception in your change record per
> financial-services's regulated-environment change-control expectations.
</details>

<details><summary><strong>11 · Node affinity and tolerations for a dedicated batch node pool</strong></summary>

Steers this CronJob's spawned Pods onto nodes labeled for batch workloads and tolerates the
corresponding taint — identical field names to `terraform-kubernetes-job`'s equivalent example.

```hcl
module "dedicated_pool_cronjob" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "batch-pool-cronjob"
    namespace = "batch"
  }

  schedule                  = "0 5 * * *"
  starting_deadline_seconds = 300

  job_template = {
    restart_policy = "OnFailure"
  }

  node_affinity = {
    required = {
      node_selector_terms = [{
        match_expressions = [{
          key      = "workload-type"
          operator = "In"
          values   = ["batch"]
        }]
      }]
    }
  }

  tolerations = [
    {
      key      = "workload-type"
      operator = "Equal"
      value    = "batch"
      effect   = "NoSchedule"
    }
  ]

  containers = {
    worker = {
      image = "internal-registry.example.com/batch-worker:1.0.0"
      resources = {
        requests = { cpu = "1", memory = "2Gi" }
        limits   = { cpu = "2", memory = "4Gi" }
      }
    }
  }
}
```
</details>

<details><summary><strong>12 · Indexed completion_mode for a sharded scheduled job</strong></summary>

Each of 5 completions gets a stable index, exposed to the container via the
`JOB_COMPLETION_INDEX` environment variable — useful for a recurring partitioned batch workload.

```hcl
module "sharded_scheduled_job" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "sharded-nightly-job"
    namespace = "data-platform"
  }

  schedule                  = "0 0 * * *"
  starting_deadline_seconds = 600

  job_template = {
    completion_mode = "Indexed"
    completions     = 5
    parallelism     = 5
    restart_policy  = "Never"
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/sharded-worker:1.0.0"
      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}
```

> ℹ️ Per-index retry tuning (`backoff_limit_per_index`, `max_failed_indexes`) is deliberately out of
> scope for v1 — see "✅ Provider / Versions." Each spawned Job retries a failed index according to
> the Job-wide `job_template.backoff_limit` only.
</details>

<details><summary><strong>13 · ttl_seconds_after_finished for auto-cleanup of a frequent job</strong></summary>

Each firing's spawned Job becomes eligible for automatic deletion 1 hour after it finishes — useful
alongside a tight `successful_jobs_history_limit` for a high-frequency schedule that would otherwise
accumulate cluttered Job objects between history-limit prunes.

```hcl
module "self_cleaning_scheduled_job" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "self-cleaning-cron"
    namespace = "batch"
  }

  schedule                  = "0 * * * *"
  starting_deadline_seconds = 300

  job_template = {
    restart_policy             = "OnFailure"
    ttl_seconds_after_finished = 3600
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/hourly-cleanup:1.0.0"
      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "250m", memory = "256Mi" }
      }
    }
  }
}
```

> ⚠️ `ttl_seconds_after_finished` is rendered as a string on the wire (a live provider quirk shared
> with `terraform-kubernetes-job` — see "✅ Provider / Versions") even though `job_template` accepts it
> as `number`; no action needed by the caller.
</details>

<details><summary><strong>14 · active_deadline_seconds as a hard runaway-job timeout</strong></summary>

Kills a firing's spawned Job's Pods and marks it failed if it runs longer than 30 minutes — a
backstop against a hung process that never becomes visibly "failed" on its own.

```hcl
module "bounded_runtime_cronjob" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "time-bounded-scheduled-batch"
    namespace = "batch"
  }

  schedule                  = "0 6 * * *"
  starting_deadline_seconds = 300

  job_template = {
    active_deadline_seconds = 1800
    restart_policy          = "Never"
  }

  containers = {
    worker = {
      image = "internal-registry.example.com/long-running-worker:1.0.0"
      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}
```

> ⚠️ `job_template.active_deadline_seconds` kills the Pod regardless of its internal progress — pair
> with application-level checkpointing if the workload should be able to resume rather than restart
> from scratch on the next retry (bounded by `job_template.backoff_limit`).
</details>

<details><summary><strong>15 · 🏗️ End-to-end composition — Namespace + ServiceAccount + ConfigMap feeding a scheduled CronJob</strong></summary>

Wires three sibling modules' real outputs into this module's inputs: a Namespace's `name` into
`metadata.namespace`, a ServiceAccount's `name` into `service_account_name`, and a ConfigMap's `name`
into a container's `env_from` — a scheduled version of the exact reconciliation workload
`terraform-kubernetes-job`'s own end-to-end example builds one level shallower.

```hcl
module "batch_namespace" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-namespace.git?ref=v1.0.0"

  metadata = {
    name = "batch-processing"
  }
}

module "batch_runner_identity" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-service-account.git?ref=v1.0.0"

  metadata = {
    name      = "batch-runner"
    namespace = module.batch_namespace.name
  }
}

module "reconciliation_config" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-config-map.git?ref=v1.0.0"

  metadata = {
    name      = "invoice-reconciliation-config"
    namespace = module.batch_namespace.name
  }

  data = {
    RECONCILIATION_WINDOW_DAYS = "30"
  }
}

module "nightly_invoice_reconciliation" {
  source = "git::https://github.com/microsoftexpert/terraform-kubernetes-cron-job.git?ref=v1.0.0"

  metadata = {
    name      = "nightly-invoice-reconciliation"
    namespace = module.batch_namespace.name
  }

  schedule                  = "0 1 * * *"
  concurrency_policy        = "Forbid"
  starting_deadline_seconds = 600

  service_account_name = module.batch_runner_identity.name

  job_template = {
    restart_policy = "OnFailure"
    backoff_limit  = 4
  }

  containers = {
    worker = {
      image   = "internal-registry.example.com/invoice-reconciler:3.4.0"
      command = ["/bin/reconcile"]

      env_from = [
        { config_map_ref = { name = module.reconciliation_config.name } }
      ]

      resources = {
        requests = { cpu = "500m", memory = "512Mi" }
        limits   = { cpu = "1", memory = "1Gi" }
      }
    }
  }
}
```

> 💡 This is the same three-sibling composition pattern `terraform-kubernetes-job`'s own end-to-end
> example builds — scheduled here on a nightly cadence rather than triggered once, wrapped in
> `job_template` and gated by `concurrency_policy = "Forbid"` so a slow run never overlaps the next
> night's firing.
</details>

## 📥 Inputs

**Grouped summary** (37 top-level variables total, plus 7 Job-spec-level scalars bundled inside
`job_template` — full `object` schemas in the `<details>` block below):

| Group | Variables |
|---|---|
| Identity | `metadata` |
| CronJob spec scalars | `schedule`, `timezone`, `concurrency_policy`, `starting_deadline_seconds`, `suspend`, `successful_jobs_history_limit`, `failed_jobs_history_limit` |
| Job-spec-level scalars (bundled) | `job_template` (`backoff_limit`, `completions`, `parallelism`, `active_deadline_seconds`, `ttl_seconds_after_finished`, `completion_mode`, `restart_policy`) |
| Pod template metadata | `pod_template_labels`, `pod_template_annotations` |
| Pod template children | `containers`, `init_containers`, `volumes` |
| Identity / scheduling | `service_account_name`, `automount_service_account_token`, `image_pull_secrets`, `priority_class_name`, `scheduler_name`, `runtime_class_name`, `node_selector`, `tolerations`, `topology_spread_constraints`, `node_affinity`, `pod_affinity`, `pod_anti_affinity` |
| Networking / naming | `dns_policy`, `dns_config`, `hostname`, `subdomain`, `enable_service_links`, `host_aliases` |
| Pod-level behavior | `termination_grace_period_seconds`, `share_process_namespace`, `readiness_gates`, `pod_security_context` |
| Resource-level | `timeouts` (`delete` only — see "✅ Provider / Versions") |

<details><summary><strong>Full object schemas</strong></summary>

*(See `variables.tf` for the full expansion of every nested `object` — probes, `env.value_from`'s
four ref types, and the `volumes` map's five source types are each documented in full there with
inline Kubernetes-specific notes, reused verbatim from `terraform-kubernetes-job`.)*

- `metadata` — `{ name, namespace, labels = optional(map(string), {}), annotations = optional(map(string), {}) }`
- `schedule` — `string`, required; validated for minimum-plausible cron shape only
- `timezone` — `string`, default `null` (falls through to kube-controller-manager's local timezone)
- `concurrency_policy` — `string`, default `"Allow"`, validated against `["Allow", "Forbid", "Replace"]`
- `starting_deadline_seconds` — `number`, default `null` — **empirically renders `0` when unset; see
 "✅ Provider / Versions" before relying on this default**
- `suspend` — `bool`, default `false`
- `successful_jobs_history_limit` — `number`, default `3` (confirmed provider default)
- `failed_jobs_history_limit` — `number`, default `1` (confirmed provider default)
- `job_template` — object, default `{}`, bundling:
 - `backoff_limit` — `number`, default `6`
 - `completions` — `number`, default `1` (empirically confirmed, not the naive `null`)
 - `parallelism` — `number`, default `1`
 - `active_deadline_seconds` — `number`, default `null`
 - `ttl_seconds_after_finished` — `number`, default `null` (force-cast to string in main.tf)
 - `completion_mode` — `string`, default `"NonIndexed"`, validated against `["NonIndexed", "Indexed"]`
 - `restart_policy` — `string`, default `"OnFailure"`, validated against `["OnFailure", "Never"]`
- `pod_template_labels` / `pod_template_annotations` — `map(string)`, default `{}`
- `containers` / `init_containers` — `map(object(...))`, keyed by container name; `containers`
 requires at least one entry
- `volumes` — `map(object(...))`, keyed by volume name, default `{}`
- `service_account_name` — `string`, default `null`
- `automount_service_account_token` — `bool`, default `false`
- `image_pull_secrets` — `list(string)`, default `[]`
- `dns_policy` — `string`, default `"ClusterFirst"`, validated
- `dns_config` — `object`, default `null`
- `node_selector` — `map(string)`, default `{}`
- `termination_grace_period_seconds` — `number`, default `30`
- `priority_class_name` / `scheduler_name` / `runtime_class_name` / `hostname` / `subdomain` —
 `string`, default `null`
- `enable_service_links` / `share_process_namespace` — `bool`, default `false`
- `host_aliases` — `map(object({ hostnames = list(string) }))`, default `{}`
- `readiness_gates` — `list(string)`, default `[]`
- `tolerations` — `list(object(...))`, default `[]`, validated
- `topology_spread_constraints` — `list(object(...))`, default `[]`, validated
- `node_affinity` / `pod_affinity` / `pod_anti_affinity` — `object`, default `null`
- `pod_security_context` — `object`, default `{}`
- `timeouts` — `object({ delete = optional(string) })`, default `{}` — **`delete` only, no `create`/`update`**
</details>

## 🧾 Outputs

| Output | Description | Sensitive |
|---|---|---|
| `id` | Terraform resource id — **primary_output** | no |
| `uid` | Kubernetes API server UID | no |
| `name` | `metadata.name` | no |
| `namespace` | `metadata.namespace` | no |
| `labels` | CronJob object's own `metadata.labels` | no |
| `annotations` | CronJob object's own `metadata.annotations` | no |
| `pod_template_labels` | `var.pod_template_labels` passthrough — not a selector | no |
| `schedule` | rendered `spec.schedule` | no |
| `completion_mode` | rendered `spec.job_template.spec.completion_mode` | no |

No output in this module carries Secret payload content — containers reference Secrets by name only.

## 🧠 Architecture Notes

- **`containers`/`init_containers`/`volumes` are a deliberate verbatim copy of
 `terraform-kubernetes-job`'s shape, not an independently re-derived one.** A programmatic read of the
 live schema confirmed `spec.job_template.spec.template.spec` (this module's nesting) is structurally
 identical to `kubernetes_job_v1.spec.template.spec` (Job's nesting) — the same containers, volumes,
 probes, and Pod-spec scalars, down to matching nested-block anchor names. A caller comparing this
 module's README to `terraform-kubernetes-job`'s side by side should expect every Pod-template variable
 name and shape to match exactly; the only structural difference is the extra `job_template.spec.`
 layer of nesting in the underlying resource (invisible at this module's variable interface, since
 those variables stay flat).
- **The `job_template` object variable bundles ONLY the Job-spec-level scalars** —
 `backoff_limit`/`completions`/`parallelism`/`active_deadline_seconds`/`ttl_seconds_after_finished`/
 `completion_mode`/`restart_policy` — while `containers`/`init_containers`/`volumes` and every other
 Pod-spec-level variable remain flat top-level variables identical to `terraform-kubernetes-job`'s. This
 is a deliberate scope boundary reconciling two authoring instructions (nest the Job-spec scalars one
 level deeper; reuse the Pod-template shape verbatim) rather than an inconsistency — see
 `variables.tf`'s file-level "DESIGN DECISION" comment.
- **Asymmetric mutability versus `terraform-kubernetes-job` — the single biggest behavioral difference a
 caller arriving from that module needs to internalize.** A live Job's `spec.template` is immutable
 after creation in its entirety (any Pod-template change forces destroy+create). This CronJob's
 `spec.job_template` is the opposite: it is a **stamping template for future firings**, and updates
 to it apply cleanly **in place**. Critically, an in-place update to `job_template` does **not**
 retroactively change Jobs/Pods already spawned by prior firings — only the **next** scheduled
 firing picks up the new template. A caller who updates `containers.worker.image` and expects the
 currently-running (already-spawned) Job to pick up the new image will be surprised; that Job
 continues running its original image to completion.
- **Two distinct `security_context` levels, never collapsed into one type**: `pod_security_context`
 (Pod-level) and each container's own `security_context` — identical rationale to
 `terraform-kubernetes-job`/`terraform-kubernetes-deployment`.
- **`for_each` key stability**: renaming a container, volume, env var, or mount path key inside
 `job_template`'s Pod template is a destroy+create for that one entry, applied to the `job_template`
 in place (unlike Job, this does NOT force a destroy+create of the whole keystone resource — see the
 asymmetric-mutability note above).
- **Secret/ConfigMap handling**: this module never creates a ConfigMap, Secret, or PVC — every
 reference is a name-only reference to an object provisioned by a sibling module. `plan` cannot
 verify the referenced object exists; a typo'd name plans clean and fails only at `apply`.
- **`terraform destroy` on the target namespace cascades to this CronJob** (and every other namespaced
 object inside it, including any still-running Jobs/Pods it spawned) whether or not Terraform manages
 all of them.

## 🧱 Design Principles

Rows from this suite's secure-defaults convention applicable to this module:

| Concern | Insecure default (upstream API) | This module's default | Opt-out |
|---|---|---|---|
| Pod: run as root | Unset → often root in the image | `security_context.run_as_non_root = true` (per container) | `run_as_non_root = false` |
| Pod: privilege escalation | Unset → allowed | `security_context.allow_privilege_escalation = false` | set `true` |
| Pod: root filesystem | Unset → writable | `security_context.read_only_root_filesystem = true` | set `false` |
| Pod: privileged containers | Unset → not privileged (already safe upstream) | `privileged = false` (explicit) | set `true` |
| ServiceAccount token automount | Unset → provider injects `true` (verified via this module's own plan sanity check, consistent with `terraform-kubernetes-job`/`terraform-kubernetes-deployment`) | `automount_service_account_token = false`, rendered explicitly | set `true` |
| Resource requests/limits | Unset → unbounded | `resources.requests`/`resources.limits` are **required** object fields; `cpu`+`memory` both mandatory in each | none — hard requirement, not a toggle |
| `hostNetwork`/`hostPID`/`hostIPC` | Unset → false (already safe upstream) | Pinned `false`, **not exposed as variables** | not exposed; use a separate privileged-variant module |
| Image pull policy | Varies by tag | `IfNotPresent` explicit | `Always` / `Never` |

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
```

Pin `?ref=v1.0.0` in every `source =` line — never a branch. This library is plan-only: a human
applies from CI after review, and no step in authoring this module ever runs `terraform apply`.

## 🧪 Testing

`terraform validate` and `terraform fmt -check` prove HCL syntax, required-field presence, and this
module's `object` type conformance and `validation {}` blocks offline — for example, that every
container sets `resources.requests.cpu`/`memory` and `resources.limits.cpu`/`memory`,
`job_template.restart_policy` is one of `"OnFailure"`/`"Never"`, `concurrency_policy` is one of
`"Allow"`/`"Forbid"`/`"Replace"`, and `schedule` has the minimum-plausible cron shape.

A `terraform plan` against a minimal test harness (no real cluster required for a from-empty-state
create) additionally proves the full HCL shape renders without structural errors — this is how this
module's own authoring independently re-confirmed the `job_template.completions`-coerces-to-1 quirk
originally found on `terraform-kubernetes-job`, and how it discovered the
`starting_deadline_seconds`-renders-`0`-when-unset quirk documented above (via both the human-readable
plan diff and the raw `terraform show -json` output).

Neither `validate`/`fmt` nor an offline `plan` can catch: whether the target namespace or any
referenced ConfigMap/Secret/PVC/ServiceAccount/PriorityClass actually exists on the target cluster
(`apply` time only), whether the Terraform execution identity's RBAC actually permits the verbs in
"🔑 Required RBAC Permissions" (`apply` time only), whether an admission controller or mutating
webhook rejects the rendered Pod spec (`apply` time only — `plan` succeeds regardless), whether
`schedule` is semantically valid cron syntax (Terraform can only check field count/macro shape), or
whether the CronJob controller is actually creating Jobs on the intended cadence once `apply`
succeeds (a live-cluster, post-apply concern entirely outside this library's plan-only scope).

## 💬 Example Output

```
$ terraform output

annotations = {}
completion_mode = "NonIndexed"
id = "reporting/nightly-report"
labels = {}
name = "nightly-report"
namespace = "reporting"
pod_template_labels = {}
schedule = "0 2 * * *"
uid = "3f2504e0-4f89-11d3-9a0c-0305e82c3301"
```

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Namespace stuck in `Terminating`, and this CronJob (along with everything else in the namespace) never actually gets deleted | A resource inside the namespace has a finalizer that never resolves (common with certain admission webhooks or CRD-backed resources) — a Namespace-level failure mode, not specific to this module, but it blocks this module's own `terraform destroy` from completing | Identify the stuck resource (`kubectl get namespace <ns> -o json` under `status.conditions`); as a last resort, `kubectl patch namespace <ns> -p '{"spec":{"finalizers":[]}}' --type=merge` — this can orphan resources the finalizer was protecting, so treat it as a recovery step, not routine practice |
| `terraform apply` fails with a `field is immutable` error | Some `metadata`-level field was changed that the Kubernetes API rejects in place (e.g. `metadata.name`/`metadata.namespace`) — unlike `terraform-kubernetes-job`, changes to `job_template` (containers, volumes, schedule-adjacent Job-spec scalars) do NOT hit this error; they update in place | Revert the immutable field, or accept the destroy+create; if the error is on a `job_template`-nested field, re-check "🧠 Architecture Notes" — that path should update in place, and a `field is immutable` error there would indicate a genuinely different, more specific immutable field worth reporting |
| CronJob `plan`s and `apply`s cleanly, but `kubectl get jobs -n <namespace>` shows no Jobs ever created for it | Most likely `starting_deadline_seconds` was left unset and empirically resolved to a wire-level `0` (see "✅ Provider / Versions") — the controller treats nearly every firing as having missed a zero-second deadline and silently skips Job creation. Also check `suspend` (should be `false`) and `concurrency_policy = "Forbid"` combined with a permanently-stuck prior Job | Set `starting_deadline_seconds` explicitly to a generous value (e.g. `300`); confirm `suspend = false`; `kubectl describe cronjob <name>` to see the controller's own "Last Schedule"/"Active Jobs" status and any missed-schedule events |
| An update to `job_template.*` (containers, volumes, `backoff_limit`, etc.) doesn't seem to take effect on an already-running Job | Correct, expected behavior, not a bug — `spec.job_template` is a stamping template for **future** firings; it does not retroactively modify Jobs/Pods already spawned by prior firings | Wait for the next scheduled firing to pick up the change, or manually delete the in-flight Job (`kubectl delete job <spawned-job-name>`) if the old template's run must be stopped immediately — this module does not manage the spawned Job directly, only the CronJob template |
| `terraform plan` succeeds and `apply` reports success, but Jobs spawned by this CronJob's Pods never reach `Complete` | An admission controller or mutating webhook rejected the rendered Pod spec, a probe/command is failing, image pull is failing, or a referenced ConfigMap/Secret/PVC does not actually exist in the namespace — none of these are visible to `plan`, which only validates HCL shape and type conformance, not live cluster admission | `kubectl describe cronjob` / `kubectl get jobs,pods -n <namespace>` / `kubectl get events -n <namespace>` to find the specific rejection or failure reason; this module's `plan` cannot preview any of these apply-time-only failure modes |
| A field this module doesn't expose (e.g. `manual_selector`-driven Pod labels, or `spec.job_template.spec.template.spec.restart_policy` value) appears changed on a subsequent `plan` with no corresponding variable change | A mutating webhook or an external controller rewrote a field on the live object outside Terraform's own management | Confirm via `kubectl get cronjob <name> -o yaml` whether the drift originates from a cluster-side webhook/controller; if so, this is expected drift, not a bug in this module — narrowly scope any `lifecycle { ignore_changes }` on the caller's own reference to just that field |
| CronJob fires at a different wall-clock time than expected relative to a business-defined cutoff | `timezone` was left unset and the schedule is being evaluated against the kube-controller-manager process's implicit local timezone, which may differ from the caller's intended timezone | Set `timezone` explicitly (e.g. `"America/Chicago"`) — see example 6; do not assume the cluster's controller-manager runs in any particular timezone |
| `terraform apply` for this module hangs unexpectedly | Provider `exec` auth plugin's short-lived token expired mid-`apply` (e.g. `az aks get-token`, `aws eks get-token`) | Re-authenticate at the caller's root module and re-run; this module has no auth configuration of its own to fix. Note this module has no `wait_for_completion`-style blocking behavior of its own (unlike `terraform-kubernetes-job`) — a hang here is an auth issue, not a workload-completion wait |

## 🔗 Related Docs

- [`kubernetes_cron_job_v1` provider docs](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/cron_job_v1)
- `SCOPE.md` (this module) — RBAC permissions, prerequisites, consumes/emits, provider gotchas
- `terraform-kubernetes-namespace` — upstream dependency; supplies `metadata.namespace`
- `terraform-kubernetes-service-account`, `-role`, `-role-binding` — RBAC identity this module's spawned Pods run as
- `terraform-kubernetes-config-map`, `-secret` — consumed by name via `env`/`env_from`/`volumes`
- `terraform-kubernetes-persistent-volume-claim`, `-priority-class` — consumed by name
- `terraform-kubernetes-pod-disruption-budget` — consumes `name` (and `pod_template_labels` as a shape
 reference only) for Pods spawned by this CronJob's Jobs
- `terraform-kubernetes-job` — sibling composite whose containers/init_containers/volumes shape this
 module copies verbatim one level deeper inside `job_template`
