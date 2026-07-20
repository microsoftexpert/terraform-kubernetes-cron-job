# terraform-kubernetes-cron-job — variables.tf
#
# Schema verified against the live hashicorp/kubernetes ~> 3.2 (3.2.1) provider schema via the
# terraform-registry MCP (search_providers -> cron_job_v1, providerDocID 12692173). A section-by-
# section read of that schema confirmed `spec.job_template.spec.template.spec` (the Pod template)
# is structurally identical to `kubernetes_job_v1.spec.template.spec` — the same containers,
# init_containers, volumes, affinity, tolerations, and scalar fields, down to matching nested-block
# anchor names. Per this suite's cron-job variant convention and this module's SCOPE.md, the
# containers/init_containers/volumes and general Pod-spec scalar variables below are copied
# field-for-field from terraform-kubernetes-job/variables.tf rather than re-derived independently.
#
# GENUINE ADDITIONS OVER terraform-kubernetes-job, EACH CONFIRMED AGAINST THE LIVE SCHEMA:
# 1. `schedule` (String, Required at spec level) — a free-form cron expression. The type system
# can confirm "is a string," not "is valid cron syntax." This module's validation block only
# catches gross syntax errors (wrong field count / not a recognized "@..." macro) — a
# syntactically-plausible-but-semantically-invalid schedule (e.g. "99 99 * * *") still plans
# clean and is rejected by the Kubernetes API only at apply time. Documented as a "plan
# succeeds, apply fails" gotcha in SCOPE.md and this module's README.
# 2. `concurrency_policy` (String, Optional) — confirmed a genuine closed enum via live docstring
# ("Specifies how to treat concurrent executions of a Job. Defaults to Allow.") plus the
# provider's own Example Usage block, which exercises `concurrency_policy = "Replace"` —
# confirming Allow/Forbid/Replace as the three legal upstream Kubernetes CronJob values. This
# module bakes in `optional(string, "Allow")` with a validation block naming all three.
# 3. `starting_deadline_seconds` (Number, Optional) — confirmed no baked-in Default/Computed
# behavior in the docstring (unlike failed/successful_jobs_history_limit below); this module
# defaults it `null` (no deadline) and validates > 0 when set, matching the
# active_deadline_seconds precedent in terraform-kubernetes-job.
# 4. `suspend` (Boolean, Optional) — confirmed "Defaults to false" in the live docstring. Baked in
# explicitly per this suite's convention of baking in explicit defaults.
# 5. `successful_jobs_history_limit` (Number, Optional) — confirmed "Defaults to 3" in the live
# docstring — this is a genuine provider/upstream-documented default (not an empirical-only
# finding the way terraform-kubernetes-job's `completions` default was). Baked in explicitly.
# 6. `failed_jobs_history_limit` (Number, Optional) — confirmed "Defaults to 1" in the live
# docstring, same category as #5. Baked in explicitly.
# 7. `timezone` (String, Optional) — CONFIRMED PRESENT in the live schema
# ("The time zone for the given schedule. If not specified, this will rely on the time zone of
# the kube-controller-manager process.") but NOT called out in this module's original scaffold
# note. This is a genuine field this module exposes that the scaffold note omitted — flagged for
# human review in the authoring record. Given this library's regulated financial-services
# context, leaving a scheduled batch workload's timezone implicit (dependent on the
# kube-controller-manager process's local timezone, which is a cluster-operator concern outside
# any caller's control) is a correctness risk worth a caller-facing knob. Optional, default
# `null` (falls through to the cluster's kube-controller-manager timezone, matching upstream
# behavor) — no closed enum exists to validate against (IANA timezone database), so this is typed
# a plain string with no validation block, same "type system catches gross errors only" category
# as `schedule`.
# 8. `timeouts` on this resource is CONFIRMED DIFFERENT from terraform-kubernetes-job's timeouts block:
# the live schema for kubernetes_cron_job_v1 declares ONLY `delete` (String, Optional) under
# `timeouts` — there is no `create`/`update` pair the way kubernetes_job_v1 has. This makes
# sense given a CronJob has no single "completion" to wait for the way a Job's
# `wait_for_completion` does — there is no `wait_for_completion`-equivalent argument on this
# resource at all (confirmed absent from the schema's Optional list), so this module does not
# expose one.
#
# DESIGN DECISION — the `job_template` object variable (see below): the calling prompt for this
# module asked for the Job-spec-level scalars (backoff_limit, ttl_seconds_after_finished,
# completion_mode, restart_policy, completions, parallelism, active_deadline_seconds) to be "mirrored
#... nested one level deeper under a `job_template` object," while separately asking for
# containers/init_containers/volumes to be reused "VERBATIM" from terraform-kubernetes-job (i.e., as
# their own flat top-level variables, unchanged in shape). This file reconciles both instructions by
# introducing ONE new object variable, `job_template`, that bundles only the seven Job-spec-level
# scalars named above, while containers/init_containers/volumes and every other Pod-spec-level
# variable (service_account_name, automount_service_account_token, dns_policy, tolerations,
# affinity, pod_security_context, etc.) remain flat top-level variables with names and shapes
# identical to terraform-kubernetes-job's. This is a deliberate scope boundary, not an oversight — see
# this module's README "Architecture Notes" for the full rationale a caller comparing the two
# modules' variable lists needs.
#
# ALSO DEFERRED FOR v1 (same rationale as terraform-kubernetes-job, confirmed present in the live schema
# at spec.job_template.spec): `manual_selector`/`selector` (footgun with no type-system safety rail —
# left entirely system-generated), `backoff_limit_per_index`/`max_failed_indexes` (Indexed-completion-
# mode-only per-index retry tuning, no named consumer yet), `pod_failure_policy` (large nested
# exit-code/pod-condition rule engine, no named consumer yet). The JobTemplateSpec's OWN
# ObjectMeta (`spec.job_template.metadata` — distinct from both this CronJob's own `metadata` and the
# Pod template's `spec.job_template.spec.template.metadata`) is also deliberately not exposed as a
# variable in v1: the live schema requires the block to be present (Min:1/Max:1) but every field
# inside it is optional, and the provider's own Example Usage renders it as a bare empty `metadata {}`
# block. main.tf renders it the same way. A caller who needs distinct labels/annotations on the Jobs
# this CronJob spawns (as opposed to on the Pods those Jobs create, which IS exposed via
# pod_template_labels/pod_template_annotations below) does not have a knob for that in v1 — flagged as
# a candidate v2 addition (`job_template_labels`/`job_template_annotations`) in this module's README.

variable "metadata" {
 description = <<-EOT
 Standard Kubernetes ObjectMeta for this CronJob (NOT the JobTemplateSpec's own metadata, and NOT
 the Pod template's metadata — see `pod_template_labels`/`pod_template_annotations` below). Shape:

 metadata = {
 name = string # required; cannot be updated per live schema docstring
 namespace = string # required; force-new
 labels = optional(map(string), {})
 annotations = optional(map(string), {})
 }

 Kubernetes-specific notes:
 - `name` and `namespace` are both effectively immutable — the live schema docstring for `name`
 reads "must be unique. Cannot be updated."; `namespace` moves are destroy+create for the same
 underlying-API reason as every other resource in this library.
 - `namespace` is a required field on this resource's own `metadata.namespace` API field, not a
 provider auth concern (see this suite's Authentication model convention). The recommended calling pattern
 feeds this from `terraform-kubernetes-namespace`'s `name` output.
 - The target namespace must already exist — this module does not create one, and `plan` cannot
 verify live cluster state, so a namespace that does not yet exist fails only at `apply`.
 - `labels`/`annotations` here apply to the CronJob object itself only.
 EOT

 type = object({
 name = string
 namespace = string
 labels = optional(map(string), {})
 annotations = optional(map(string), {})
 })

 nullable = false
}

# ---------------------------------------------------------------------------------------------
# CronJob-spec-level scalars — genuinely new surface over terraform-kubernetes-job. See file-level
# comment items 1-7 for the schema grounding behind each.
# ---------------------------------------------------------------------------------------------

variable "schedule" {
 description = <<-EOT
 spec.schedule — Cron format string, e.g. "0 * * * *" or "@hourly", specifying when Jobs are
 created and executed. Required; no default.

 SCHEMA NOTE THAT BITES: the live schema types this a plain string with no closed-enum semantics
 Terraform can validate against. The `validation` block below only confirms the value has the
 minimum-plausible shape (5 whitespace-separated fields, or a leading "@" macro like "@daily") —
 it cannot confirm the schedule is semantically valid cron syntax (e.g. "99 99 * * *" passes this
 validation and this module's `plan`, but is rejected by the Kubernetes API only at `apply` time).
 See this module's README Troubleshooting table.
 EOT

 type = string

 validation {
 condition = (can(regex("^@[A-Za-z]+$", var.schedule)) ||
 can(regex("^\\S+\\s+\\S+\\s+\\S+\\s+\\S+\\s+\\S+$", var.schedule)))
 error_message = "schedule must be either a leading-\"@\" macro (e.g. \"@hourly\", \"@daily\") or a standard 5-field cron expression (whitespace-separated minute hour day-of-month month day-of-week fields, e.g. \"0 * * * *\"). This is a syntax-shape check only — Terraform cannot validate cron semantics; an invalid-but-plausible schedule (e.g. \"99 99 * * *\") still plans clean and is rejected by the Kubernetes API only at apply time."
 }
}

variable "concurrency_policy" {
 description = <<-EOT
 spec.concurrency_policy — how to treat concurrent executions of a Job. Confirmed a closed
 three-value enum via the live docstring plus the provider's own Example Usage (which exercises
 `"Replace"`): "Allow" (default) permits concurrent Jobs; "Forbid" skips a new Job if the previous
 one is still running; "Replace" cancels the still-running Job and starts a new one. Defaults
 `"Allow"` per the live docstring ("Defaults to Allow").
 EOT

 type = string
 default = "Allow"

 nullable = false

 validation {
 condition = contains(["Allow", "Forbid", "Replace"], var.concurrency_policy)
 error_message = "concurrency_policy must be one of: \"Allow\", \"Forbid\", \"Replace\"."
 }
}

variable "starting_deadline_seconds" {
 description = <<-EOT
 spec.starting_deadline_seconds — optional deadline in seconds for starting a Job if it misses
 its scheduled time for any reason (e.g. controller downtime); missed executions past this
 deadline are counted as failed.

 > ⚠️ EMPIRICALLY CONFIRMED PROVIDER QUIRK — READ BEFORE RELYING ON THE DEFAULT: this module's own
 > `terraform plan` sanity check (a bare CronJob with this field entirely absent from the HCL,
 > i.e. left at this variable's `null` default) rendered `starting_deadline_seconds = 0` in both
 > the human-readable plan AND the raw `terraform show -json` plan output — a concrete wire-level
 > `0`, not an omitted/absent attribute. This is the same category of provider-internal-not-
 > schema-declared coercion as terraform-kubernetes-job's `completions` finding, but materially more
 > dangerous here: in real Kubernetes semantics, `startingDeadlineSeconds: 0` gives the CronJob
 > controller a zero-second window to start each firing. Because reconciliation always takes some
 > nonzero time after the exact scheduled instant, a `0` value will cause the controller to treat
 > nearly every firing as having missed its deadline, silently skipping Job creation — a CronJob
 > that `plan`s and `apply`s cleanly but effectively never runs. This module cannot prevent the
 > provider from performing this coercion (it happens identically whether this variable is left
 > `null` or the caller sets it to a literal `0` — a real plan re-run confirmed an explicit
 > non-zero value, e.g. `300`, IS honored correctly, so the defect is specific to the
 > absent/null case, not to the field in general). Given this, a caller who genuinely wants "no
 > starting deadline" cannot reliably get that behavior on this pinned provider version — set an
 > explicit, generous value (e.g. `300`) rather than relying on `null`. This module keeps the
 > variable's default `null` rather than picking an arbitrary non-zero default on the caller's
 > behalf, since a silently-injected default value could mask the caller's actual intent just as
 > easily as the provider's own `0` coercion does — but every caller of this module should treat
 > "leave starting_deadline_seconds unset" as "this CronJob may never successfully fire," not as
 > "no deadline enforced." Flagged prominently in this module's README Troubleshooting table for
 > the same reason — this is a "plan and apply both succeed, workload silently never runs" class
 > of failure, one Terraform's plan output does not surface unless a human actually reads the
 > rendered `starting_deadline_seconds` line.
 EOT

 type = number
 default = null

 validation {
 condition = var.starting_deadline_seconds == null || var.starting_deadline_seconds > 0
 error_message = "starting_deadline_seconds, when set, must be a positive integer. Note: leaving this field unset does NOT reliably mean \"no deadline\" on this pinned provider version — see this variable's description for an empirically-confirmed provider quirk that renders an absent value as a literal 0."
 }
}

variable "suspend" {
 description = <<-EOT
 spec.suspend — when true, the controller suspends subsequent scheduled executions; it does not
 affect already-started executions. Confirmed "Defaults to false" in the live docstring. This
 module keeps that default explicit per this suite's convention of baking in explicit defaults.
 EOT

 type = bool
 default = false

 nullable = false
}

variable "successful_jobs_history_limit" {
 description = <<-EOT
 spec.successful_jobs_history_limit — number of successfully completed Jobs to retain for audit/
 troubleshooting purposes. Confirmed "Defaults to 3" in the live docstring — a genuine
 provider-documented default (not an empirical-only finding), baked in explicitly.
 EOT

 type = number
 default = 3

 nullable = false

 validation {
 condition = var.successful_jobs_history_limit >= 0
 error_message = "successful_jobs_history_limit must be >= 0."
 }
}

variable "failed_jobs_history_limit" {
 description = <<-EOT
 spec.failed_jobs_history_limit — number of failed Jobs to retain for audit/troubleshooting
 purposes. Confirmed "Defaults to 1" in the live docstring, plus the docstring's own note that
 this field is "a pointer to distinguish between explicit zero and not specified" upstream — this
 module renders it explicitly either way (see main.tf), so that distinction is moot at this
 module's interface. Baked in explicitly, matching the confirmed default.
 EOT

 type = number
 default = 1

 nullable = false

 validation {
 condition = var.failed_jobs_history_limit >= 0
 error_message = "failed_jobs_history_limit must be >= 0."
 }
}

variable "timezone" {
 description = <<-EOT
 spec.timezone — the IANA time zone (e.g. "America/Chicago", "Etc/UTC") this schedule is
 evaluated in. CONFIRMED PRESENT in the live schema ("If not specified, this will rely on the time
 zone of the kube-controller-manager process") but not called out in this module's original
 scaffold note — added here after independent schema verification, since leaving a scheduled batch
 workload's effective timezone dependent on an unstated cluster-operator setting is a correctness
 risk this library's regulated context warrants a caller-facing knob for. Optional; default `null`
 (falls through to the cluster's kube-controller-manager timezone). No IANA-timezone-name
 validation block exists here — there is no practical closed enum to validate against, so an
 invalid value is, like `schedule`, a "plan succeeds, apply fails" risk.
 EOT

 type = string
 default = null
}

# ---------------------------------------------------------------------------------------------
# job_template — bundles ONLY the Job-spec-level scalars (spec.job_template.spec.*), mirroring
# terraform-kubernetes-job's equivalent flat variables one level deeper, per this module's calling
# prompt. Pod-template-level variables (containers, init_containers, volumes, and every Pod-spec
# scalar) stay flat top-level variables below, verbatim from terraform-kubernetes-job — see the
# file-level "DESIGN DECISION" comment for the full rationale.
# ---------------------------------------------------------------------------------------------

variable "job_template" {
 description = <<-EOT
 Job-spec-level scalars nested under spec.job_template.spec, one level deeper than
 terraform-kubernetes-job's equivalent flat variables (backoff_limit, completions, parallelism,
 active_deadline_seconds, ttl_seconds_after_finished, completion_mode) plus restart_policy (which
 is technically a Pod-spec field but is grouped here per this module's design). Shape:

 job_template = {
 backoff_limit = optional(number, 6)
 completions = optional(number, 1)
 parallelism = optional(number, 1)
 active_deadline_seconds = optional(number)
 ttl_seconds_after_finished = optional(number)
 completion_mode = optional(string, "NonIndexed")
 restart_policy = optional(string, "OnFailure")
 }

 Field-by-field grounding (identical reasoning to terraform-kubernetes-job's flat equivalents — the
 underlying JobSpec Go struct is shared between kubernetes_job_v1 and
 kubernetes_cron_job_v1.spec.job_template.spec):

 - `backoff_limit`: live docstring "Defaults to 6" (upstream-API-level default, no
 Computed/Default key in the schema) — baked in explicitly.
 - `completions`: live docstring claims "nil means any pod's success signals the job's success,"
 but terraform-kubernetes-job's own plan sanity check EMPIRICALLY found the provider coerces an
 absent/null completions to a concrete `1` regardless of that docstring's claim, on this same
 pinned provider version. This module bakes in that empirically-corrected default (`1`) rather
 than the naive docstring-implied `null`. This module's own plan sanity check re-confirms the
 identical behavior on the CronJob's nested job_template.spec.completions (see this module's
 authoring record / README Testing section).
 - `parallelism`: no schema-declared default, but the upstream Kubernetes API defaults this to 1
 when absent — baked in explicitly per this suite's convention of baking in explicit defaults.
 - `active_deadline_seconds`: no upstream API-level default exists; default `null`. Note this
 module exposes only the JobSpec-level active_deadline_seconds (spec.job_template.spec.
 active_deadline_seconds) — the schema also declares an identically-documented, separate
 Pod-spec-level active_deadline_seconds (spec.job_template.spec.template.spec.
 active_deadline_seconds), which terraform-kubernetes-job likewise does not expose as a distinct
 variable. This mirrors that precedent rather than introducing a second, redundant knob.
 - `ttl_seconds_after_finished`: the live schema types the wire field STRING (to distinguish an
 explicit "0" from "unset"); this variable stays `number` for caller ergonomics and main.tf
 force-casts with tostring() only when non-null. Default `null` — a CronJob's spawned Jobs are
 never automatically garbage-collected after finishing unless set.
 - `completion_mode`: documented default "NonIndexed" — baked in and always rendered explicitly.
 - `restart_policy`: the Kubernetes API server rejects "Always" on a Job's Pod template (a Job's
 Pods must eventually stop being retried in place) — this applies identically here, since each
 CronJob firing creates a real kubernetes_job_v1-equivalent Job under the hood. Closed
 OnFailure|Never enum, default "OnFailure".

 This suite's hard requirement (workload domain): resources.requests/resources.limits on every
 container in `containers`/`init_containers` (below) remain REQUIRED regardless of these
 job_template scalars — this object variable does not touch that requirement.
 EOT

 type = object({
 backoff_limit = optional(number, 6)
 completions = optional(number, 1)
 parallelism = optional(number, 1)
 active_deadline_seconds = optional(number)
 ttl_seconds_after_finished = optional(number)
 completion_mode = optional(string, "NonIndexed")
 restart_policy = optional(string, "OnFailure")
 })

 default = {}
 nullable = false

 validation {
 condition = var.job_template.backoff_limit >= 0
 error_message = "job_template.backoff_limit must be >= 0."
 }

 validation {
 condition = var.job_template.completions >= 1
 error_message = "job_template.completions must be >= 1."
 }

 validation {
 condition = var.job_template.parallelism >= 0
 error_message = "job_template.parallelism must be >= 0."
 }

 validation {
 condition = var.job_template.active_deadline_seconds == null || var.job_template.active_deadline_seconds > 0
 error_message = "job_template.active_deadline_seconds, when set, must be a positive integer — the live schema docstring requires \"Value must be a positive integer.\""
 }

 validation {
 condition = var.job_template.ttl_seconds_after_finished == null || var.job_template.ttl_seconds_after_finished >= 0
 error_message = "job_template.ttl_seconds_after_finished, when set, must be >= 0."
 }

 validation {
 condition = contains(["NonIndexed", "Indexed"], var.job_template.completion_mode)
 error_message = "job_template.completion_mode must be one of: \"NonIndexed\", \"Indexed\"."
 }

 validation {
 condition = contains(["OnFailure", "Never"], var.job_template.restart_policy)
 error_message = "job_template.restart_policy must be one of: \"OnFailure\", \"Never\" — \"Always\" is rejected by the Kubernetes API for a Job's Pod template (each CronJob firing creates a real Job, so this restriction applies identically to terraform-kubernetes-job)."
 }
}

variable "pod_template_labels" {
 description = <<-EOT
 Labels applied to the Pod template's metadata (`spec.job_template.spec.template.metadata.labels`).
 Like terraform-kubernetes-job, this module has no caller-facing `selector_labels` to merge against —
 `spec.job_template.spec.selector` and pod-label generation are left entirely system-managed (this
 module does not expose `manual_selector`; see the file-level comment). Defaults to an empty map.
 EOT

 type = map(string)
 default = {}

 nullable = false
}

variable "pod_template_annotations" {
 description = "Annotations applied to the Pod template's metadata (`spec.job_template.spec.template.metadata.annotations`) — e.g. a checksum annotation for a mounted ConfigMap/Secret. Defaults to an empty map."
 type = map(string)
 default = {}

 nullable = false
}

# ---------------------------------------------------------------------------------------------
# Pod template — containers / init_containers / volumes
# Reused VERBATIM from terraform-kubernetes-job's variables.tf (itself reused verbatim from
# terraform-kubernetes-deployment) — see the file-level comment. Rendered one level deeper in main.tf
# (spec.job_template.spec.template.spec) but the variable shape here is byte-for-byte identical.
# ---------------------------------------------------------------------------------------------

variable "containers" {
 description = <<-EOT
 Containers for the Pod template, keyed by CONTAINER NAME (the map key — never repeated as an
 attribute inside the object; main.tf renders `name = each.key`). At least one entry is required
 — a Pod with zero containers is rejected by the Kubernetes API.

 Per-entry shape:

 containers = {
 <container_name> = {
 image = string # required
 command = optional(list(string))
 args = optional(list(string))
 working_dir = optional(string)
 image_pull_policy = optional(string, "IfNotPresent") # Always|IfNotPresent|Never
 tty = optional(bool, false)
 stdin = optional(bool, false)
 stdin_once = optional(bool, false)
 termination_message_path = optional(string)
 termination_message_policy = optional(string) # File|FallbackToLogsOnError
 restart_policy = optional(string) # only "Always" is legal (native sidecar init containers); null otherwise

 resources = { # REQUIRED — see below
 requests = { cpu = optional(string), memory = optional(string), ephemeral_storage = optional(string) }
 limits = { cpu = optional(string), memory = optional(string), ephemeral_storage = optional(string) }
 }

 security_context = optional({ # container-level; see pod_security_context for the Pod-level block
 run_as_non_root = optional(bool, true)
 allow_privilege_escalation = optional(bool, false)
 read_only_root_filesystem = optional(bool, true)
 privileged = optional(bool, false)
 run_as_user = optional(string)
 run_as_group = optional(string)
 capabilities = optional({ add = optional(list(string), []), drop = optional(list(string), ["ALL"]) }, { drop = ["ALL"] })
 seccomp_profile = optional({ type = optional(string, "RuntimeDefault"), localhost_profile = optional(string) }, {})
 se_linux_options = optional({ level = optional(string), role = optional(string), type = optional(string), user = optional(string) })
 }, {})

 env = optional(map(object({ # keyed by env var name
 value = optional(string)
 value_from = optional(object({
 config_map_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 secret_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 field_ref = optional(object({ field_path = string, api_version = optional(string) }))
 resource_field_ref = optional(object({ resource = string, container_name = optional(string), divisor = optional(string) }))
 }))
 })), {})

 env_from = optional(list(object({ # order-sensitive; stays a list — see file-level comment
 prefix = optional(string)
 config_map_ref = optional(object({ name = string, optional = optional(bool) }))
 secret_ref = optional(object({ name = string, optional = optional(bool) }))
 })), [])

 ports = optional(map(object({ # keyed by logical port name; main.tf renders name = each.key
 container_port = number
 protocol = optional(string, "TCP")
 host_port = optional(number)
 host_ip = optional(string)
 })), {})

 volume_mounts = optional(map(object({ # keyed by mount_path (the API's real per-container uniqueness key)
 name = string # references a key in var.volumes
 sub_path = optional(string)
 sub_path_expr = optional(string)
 read_only = optional(bool, false)
 mount_propagation = optional(string)
 })), {})

 volume_devices = optional(map(object({ # keyed by device_path
 name = string # references a key in var.volumes
 })), {})

 liveness_probe = optional(<probe object — see below>)
 readiness_probe = optional(<probe object — see below>)
 startup_probe = optional(<probe object — see below>)
 lifecycle = optional(<lifecycle object — see below>)
 }
 }

 Probe object shape (identical for liveness_probe/readiness_probe/startup_probe):

 {
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional({ command = list(string) })
 http_get = optional({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) })
 tcp_socket = optional({ port = string })
 grpc = optional({ port = number, service = optional(string) })
 }

 Lifecycle object shape:

 {
 post_start = optional({ exec = optional({command=list(string)}), http_get = optional({...same as probe http_get...}), tcp_socket = optional({port=string}) })
 pre_stop = optional({ exec = optional({command=list(string)}), http_get = optional({...same as probe http_get...}), tcp_socket = optional({port=string}) })
 }

 This suite's hard requirement — `resources.requests` and `resources.limits` are REQUIRED object
 fields on every container (no `optional()` wrapper on the outer `resources` key, and no default):
 unbounded workloads are a shared-cluster stability risk, not a caller toggle. The `validation`
 block below additionally requires `cpu` AND `memory` to be non-null in BOTH `requests` and
 `limits` for every container — a structurally-present-but-empty `resources = { requests = {},
 limits = {} }` would satisfy the type system alone but not the actual intent of this rule, so the
 validation closes that gap. `ephemeral_storage` remains optional in both, since it is not the
 dimension this suite's requirement is aimed at.

 Secure-by-default per this suite's convention: `security_context.run_as_non_root` defaults `true`,
 `allow_privilege_escalation` defaults `false`, `read_only_root_filesystem` defaults `true`,
 `privileged` defaults `false` (explicit, not relied upon from the — already-safe — upstream
 default), and `capabilities.drop` defaults `["ALL"]`. A caller running an image that genuinely
 needs root, a writable root filesystem, or Linux capabilities must set those fields explicitly —
 the empty call produces the locked-down container.

 `image_pull_policy` defaults `"IfNotPresent"` per this suite's convention of baking in explicit defaults, rather than relying on the
 upstream Always-if-:latest/IfNotPresent-otherwise inference.
 EOT

 type = map(object({
 image = string
 command = optional(list(string))
 args = optional(list(string))
 working_dir = optional(string)
 image_pull_policy = optional(string, "IfNotPresent")
 tty = optional(bool, false)
 stdin = optional(bool, false)
 stdin_once = optional(bool, false)
 termination_message_path = optional(string)
 termination_message_policy = optional(string)
 restart_policy = optional(string)

 resources = object({
 requests = object({
 cpu = optional(string)
 memory = optional(string)
 ephemeral_storage = optional(string)
 })
 limits = object({
 cpu = optional(string)
 memory = optional(string)
 ephemeral_storage = optional(string)
 })
 })

 security_context = optional(object({
 run_as_non_root = optional(bool, true)
 allow_privilege_escalation = optional(bool, false)
 read_only_root_filesystem = optional(bool, true)
 privileged = optional(bool, false)
 run_as_user = optional(string)
 run_as_group = optional(string)
 capabilities = optional(object({
 add = optional(list(string), [])
 drop = optional(list(string), ["ALL"])
 }), { drop = ["ALL"] })
 seccomp_profile = optional(object({
 type = optional(string, "RuntimeDefault")
 localhost_profile = optional(string)
 }), {})
 se_linux_options = optional(object({
 level = optional(string)
 role = optional(string)
 type = optional(string)
 user = optional(string)
 }))
 }), {})

 env = optional(map(object({
 value = optional(string)
 value_from = optional(object({
 config_map_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 secret_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 field_ref = optional(object({ field_path = string, api_version = optional(string) }))
 resource_field_ref = optional(object({ resource = string, container_name = optional(string), divisor = optional(string) }))
 }))
 })), {})

 env_from = optional(list(object({
 prefix = optional(string)
 config_map_ref = optional(object({ name = string, optional = optional(bool) }))
 secret_ref = optional(object({ name = string, optional = optional(bool) }))
 })), [])

 ports = optional(map(object({
 container_port = number
 protocol = optional(string, "TCP")
 host_port = optional(number)
 host_ip = optional(string)
 })), {})

 volume_mounts = optional(map(object({
 name = string
 sub_path = optional(string)
 sub_path_expr = optional(string)
 read_only = optional(bool, false)
 mount_propagation = optional(string)
 })), {})

 volume_devices = optional(map(object({
 name = string
 })), {})

 liveness_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 readiness_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 startup_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 lifecycle = optional(object({
 post_start = optional(object({
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 }))
 pre_stop = optional(object({
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 }))
 }))
 }))

 nullable = false

 validation {
 condition = length(var.containers) > 0
 error_message = "containers must contain at least one entry — a Pod template with zero containers is rejected by the Kubernetes API."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers:
 c.resources.requests.cpu != null && c.resources.requests.memory != null &&
 c.resources.limits.cpu != null && c.resources.limits.memory != null
 ])
 error_message = "Every entry in containers must set resources.requests.cpu, resources.requests.memory, resources.limits.cpu, and resources.limits.memory — unbounded workloads are a hard requirement in this shared-cluster library, not a toggle."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers: contains(["Always", "IfNotPresent", "Never"], c.image_pull_policy)
 ])
 error_message = "containers.<key>.image_pull_policy must be one of: \"Always\", \"IfNotPresent\", \"Never\"."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers: c.restart_policy == null || c.restart_policy == "Always"
 ])
 error_message = "containers.<key>.restart_policy, when set, must be \"Always\" — this is the only legal value on a regular container (the native-sidecar restartPolicy feature); leave it null for the normal case."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers:
 c.termination_message_policy == null || contains(["File", "FallbackToLogsOnError"], c.termination_message_policy)
 ])
 error_message = "containers.<key>.termination_message_policy, when set, must be one of: \"File\", \"FallbackToLogsOnError\"."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers: alltrue([
 for ek, ev in c.env: ev.value == null || ev.value_from == null
 ])
 ])
 error_message = "containers.<key>.env.<name> must not set both value and value_from — the Kubernetes API accepts only one per environment variable."
 }

 validation {
 condition = alltrue([
 for k, c in var.containers: alltrue([
 for ei in c.env_from: (ei.config_map_ref != null) != (ei.secret_ref != null)
 ])
 ])
 error_message = "Every entry in containers.<key>.env_from must set exactly one of config_map_ref or secret_ref."
 }
}

variable "init_containers" {
 description = <<-EOT
 Init containers for the Pod template, keyed by CONTAINER NAME — identical object shape to
 `containers` (the live schema mirrors the container schema 1:1 for init containers, including
 probes and lifecycle hooks for the native-sidecar `restart_policy = "Always"` case). Defaults to
 an empty map; most CronJobs have none.

 Kubernetes-specific notes:
 - Init containers run to completion, in the map's rendered order, before any regular container
 starts — UNLESS `restart_policy = "Always"` is set on an entry (native sidecar).
 - The same `resources.requests`/`resources.limits` hard-requirement validation applied to
 `containers` applies here too.
 EOT

 type = map(object({
 image = string
 command = optional(list(string))
 args = optional(list(string))
 working_dir = optional(string)
 image_pull_policy = optional(string, "IfNotPresent")
 tty = optional(bool, false)
 stdin = optional(bool, false)
 stdin_once = optional(bool, false)
 termination_message_path = optional(string)
 termination_message_policy = optional(string)
 restart_policy = optional(string)

 resources = object({
 requests = object({
 cpu = optional(string)
 memory = optional(string)
 ephemeral_storage = optional(string)
 })
 limits = object({
 cpu = optional(string)
 memory = optional(string)
 ephemeral_storage = optional(string)
 })
 })

 security_context = optional(object({
 run_as_non_root = optional(bool, true)
 allow_privilege_escalation = optional(bool, false)
 read_only_root_filesystem = optional(bool, true)
 privileged = optional(bool, false)
 run_as_user = optional(string)
 run_as_group = optional(string)
 capabilities = optional(object({
 add = optional(list(string), [])
 drop = optional(list(string), ["ALL"])
 }), { drop = ["ALL"] })
 seccomp_profile = optional(object({
 type = optional(string, "RuntimeDefault")
 localhost_profile = optional(string)
 }), {})
 se_linux_options = optional(object({
 level = optional(string)
 role = optional(string)
 type = optional(string)
 user = optional(string)
 }))
 }), {})

 env = optional(map(object({
 value = optional(string)
 value_from = optional(object({
 config_map_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 secret_key_ref = optional(object({ name = string, key = string, optional = optional(bool) }))
 field_ref = optional(object({ field_path = string, api_version = optional(string) }))
 resource_field_ref = optional(object({ resource = string, container_name = optional(string), divisor = optional(string) }))
 }))
 })), {})

 env_from = optional(list(object({
 prefix = optional(string)
 config_map_ref = optional(object({ name = string, optional = optional(bool) }))
 secret_ref = optional(object({ name = string, optional = optional(bool) }))
 })), [])

 ports = optional(map(object({
 container_port = number
 protocol = optional(string, "TCP")
 host_port = optional(number)
 host_ip = optional(string)
 })), {})

 volume_mounts = optional(map(object({
 name = string
 sub_path = optional(string)
 sub_path_expr = optional(string)
 read_only = optional(bool, false)
 mount_propagation = optional(string)
 })), {})

 volume_devices = optional(map(object({
 name = string
 })), {})

 liveness_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 readiness_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 startup_probe = optional(object({
 initial_delay_seconds = optional(number)
 period_seconds = optional(number, 10)
 timeout_seconds = optional(number, 1)
 success_threshold = optional(number, 1)
 failure_threshold = optional(number, 3)
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 grpc = optional(object({ port = number, service = optional(string) }))
 }))

 lifecycle = optional(object({
 post_start = optional(object({
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 }))
 pre_stop = optional(object({
 exec = optional(object({ command = list(string) }))
 http_get = optional(object({ path = optional(string, "/"), port = string, host = optional(string), scheme = optional(string, "HTTP"), http_headers = optional(map(string), {}) }))
 tcp_socket = optional(object({ port = string }))
 }))
 }))
 }))

 default = {}
 nullable = false

 validation {
 condition = alltrue([
 for k, c in var.init_containers:
 c.resources.requests.cpu != null && c.resources.requests.memory != null &&
 c.resources.limits.cpu != null && c.resources.limits.memory != null
 ])
 error_message = "Every entry in init_containers must set resources.requests.cpu, resources.requests.memory, resources.limits.cpu, and resources.limits.memory — unbounded workloads are a hard requirement in this shared-cluster library, not a toggle."
 }

 validation {
 condition = alltrue([
 for k, c in var.init_containers: contains(["Always", "IfNotPresent", "Never"], c.image_pull_policy)
 ])
 error_message = "init_containers.<key>.image_pull_policy must be one of: \"Always\", \"IfNotPresent\", \"Never\"."
 }

 validation {
 condition = alltrue([
 for k, c in var.init_containers: c.restart_policy == null || c.restart_policy == "Always"
 ])
 error_message = "init_containers.<key>.restart_policy, when set, must be \"Always\" — the only legal value (the native-sidecar restartPolicy feature); leave it null for a normal run-to-completion init container."
 }

 validation {
 condition = alltrue([
 for k, c in var.init_containers: alltrue([
 for ei in c.env_from: (ei.config_map_ref != null) != (ei.secret_ref != null)
 ])
 ])
 error_message = "Every entry in init_containers.<key>.env_from must set exactly one of config_map_ref or secret_ref."
 }
}

variable "volumes" {
 description = <<-EOT
 Volumes for the Pod template, keyed by VOLUME NAME (the map key — main.tf renders `name =
 each.key`). Referenced by `containers.<key>.volume_mounts.<mount_path>.name` /
 `volume_devices.<device_path>.name`. Defaults to an empty map.

 Per-entry shape — exactly one of the five source blocks must be set:

 volumes = {
 <volume_name> = {
 config_map = optional({
 name = string # ConfigMap's metadata.name
 optional = optional(bool, false)
 default_mode = optional(string)
 items = optional(map(object({ path = optional(string), mode = optional(string) })), {}) # map key = source key inside the ConfigMap
 })
 secret = optional({
 secret_name = string # Secret's metadata.name
 optional = optional(bool, false)
 default_mode = optional(string)
 items = optional(map(object({ path = optional(string), mode = optional(string) })), {})
 })
 empty_dir = optional({
 medium = optional(string) # "" | "Memory"
 size_limit = optional(string)
 })
 persistent_volume_claim = optional({
 claim_name = string
 read_only = optional(bool, false)
 })
 host_path = optional({
 path = string
 type = optional(string) # "" | Directory | DirectoryOrCreate | File | FileOrCreate | Socket | CharDevice | BlockDevice
 })
 }
 }

 Kubernetes-specific notes:
 - `config_map.name` / `secret.secret_name` / `persistent_volume_claim.claim_name` reference
 sibling-created objects by name only — this module never creates them. Recommended calling
 pattern feeds these from `terraform-kubernetes-config-map`'s / `terraform-kubernetes-secret`'s /
 `terraform-kubernetes-persistent-volume-claim`'s `name` output.

 > 🔒 `host_path` mounts a path from the *node's* filesystem into the container — the one volume
 > source here with genuine security implications (see terraform-kubernetes-deployment's variables.tf
 > for the full writeup of this exact tradeoff; reproduced there, not duplicated here).
 EOT

 type = map(object({
 config_map = optional(object({
 name = string
 optional = optional(bool, false)
 default_mode = optional(string)
 items = optional(map(object({
 path = optional(string)
 mode = optional(string)
 })), {})
 }))
 secret = optional(object({
 secret_name = string
 optional = optional(bool, false)
 default_mode = optional(string)
 items = optional(map(object({
 path = optional(string)
 mode = optional(string)
 })), {})
 }))
 empty_dir = optional(object({
 medium = optional(string)
 size_limit = optional(string)
 }))
 persistent_volume_claim = optional(object({
 claim_name = string
 read_only = optional(bool, false)
 }))
 host_path = optional(object({
 path = string
 type = optional(string)
 }))
 }))

 default = {}
 nullable = false

 validation {
 condition = alltrue([
 for k, v in var.volumes:
 length(compact([
 v.config_map == null ? null: "x",
 v.secret == null ? null: "x",
 v.empty_dir == null ? null: "x",
 v.persistent_volume_claim == null ? null: "x",
 v.host_path == null ? null: "x",
 ])) == 1
 ])
 error_message = "Every entry in volumes must set exactly one of: config_map, secret, empty_dir, persistent_volume_claim, host_path."
 }

 validation {
 condition = alltrue([
 for k, v in var.volumes:
 v.empty_dir == null || v.empty_dir.medium == null || contains(["", "Memory"], v.empty_dir.medium)
 ])
 error_message = "volumes.<key>.empty_dir.medium, when set, must be \"\" or \"Memory\"."
 }
}

# ---------------------------------------------------------------------------------------------
# Pod spec — scalars, identity, placement, and the two security_context levels
# (unchanged from terraform-kubernetes-job / terraform-kubernetes-deployment — confirmed byte-for-byte
# identical schema at spec.job_template.spec.template.spec)
# ---------------------------------------------------------------------------------------------

variable "service_account_name" {
 description = <<-EOT
 spec.job_template.spec.template.spec.service_account_name — the ServiceAccount this CronJob's
 Pods run as. Optional (null means the namespace's `default` ServiceAccount). This module does
 not create the ServiceAccount. The recommended calling pattern feeds this from
 `terraform-kubernetes-service-account`'s `name` output.
 EOT

 type = string
 default = null
}

variable "automount_service_account_token" {
 description = <<-EOT
 spec.job_template.spec.template.spec.automount_service_account_token — whether the
 ServiceAccount token is automounted into this CronJob's Pods. Defaults `false`, matching
 this suite's secure-defaults convention.

 Confirmed via the live schema that this attribute is declared identically (Optional Boolean, no
 Computed/Default) at this nesting depth as on kubernetes_job_v1/kubernetes_deployment_v1. Those
 modules' own plan sanity checks proved leaving the field unset does NOT fall through to the
 referenced ServiceAccount's own setting — the provider injects `true` regardless (a
 provider-internal behavior, not a Terraform-schema default). This module is modeled the same way:
 set explicitly, defaulting `false`, rather than left unset.
 EOT

 type = bool
 default = false

 nullable = false
}

variable "image_pull_secrets" {
 description = "Names of Secrets (type kubernetes.io/dockerconfigjson) used to pull container images, rendered as `spec.job_template.spec.template.spec.image_pull_secrets`. Defaults to an empty list."
 type = list(string)
 default = []

 nullable = false
}

variable "dns_policy" {
 description = "spec.job_template.spec.template.spec.dns_policy. Kubernetes default is \"ClusterFirst\"; this module keeps that default explicit."
 type = string
 default = "ClusterFirst"

 nullable = false

 validation {
 condition = contains(["ClusterFirst", "ClusterFirstWithHostNet", "Default", "None"], var.dns_policy)
 error_message = "dns_policy must be one of: \"ClusterFirst\", \"ClusterFirstWithHostNet\", \"Default\", \"None\"."
 }
}

variable "dns_config" {
 description = <<-EOT
 spec.job_template.spec.template.spec.dns_config — custom DNS settings, only rendered when
 non-null. Shape:

 dns_config = {
 nameservers = optional(list(string), [])
 searches = optional(list(string), [])
 options = optional(map(string), {}) # remodeled from the schema's option{name,value} list into a map keyed by name
 }
 EOT

 type = object({
 nameservers = optional(list(string), [])
 searches = optional(list(string), [])
 options = optional(map(string), {})
 })

 default = null
}

variable "node_selector" {
 description = "spec.job_template.spec.template.spec.node_selector — simple label-based node placement constraint. Defaults to an empty map (no constraint)."
 type = map(string)
 default = {}

 nullable = false
}

variable "termination_grace_period_seconds" {
 description = "spec.job_template.spec.template.spec.termination_grace_period_seconds. Kubernetes default is 30; this module keeps that default explicit."
 type = number
 default = 30

 nullable = false
}

variable "priority_class_name" {
 description = "spec.job_template.spec.template.spec.priority_class_name — references a PriorityClass by name only; this module never creates one. The recommended calling pattern feeds this from terraform-kubernetes-priority-class's name output. Optional; null means the cluster default priority."
 type = string
 default = null
}

variable "scheduler_name" {
 description = "spec.job_template.spec.template.spec.scheduler_name — names an alternate scheduler. Optional; null uses the cluster's default scheduler."
 type = string
 default = null
}

variable "runtime_class_name" {
 description = "spec.job_template.spec.template.spec.runtime_class_name — selects a container runtime configuration (e.g. gVisor, Kata). Optional; null uses the cluster default runtime. This is a cluster-side prerequisite Terraform cannot verify — see this module's SCOPE.md Kubernetes Prerequisites."
 type = string
 default = null
}

variable "hostname" {
 description = "spec.job_template.spec.template.spec.hostname — overrides the Pod's hostname. Optional."
 type = string
 default = null
}

variable "subdomain" {
 description = "spec.job_template.spec.template.spec.subdomain — combined with hostname and a headless Service to give the Pod a fully qualified DNS name. Optional."
 type = string
 default = null
}

variable "enable_service_links" {
 description = "spec.job_template.spec.template.spec.enable_service_links. Kubernetes' own default is true, which injects a SERVICE_HOST/SERVICE_PORT-style environment variable pair for every Service in the Pod's namespace into every container. This module defaults it false; a caller relying on legacy service-link env vars sets this true explicitly."
 type = bool
 default = false

 nullable = false
}

variable "share_process_namespace" {
 description = "spec.job_template.spec.template.spec.share_process_namespace — when true, all containers in the Pod share one process namespace. Kubernetes default is false; this module keeps that default explicit."
 type = bool
 default = false

 nullable = false
}

variable "host_aliases" {
 description = <<-EOT
 Additional /etc/hosts entries injected into the Pod, keyed by IP address. Shape:

 host_aliases = {
 "<ip>" = { hostnames = list(string) }
 }

 Defaults to an empty map.
 EOT

 type = map(object({
 hostnames = list(string)
 }))

 default = {}
 nullable = false
}

variable "readiness_gates" {
 description = "spec.job_template.spec.template.spec.readiness_gate condition types. A plain list of condition_type strings. Defaults to an empty list (no extra gates)."
 type = list(string)
 default = []

 nullable = false
}

variable "tolerations" {
 description = <<-EOT
 spec.job_template.spec.template.spec.toleration entries. No natural API-enforced uniqueness key
 across tolerations, so this stays a plain list. Shape per entry:

 {
 key = optional(string)
 operator = optional(string, "Equal") # "Equal" | "Exists"
 value = optional(string)
 effect = optional(string) # "" | NoSchedule | PreferNoSchedule | NoExecute
 toleration_seconds = optional(number)
 }

 Defaults to an empty list.
 EOT

 type = list(object({
 key = optional(string)
 operator = optional(string, "Equal")
 value = optional(string)
 effect = optional(string)
 toleration_seconds = optional(number)
 }))

 default = []
 nullable = false

 validation {
 condition = alltrue([for t in var.tolerations: contains(["Equal", "Exists"], t.operator)])
 error_message = "Every entry in tolerations must set operator to \"Equal\" or \"Exists\"."
 }

 validation {
 condition = alltrue([for t in var.tolerations: t.effect == null || contains(["", "NoSchedule", "PreferNoSchedule", "NoExecute"], t.effect)])
 error_message = "tolerations.<n>.effect, when set, must be \"\", \"NoSchedule\", \"PreferNoSchedule\", or \"NoExecute\"."
 }
}

variable "topology_spread_constraints" {
 description = <<-EOT
 spec.job_template.spec.template.spec.topology_spread_constraint entries — controls how Pods are
 spread across topology domains. No natural uniqueness key across entries, so this stays a plain
 list. Shape per entry:

 {
 max_skew = number
 topology_key = string
 when_unsatisfiable = string # DoNotSchedule | ScheduleAnyway
 min_domains = optional(number)
 node_affinity_policy = optional(string)
 node_taints_policy = optional(string)
 match_label_selector = optional(map(string), {})
 }

 Defaults to an empty list.
 EOT

 type = list(object({
 max_skew = number
 topology_key = string
 when_unsatisfiable = string
 min_domains = optional(number)
 node_affinity_policy = optional(string)
 node_taints_policy = optional(string)
 match_label_selector = optional(map(string), {})
 }))

 default = []
 nullable = false

 validation {
 condition = alltrue([for c in var.topology_spread_constraints: contains(["DoNotSchedule", "ScheduleAnyway"], c.when_unsatisfiable)])
 error_message = "Every entry in topology_spread_constraints must set when_unsatisfiable to \"DoNotSchedule\" or \"ScheduleAnyway\"."
 }
}

variable "node_affinity" {
 description = <<-EOT
 spec.job_template.spec.template.spec.affinity.node_affinity — equality-based node placement
 preferences/requirements. Only the `match_expressions` leaf path is modeled. Null (the default)
 omits the block entirely. Shape:

 {
 required = optional({
 node_selector_terms = list({ match_expressions = list({ key = string, operator = string, values = optional(list(string), []) }) })
 })
 preferred = optional(list({
 weight = number
 preference = { match_expressions = list({ key = string, operator = string, values = optional(list(string), []) }) }
 }), [])
 }
 EOT

 type = object({
 required = optional(object({
 node_selector_terms = list(object({
 match_expressions = list(object({
 key = string
 operator = string
 values = optional(list(string), [])
 }))
 }))
 }))
 preferred = optional(list(object({
 weight = number
 preference = object({
 match_expressions = list(object({
 key = string
 operator = string
 values = optional(list(string), [])
 }))
 })
 })), [])
 })

 default = null
}

variable "pod_affinity" {
 description = <<-EOT
 spec.job_template.spec.template.spec.affinity.pod_affinity — co-location preferences/
 requirements relative to other Pods' labels. Null (the default) omits the block entirely. Shape:

 {
 required = optional(list({ topology_key = string, namespaces = optional(list(string), []), label_selector = optional({ match_labels = map(string) }) }), [])
 preferred = optional(list({ weight = number, pod_affinity_term = { topology_key = string, namespaces = optional(list(string), []), label_selector = optional({ match_labels = map(string) }) } }), [])
 }
 EOT

 type = object({
 required = optional(list(object({
 topology_key = string
 namespaces = optional(list(string), [])
 label_selector = optional(object({
 match_labels = map(string)
 }))
 })), [])
 preferred = optional(list(object({
 weight = number
 pod_affinity_term = object({
 topology_key = string
 namespaces = optional(list(string), [])
 label_selector = optional(object({
 match_labels = map(string)
 }))
 })
 })), [])
 })

 default = null
}

variable "pod_anti_affinity" {
 description = "spec.job_template.spec.template.spec.affinity.pod_anti_affinity — identical shape to pod_affinity, used to spread Pods apart rather than co-locate them. Null (the default) omits the block entirely."

 type = object({
 required = optional(list(object({
 topology_key = string
 namespaces = optional(list(string), [])
 label_selector = optional(object({
 match_labels = map(string)
 }))
 })), [])
 preferred = optional(list(object({
 weight = number
 pod_affinity_term = object({
 topology_key = string
 namespaces = optional(list(string), [])
 label_selector = optional(object({
 match_labels = map(string)
 }))
 })
 })), [])
 })

 default = null
}

variable "pod_security_context" {
 description = <<-EOT
 spec.job_template.spec.template.spec.security_context — the Pod-LEVEL security context.
 Distinct from each container's own `security_context` by design. Shape:

 pod_security_context = {
 fs_group = optional(string)
 fs_group_change_policy = optional(string)
 run_as_group = optional(string)
 run_as_non_root = optional(bool, true)
 run_as_user = optional(string)
 supplemental_groups = optional(list(number), [])
 seccomp_profile = optional({ type = optional(string, "RuntimeDefault"), localhost_profile = optional(string) }, {})
 se_linux_options = optional({ level = optional(string), role = optional(string), type = optional(string), user = optional(string) })
 }
 EOT

 type = object({
 fs_group = optional(string)
 fs_group_change_policy = optional(string)
 run_as_group = optional(string)
 run_as_non_root = optional(bool, true)
 run_as_user = optional(string)
 supplemental_groups = optional(list(number), [])
 seccomp_profile = optional(object({
 type = optional(string, "RuntimeDefault")
 localhost_profile = optional(string)
 }), {})
 se_linux_options = optional(object({
 level = optional(string)
 role = optional(string)
 type = optional(string)
 user = optional(string)
 }))
 })

 default = {}
 nullable = false
}

variable "timeouts" {
 description = <<-EOT
 Optional per-operation timeout for this resource. CONFIRMED DIFFERENT from
 terraform-kubernetes-job's timeouts block: the live schema for kubernetes_cron_job_v1 declares ONLY
 `delete` (String, Optional) under `timeouts` — there is no `create`/`update` pair the way
 kubernetes_job_v1 has, and there is no `wait_for_completion`-equivalent top-level argument on this
 resource at all (a CronJob has no single "completion" state to wait for). Shape:

 timeouts = {
 delete = optional(string)
 }
 EOT

 type = object({
 delete = optional(string)
 })

 default = {}
 nullable = false
}
