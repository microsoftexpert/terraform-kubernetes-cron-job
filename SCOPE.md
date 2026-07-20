# SCOPE.md — terraform-kubernetes-cron-job

## Design intent
Wraps a single kubernetes_cron_job_v1 keystone whose spec nests a full JobTemplateSpec (itself
nesting a full PodTemplateSpec) plus a cron schedule string, reusing terraform-kubernetes-job's
containers/init_containers/volumes for_each variable shape verbatim inside the nested job_template
block, so a caller scheduling a recurring batch workload gets the identical Pod-template ergonomics
as a one-shot Job.

## In scope
- kubernetes_cron_job_v1 (single, keystone `this`)
- spec.job_template.spec: containers (for_each map keyed by container name), init_containers
  (for_each map), volumes (for_each map) — structurally identical to terraform-kubernetes-job's
  variable shape, copied field-for-field, not re-derived independently
- schedule, concurrency_policy, starting_deadline_seconds, suspend, successful_jobs_history_limit,
  failed_jobs_history_limit as typed scalar fields on the CronJob spec itself
- spec.job_template's own backoff_limit/completions/parallelism/active_deadline_seconds/
  ttl_seconds_after_finished fields, same typing as terraform-kubernetes-job

## Out of scope / consumed by reference
- ConfigMaps and Secrets referenced by name in env/volume sources — created by
  terraform-kubernetes-config-map / terraform-kubernetes-secret, never by this module.
- ServiceAccount referenced by name — created by terraform-kubernetes-service-account.
- Namespace must already exist — created by terraform-kubernetes-namespace (recommended authoring
  order position 1; this module is position 6, authored alongside terraform-kubernetes-job).
- This module does not call terraform-kubernetes-job as a nested Terraform module call — the
  container/volume/init-container object() shape is a deliberate verbatim copy of
  terraform-kubernetes-job's variables.tf into this module's own variables.tf, kept structurally
  identical by convention so the two modules can still evolve independently.

## Consumes
> **Correction (post-authoring, verified against the actual .tf files):** the rows below use this
> module's actual Terraform variable names, not the full Kubernetes API attribute path. During
> authoring it was decided that `containers`/`init_containers`/`volumes` and every other Pod-spec-
> level variable (`service_account_name`, `automount_service_account_token`, etc.) stay **flat
> top-level variables**, verbatim from `terraform-kubernetes-job`'s shape — they are NOT nested under a
> `job_template.spec.template.spec.*` variable path the way the original scaffold-era draft of this
> table implied. Only the genuinely Job-spec-level scalars (`backoff_limit`, `completions`,
> `parallelism`, `active_deadline_seconds`, `ttl_seconds_after_finished`, `completion_mode`, and
> `restart_policy`) are bundled into a single `job_template` object variable. See variables.tf's
> file-level "DESIGN DECISION" comment for the full rationale.

| Input | Type | Source module |
|---|---|---|
| metadata.namespace | string | terraform-kubernetes-namespace (name output) |
| service_account_name | optional(string) | terraform-kubernetes-service-account (name output) |
| containers[*].env[*].value_from.secret_key_ref.name | string | terraform-kubernetes-secret (name output) |
| containers[*].env_from[*].config_map_ref.name | string | terraform-kubernetes-config-map (name output) |
| volumes[*].config_map.name | string | terraform-kubernetes-config-map (name output) |
| volumes[*].secret.secret_name | string | terraform-kubernetes-secret (name output) |
| volumes[*].persistent_volume_claim.claim_name | string | terraform-kubernetes-persistent-volume-claim (name output) |
| priority_class_name | optional(string) | terraform-kubernetes-priority-class (name output) |

## 🔑 Required RBAC Permissions
Namespaced Role granting get, list, watch, create, update, patch, delete on cronjobs in batch,
scoped to the target namespace. This module's Terraform execution identity does not need any
additional permission on the Jobs/Pods the in-cluster CronJob controller spawns at each firing —
those are created by the controller at runtime, not by Terraform; this module's RBAC surface is
limited to the CronJob object itself.

## Kubernetes Prerequisites
Target namespace must exist. Any ConfigMap/Secret referenced by name must exist in the same
namespace before apply. spec.schedule must be a syntactically valid five-field cron expression —
Terraform's type system treats it as an opaque string, so a malformed schedule plans clean and is
rejected by the Kubernetes API only at apply time (a "plan succeeds, apply fails" gotcha). The
in-cluster CronJob controller itself must be running; it ships as a built-in controller-manager
component in every supported Kubernetes version this library targets, so this is a low-risk
prerequisite relative to, say, an HPA's metrics-server dependency, but it is stated explicitly
since Terraform cannot verify controller-manager health from a plan.

## Emits
| Output | Description | Consumed by |
|---|---|---|
| id | Terraform resource id (apiVersion/kind/namespace/name) | any module cross-referencing this CronJob |
| uid | Kubernetes API server UID, survives Terraform-side replace | audit/observability tooling |
| name | metadata.name | audit/observability tooling; rarely a live cross-reference target since CronJob-spawned Jobs are not addressable by the CronJob's own name |
| namespace | metadata.namespace | audit/observability tooling |
| labels / annotations | rendered CronJob-object-level metadata | audit/observability tooling |
| pod_template_labels | the rendered job_template Pod-template labels map | terraform-kubernetes-pod-disruption-budget (selector input, if a caller wants to bound disruption for Pods spawned by this CronJob's Jobs) |
| schedule | the rendered spec.schedule cron expression | audit/observability tooling verifying actual vs. intended firing cadence |
| completion_mode | the rendered spec.job_template.spec.completion_mode value | audit/observability tooling |

## Provider gotchas
- metadata.name and metadata.namespace are force-new.
- spec.schedule syntax errors are an apply-time-only Kubernetes API rejection, not a plan-time
  Terraform error — the type system can only confirm the field is a string, not that it is valid
  cron syntax.
- spec.concurrency_policy is a closed three-value enum (Allow | Forbid | Replace, default Allow),
  confirmed via the live docstring plus the provider's own Example Usage (which exercises
  `"Replace"`), validated in this module's variables.tf.
- **EMPIRICALLY CONFIRMED, this module's own plan sanity check:** `spec.starting_deadline_seconds`,
  when left unset (this module's `null` default), does NOT omit the attribute — it renders a
  concrete wire-level `0` (confirmed in both the human-readable plan and raw `terraform show -json`
  output). In real Kubernetes semantics, `startingDeadlineSeconds: 0` gives the controller a
  zero-second window to start each firing, which will cause nearly every scheduled firing to be
  treated as missed — a CronJob that `plan`s and `apply`s cleanly but silently never creates Jobs.
  This module cannot suppress the coercion at the HCL level (confirmed identical for `null` vs. an
  explicit literal `0`; an explicit non-zero value like `300` IS honored correctly). Callers should
  always set an explicit, generous `starting_deadline_seconds` rather than relying on the unset
  default. See variables.tf and README Troubleshooting for the full writeup.
- **CONFIRMED DIFFERENT from terraform-kubernetes-job:** this resource's `timeouts` block declares only
  `delete` (String, Optional) — there is no `create`/`update` pair, and there is no
  `wait_for_completion`-equivalent top-level argument on `kubernetes_cron_job_v1` at all (a CronJob
  has no single "completion" state to wait for the way a one-shot Job does).
- A real field, `spec.timezone`, exists on this resource and was not called out in the original
  scaffold note for this module — added as a variable after independent schema verification (see
  variables.tf). Falls through to the kube-controller-manager process's local timezone when unset.
- Asymmetric mutability versus terraform-kubernetes-job: unlike a live Job's spec.template (immutable
  after creation, per terraform-kubernetes-job's SCOPE.md), this CronJob's spec.job_template IS mutable
  in place. Updating it does not retroactively change Jobs/Pods already spawned by prior schedule
  firings — only the next scheduled firing picks up the new template. Do not conflate the two
  resources' mutability behavior; they differ specifically because job_template here is a stamping
  template for future Jobs, not a live Job's own instantiated template.
- `spec.job_template.metadata` (the JobTemplateSpec's own ObjectMeta, distinct from both this
  CronJob's own `metadata` and the Pod template's `spec.job_template.spec.template.metadata`) is a
  required block in the live schema (Min:1/Max:1) but every field inside it is optional; this module
  renders it as a bare empty `metadata {}` block (matching the provider's own Example Usage) and does
  not expose it as a variable in v1 — flagged as a candidate v2 addition.

## Design decisions
containers/init_containers/volumes variable shape is a deliberate verbatim copy of
terraform-kubernetes-job's, not an independent re-derivation, per this suite's cron-job variant convention —
this keeps the two modules' Pod-template ergonomics identical for a caller migrating a Job to a
scheduled CronJob, and avoids two subtly different typings for what the Kubernetes API treats as
the same PodTemplateSpec shape.
