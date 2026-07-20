# terraform-kubernetes-cron-job — main.tf
#
# kubernetes_cron_job_v1.this is the sole keystone resource for this composite module.
#
# Structural shape (confirmed against the live provider schema, providerDocID 12692173):
# kubernetes_cron_job_v1
# metadata {... } # this CronJob's own ObjectMeta
# spec {
# schedule / concurrency_policy / suspend / starting_deadline_seconds /
# successful_jobs_history_limit / failed_jobs_history_limit / timezone
# job_template {
# metadata {} # JobTemplateSpec's own ObjectMeta — deliberately
# # rendered empty/unexposed in v1, see variables.tf
# spec {
# backoff_limit / completions / parallelism / active_deadline_seconds /
# ttl_seconds_after_finished / completion_mode
# template {
# metadata { labels, annotations } # Pod template metadata
# spec {...full PodSpec, byte-for-byte identical to kubernetes_job_v1... }
# }
# }
# }
# }
# timeouts { delete } # CONFIRMED: delete only, no create/update
#
# Rendering conventions (see variables.tf's file-level comment for the full grounding):
# - `dynamic` blocks gate on `!= null` only for object-typed fields whose variable-level default is
# genuinely `null`. Object-typed fields whose default is `{}` always resolve to a real, non-null
# object, so those render as plain static nested blocks.
# - `container` and `init_container` render via two independently-written `dynamic` blocks with
# identical internal structure — copied verbatim from terraform-kubernetes-job's main.tf, since the
# live schema confirmed the Pod-template nesting is structurally identical one level deeper.
# - `resources.requests` / `resources.limits` drop any null-valued key rather than sending an
# explicit null through to the API.
# - `ttl_seconds_after_finished` is force-cast with `tostring()` only when non-null — the live
# schema types this field String at the wire level (see variables.tf's job_template description).
# - HARD GOTCHA — ASYMMETRIC MUTABILITY VERSUS terraform-kubernetes-job (documented in SCOPE.md and
# README Troubleshooting, NOT solved by a lifecycle block): a live Job's spec.template is
# immutable after creation, but THIS resource's spec.job_template IS mutable in place — it is a
# stamping template for future scheduled firings, not an already-instantiated Job. Updating
# containers/volumes/etc. here updates cleanly in place and takes effect on the NEXT scheduled
# firing; it does not retroactively change Jobs/Pods already spawned by prior firings.

resource "kubernetes_cron_job_v1" "this" {
 metadata {
 name = var.metadata.name
 namespace = var.metadata.namespace
 labels = var.metadata.labels
 annotations = var.metadata.annotations
 }

 spec {
 schedule = var.schedule
 timezone = var.timezone

 concurrency_policy = var.concurrency_policy
 # EMPIRICALLY CONFIRMED (this module's own plan sanity check, incl. raw `terraform show -json`
 # output): leaving this null does NOT omit the attribute — it renders a concrete wire-level `0`,
 # which Kubernetes treats as a zero-second starting deadline (every firing effectively missed).
 # See variables.tf's starting_deadline_seconds description for the full writeup. This module
 # cannot suppress the coercion at the HCL level — it happens identically for null vs. literal 0.
 starting_deadline_seconds = var.starting_deadline_seconds
 suspend = var.suspend
 successful_jobs_history_limit = var.successful_jobs_history_limit
 failed_jobs_history_limit = var.failed_jobs_history_limit

 job_template {
 # JobTemplateSpec's own ObjectMeta — required block per the live schema (Min:1/Max:1) but every
 # field inside it is optional; the provider's own Example Usage renders this bare, and this
 # module deliberately does not expose it as a variable in v1 (see variables.tf file-level
 # comment — candidate v2 addition: job_template_labels/job_template_annotations).
 metadata {}

 spec {
 # completions baked default 1 — mirrors terraform-kubernetes-job's empirically-confirmed finding
 # that the provider coerces an absent/null value to 1 regardless of the docstring's nil-means-
 # any-pod-signals-success claim (see variables.tf's job_template description).
 completions = var.job_template.completions
 parallelism = var.job_template.parallelism
 backoff_limit = var.job_template.backoff_limit
 active_deadline_seconds = var.job_template.active_deadline_seconds
 completion_mode = var.job_template.completion_mode

 # force-cast: spec.job_template.spec.ttl_seconds_after_finished is typed String upstream (same
 # wire-level quirk as kubernetes_job_v1.spec.ttl_seconds_after_finished). Rendered only when
 # non-null; leaving it null means Jobs spawned by this CronJob are never automatically
 # garbage-collected after finishing.
 ttl_seconds_after_finished = var.job_template.ttl_seconds_after_finished != null ? tostring(var.job_template.ttl_seconds_after_finished): null

 # spec.job_template.spec.selector / manual_selector are deliberately NOT exposed as variables
 # — see variables.tf's file-level comment. Every Job this CronJob spawns lets Kubernetes
 # generate its own unique Pod labels/selector rather than accepting caller-supplied values
 # with no safety rail.

 template {
 metadata {
 labels = var.pod_template_labels
 annotations = var.pod_template_annotations
 }

 spec {
 # --- pinned, not exposed as variables (per this suite's secure-defaults convention) ---
 host_network = false
 host_pid = false
 host_ipc = false

 # A CronJob's job_template creates a real Job under the hood, so the Kubernetes API
 # rejects "Always" here for the identical reason it does on terraform-kubernetes-job's Pod
 # template. See variables.tf's job_template.restart_policy validation.
 restart_policy = var.job_template.restart_policy

 # automount_service_account_token is set explicitly (default false) rather than left
 # unset — see variables.tf's automount_service_account_token description for the full
 # writeup (mirrors terraform-kubernetes-job/terraform-kubernetes-deployment's confirmed finding).
 automount_service_account_token = var.automount_service_account_token
 service_account_name = var.service_account_name

 dns_policy = var.dns_policy
 node_selector = var.node_selector
 termination_grace_period_seconds = var.termination_grace_period_seconds
 priority_class_name = var.priority_class_name
 scheduler_name = var.scheduler_name
 runtime_class_name = var.runtime_class_name
 hostname = var.hostname
 subdomain = var.subdomain
 enable_service_links = var.enable_service_links
 share_process_namespace = var.share_process_namespace

 dynamic "image_pull_secrets" {
 for_each = var.image_pull_secrets
 content {
 name = image_pull_secrets.value
 }
 }

 dynamic "dns_config" {
 for_each = var.dns_config != null ? [var.dns_config]: []
 content {
 nameservers = dns_config.value.nameservers
 searches = dns_config.value.searches

 dynamic "option" {
 for_each = dns_config.value.options
 content {
 name = option.key
 value = option.value
 }
 }
 }
 }

 dynamic "host_aliases" {
 for_each = var.host_aliases
 content {
 ip = host_aliases.key
 hostnames = host_aliases.value.hostnames
 }
 }

 dynamic "readiness_gate" {
 for_each = var.readiness_gates
 content {
 condition_type = readiness_gate.value
 }
 }

 dynamic "toleration" {
 for_each = var.tolerations
 content {
 key = toleration.value.key
 operator = toleration.value.operator
 value = toleration.value.value
 effect = toleration.value.effect
 toleration_seconds = toleration.value.toleration_seconds != null ? tostring(toleration.value.toleration_seconds): null
 }
 }

 dynamic "topology_spread_constraint" {
 for_each = var.topology_spread_constraints
 content {
 max_skew = topology_spread_constraint.value.max_skew
 topology_key = topology_spread_constraint.value.topology_key
 when_unsatisfiable = topology_spread_constraint.value.when_unsatisfiable
 min_domains = topology_spread_constraint.value.min_domains
 node_affinity_policy = topology_spread_constraint.value.node_affinity_policy
 node_taints_policy = topology_spread_constraint.value.node_taints_policy

 dynamic "label_selector" {
 for_each = length(topology_spread_constraint.value.match_label_selector) > 0 ? [topology_spread_constraint.value.match_label_selector]: []
 content {
 match_labels = label_selector.value
 }
 }
 }
 }

 dynamic "affinity" {
 for_each = (var.node_affinity != null || var.pod_affinity != null || var.pod_anti_affinity != null) ? [1]: []
 content {
 dynamic "node_affinity" {
 for_each = var.node_affinity != null ? [var.node_affinity]: []
 content {
 dynamic "required_during_scheduling_ignored_during_execution" {
 for_each = node_affinity.value.required != null ? [node_affinity.value.required]: []
 content {
 dynamic "node_selector_term" {
 for_each = required_during_scheduling_ignored_during_execution.value.node_selector_terms
 content {
 dynamic "match_expressions" {
 for_each = node_selector_term.value.match_expressions
 content {
 key = match_expressions.value.key
 operator = match_expressions.value.operator
 values = match_expressions.value.values
 }
 }
 }
 }
 }
 }

 dynamic "preferred_during_scheduling_ignored_during_execution" {
 for_each = node_affinity.value.preferred
 content {
 weight = preferred_during_scheduling_ignored_during_execution.value.weight
 preference {
 dynamic "match_expressions" {
 for_each = preferred_during_scheduling_ignored_during_execution.value.preference.match_expressions
 content {
 key = match_expressions.value.key
 operator = match_expressions.value.operator
 values = match_expressions.value.values
 }
 }
 }
 }
 }
 }
 }

 dynamic "pod_affinity" {
 for_each = var.pod_affinity != null ? [var.pod_affinity]: []
 content {
 dynamic "required_during_scheduling_ignored_during_execution" {
 for_each = pod_affinity.value.required
 content {
 topology_key = required_during_scheduling_ignored_during_execution.value.topology_key
 namespaces = required_during_scheduling_ignored_during_execution.value.namespaces

 dynamic "label_selector" {
 for_each = required_during_scheduling_ignored_during_execution.value.label_selector != null ? [required_during_scheduling_ignored_during_execution.value.label_selector]: []
 content {
 match_labels = label_selector.value.match_labels
 }
 }
 }
 }

 dynamic "preferred_during_scheduling_ignored_during_execution" {
 for_each = pod_affinity.value.preferred
 content {
 weight = preferred_during_scheduling_ignored_during_execution.value.weight
 pod_affinity_term {
 topology_key = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.topology_key
 namespaces = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.namespaces

 dynamic "label_selector" {
 for_each = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.label_selector != null ? [preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.label_selector]: []
 content {
 match_labels = label_selector.value.match_labels
 }
 }
 }
 }
 }
 }
 }

 dynamic "pod_anti_affinity" {
 for_each = var.pod_anti_affinity != null ? [var.pod_anti_affinity]: []
 content {
 dynamic "required_during_scheduling_ignored_during_execution" {
 for_each = pod_anti_affinity.value.required
 content {
 topology_key = required_during_scheduling_ignored_during_execution.value.topology_key
 namespaces = required_during_scheduling_ignored_during_execution.value.namespaces

 dynamic "label_selector" {
 for_each = required_during_scheduling_ignored_during_execution.value.label_selector != null ? [required_during_scheduling_ignored_during_execution.value.label_selector]: []
 content {
 match_labels = label_selector.value.match_labels
 }
 }
 }
 }

 dynamic "preferred_during_scheduling_ignored_during_execution" {
 for_each = pod_anti_affinity.value.preferred
 content {
 weight = preferred_during_scheduling_ignored_during_execution.value.weight
 pod_affinity_term {
 topology_key = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.topology_key
 namespaces = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.namespaces

 dynamic "label_selector" {
 for_each = preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.label_selector != null ? [preferred_during_scheduling_ignored_during_execution.value.pod_affinity_term.label_selector]: []
 content {
 match_labels = label_selector.value.match_labels
 }
 }
 }
 }
 }
 }
 }
 }
 }

 # Pod-level security_context — always rendered: var.pod_security_context's own default
 # ({}) resolves to a real object, never null. Distinct from each container's own
 # security_context.
 security_context {
 fs_group = var.pod_security_context.fs_group
 fs_group_change_policy = var.pod_security_context.fs_group_change_policy
 run_as_group = var.pod_security_context.run_as_group
 run_as_non_root = var.pod_security_context.run_as_non_root
 run_as_user = var.pod_security_context.run_as_user
 supplemental_groups = var.pod_security_context.supplemental_groups

 seccomp_profile {
 type = var.pod_security_context.seccomp_profile.type
 localhost_profile = var.pod_security_context.seccomp_profile.localhost_profile
 }

 dynamic "se_linux_options" {
 for_each = var.pod_security_context.se_linux_options != null ? [var.pod_security_context.se_linux_options]: []
 content {
 level = se_linux_options.value.level
 role = se_linux_options.value.role
 type = se_linux_options.value.type
 user = se_linux_options.value.user
 }
 }
 }

 # -----------------------------------------------------------------------------------------
 # containers — for_each map keyed by container name. Reused verbatim from
 # terraform-kubernetes-job's main.tf (schema confirmed byte-for-byte identical one level
 # deeper, at spec.job_template.spec.template.spec.container).
 # -----------------------------------------------------------------------------------------
 dynamic "container" {
 for_each = var.containers
 content {
 name = container.key
 image = container.value.image
 command = container.value.command
 args = container.value.args
 working_dir = container.value.working_dir
 image_pull_policy = container.value.image_pull_policy
 tty = container.value.tty
 stdin = container.value.stdin
 stdin_once = container.value.stdin_once
 termination_message_path = container.value.termination_message_path
 termination_message_policy = container.value.termination_message_policy
 restart_policy = container.value.restart_policy

 resources {
 requests = { for k, v in {
 cpu = container.value.resources.requests.cpu
 memory = container.value.resources.requests.memory
 "ephemeral-storage" = container.value.resources.requests.ephemeral_storage
 }: k => v if v != null }

 limits = { for k, v in {
 cpu = container.value.resources.limits.cpu
 memory = container.value.resources.limits.memory
 "ephemeral-storage" = container.value.resources.limits.ephemeral_storage
 }: k => v if v != null }
 }

 security_context {
 run_as_non_root = container.value.security_context.run_as_non_root
 allow_privilege_escalation = container.value.security_context.allow_privilege_escalation
 read_only_root_filesystem = container.value.security_context.read_only_root_filesystem
 privileged = container.value.security_context.privileged
 run_as_user = container.value.security_context.run_as_user
 run_as_group = container.value.security_context.run_as_group

 capabilities {
 add = container.value.security_context.capabilities.add
 drop = container.value.security_context.capabilities.drop
 }

 seccomp_profile {
 type = container.value.security_context.seccomp_profile.type
 localhost_profile = container.value.security_context.seccomp_profile.localhost_profile
 }

 dynamic "se_linux_options" {
 for_each = container.value.security_context.se_linux_options != null ? [container.value.security_context.se_linux_options]: []
 content {
 level = se_linux_options.value.level
 role = se_linux_options.value.role
 type = se_linux_options.value.type
 user = se_linux_options.value.user
 }
 }
 }

 dynamic "env" {
 for_each = container.value.env
 content {
 name = env.key
 value = env.value.value

 dynamic "value_from" {
 for_each = env.value.value_from != null ? [env.value.value_from]: []
 content {
 dynamic "config_map_key_ref" {
 for_each = value_from.value.config_map_key_ref != null ? [value_from.value.config_map_key_ref]: []
 content {
 name = config_map_key_ref.value.name
 key = config_map_key_ref.value.key
 optional = config_map_key_ref.value.optional
 }
 }

 dynamic "secret_key_ref" {
 for_each = value_from.value.secret_key_ref != null ? [value_from.value.secret_key_ref]: []
 content {
 name = secret_key_ref.value.name
 key = secret_key_ref.value.key
 optional = secret_key_ref.value.optional
 }
 }

 dynamic "field_ref" {
 for_each = value_from.value.field_ref != null ? [value_from.value.field_ref]: []
 content {
 field_path = field_ref.value.field_path
 api_version = field_ref.value.api_version
 }
 }

 dynamic "resource_field_ref" {
 for_each = value_from.value.resource_field_ref != null ? [value_from.value.resource_field_ref]: []
 content {
 resource = resource_field_ref.value.resource
 container_name = resource_field_ref.value.container_name
 divisor = resource_field_ref.value.divisor
 }
 }
 }
 }
 }
 }

 dynamic "env_from" {
 for_each = container.value.env_from
 content {
 prefix = env_from.value.prefix

 dynamic "config_map_ref" {
 for_each = env_from.value.config_map_ref != null ? [env_from.value.config_map_ref]: []
 content {
 name = config_map_ref.value.name
 optional = config_map_ref.value.optional
 }
 }

 dynamic "secret_ref" {
 for_each = env_from.value.secret_ref != null ? [env_from.value.secret_ref]: []
 content {
 name = secret_ref.value.name
 optional = secret_ref.value.optional
 }
 }
 }
 }

 dynamic "port" {
 for_each = container.value.ports
 content {
 name = port.key
 container_port = port.value.container_port
 protocol = port.value.protocol
 host_port = port.value.host_port
 host_ip = port.value.host_ip
 }
 }

 dynamic "volume_mount" {
 for_each = container.value.volume_mounts
 content {
 name = volume_mount.value.name
 mount_path = volume_mount.key
 sub_path = volume_mount.value.sub_path
 sub_path_expr = volume_mount.value.sub_path_expr
 read_only = volume_mount.value.read_only
 mount_propagation = volume_mount.value.mount_propagation
 }
 }

 dynamic "volume_device" {
 for_each = container.value.volume_devices
 content {
 name = volume_device.value.name
 device_path = volume_device.key
 }
 }

 dynamic "liveness_probe" {
 for_each = container.value.liveness_probe != null ? [container.value.liveness_probe]: []
 content {
 initial_delay_seconds = liveness_probe.value.initial_delay_seconds
 period_seconds = liveness_probe.value.period_seconds
 timeout_seconds = liveness_probe.value.timeout_seconds
 success_threshold = liveness_probe.value.success_threshold
 failure_threshold = liveness_probe.value.failure_threshold

 dynamic "exec" {
 for_each = liveness_probe.value.exec != null ? [liveness_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = liveness_probe.value.http_get != null ? [liveness_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = liveness_probe.value.tcp_socket != null ? [liveness_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = liveness_probe.value.grpc != null ? [liveness_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "readiness_probe" {
 for_each = container.value.readiness_probe != null ? [container.value.readiness_probe]: []
 content {
 initial_delay_seconds = readiness_probe.value.initial_delay_seconds
 period_seconds = readiness_probe.value.period_seconds
 timeout_seconds = readiness_probe.value.timeout_seconds
 success_threshold = readiness_probe.value.success_threshold
 failure_threshold = readiness_probe.value.failure_threshold

 dynamic "exec" {
 for_each = readiness_probe.value.exec != null ? [readiness_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = readiness_probe.value.http_get != null ? [readiness_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = readiness_probe.value.tcp_socket != null ? [readiness_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = readiness_probe.value.grpc != null ? [readiness_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "startup_probe" {
 for_each = container.value.startup_probe != null ? [container.value.startup_probe]: []
 content {
 initial_delay_seconds = startup_probe.value.initial_delay_seconds
 period_seconds = startup_probe.value.period_seconds
 timeout_seconds = startup_probe.value.timeout_seconds
 success_threshold = startup_probe.value.success_threshold
 failure_threshold = startup_probe.value.failure_threshold

 dynamic "exec" {
 for_each = startup_probe.value.exec != null ? [startup_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = startup_probe.value.http_get != null ? [startup_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = startup_probe.value.tcp_socket != null ? [startup_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = startup_probe.value.grpc != null ? [startup_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "lifecycle" {
 for_each = container.value.lifecycle != null ? [container.value.lifecycle]: []
 content {
 dynamic "post_start" {
 for_each = lifecycle.value.post_start != null ? [lifecycle.value.post_start]: []
 content {
 dynamic "exec" {
 for_each = post_start.value.exec != null ? [post_start.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = post_start.value.http_get != null ? [post_start.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = post_start.value.tcp_socket != null ? [post_start.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }
 }
 }

 dynamic "pre_stop" {
 for_each = lifecycle.value.pre_stop != null ? [lifecycle.value.pre_stop]: []
 content {
 dynamic "exec" {
 for_each = pre_stop.value.exec != null ? [pre_stop.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = pre_stop.value.http_get != null ? [pre_stop.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = pre_stop.value.tcp_socket != null ? [pre_stop.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }
 }
 }
 }
 }
 }
 }

 # -----------------------------------------------------------------------------------------
 # init_containers — identical shape/content to containers above. Duplicated, not shared,
 # per terraform-kubernetes-job/terraform-kubernetes-deployment's main.tf header comment.
 # -----------------------------------------------------------------------------------------
 dynamic "init_container" {
 for_each = var.init_containers
 content {
 name = init_container.key
 image = init_container.value.image
 command = init_container.value.command
 args = init_container.value.args
 working_dir = init_container.value.working_dir
 image_pull_policy = init_container.value.image_pull_policy
 tty = init_container.value.tty
 stdin = init_container.value.stdin
 stdin_once = init_container.value.stdin_once
 termination_message_path = init_container.value.termination_message_path
 termination_message_policy = init_container.value.termination_message_policy
 restart_policy = init_container.value.restart_policy

 resources {
 requests = { for k, v in {
 cpu = init_container.value.resources.requests.cpu
 memory = init_container.value.resources.requests.memory
 "ephemeral-storage" = init_container.value.resources.requests.ephemeral_storage
 }: k => v if v != null }

 limits = { for k, v in {
 cpu = init_container.value.resources.limits.cpu
 memory = init_container.value.resources.limits.memory
 "ephemeral-storage" = init_container.value.resources.limits.ephemeral_storage
 }: k => v if v != null }
 }

 security_context {
 run_as_non_root = init_container.value.security_context.run_as_non_root
 allow_privilege_escalation = init_container.value.security_context.allow_privilege_escalation
 read_only_root_filesystem = init_container.value.security_context.read_only_root_filesystem
 privileged = init_container.value.security_context.privileged
 run_as_user = init_container.value.security_context.run_as_user
 run_as_group = init_container.value.security_context.run_as_group

 capabilities {
 add = init_container.value.security_context.capabilities.add
 drop = init_container.value.security_context.capabilities.drop
 }

 seccomp_profile {
 type = init_container.value.security_context.seccomp_profile.type
 localhost_profile = init_container.value.security_context.seccomp_profile.localhost_profile
 }

 dynamic "se_linux_options" {
 for_each = init_container.value.security_context.se_linux_options != null ? [init_container.value.security_context.se_linux_options]: []
 content {
 level = se_linux_options.value.level
 role = se_linux_options.value.role
 type = se_linux_options.value.type
 user = se_linux_options.value.user
 }
 }
 }

 dynamic "env" {
 for_each = init_container.value.env
 content {
 name = env.key
 value = env.value.value

 dynamic "value_from" {
 for_each = env.value.value_from != null ? [env.value.value_from]: []
 content {
 dynamic "config_map_key_ref" {
 for_each = value_from.value.config_map_key_ref != null ? [value_from.value.config_map_key_ref]: []
 content {
 name = config_map_key_ref.value.name
 key = config_map_key_ref.value.key
 optional = config_map_key_ref.value.optional
 }
 }

 dynamic "secret_key_ref" {
 for_each = value_from.value.secret_key_ref != null ? [value_from.value.secret_key_ref]: []
 content {
 name = secret_key_ref.value.name
 key = secret_key_ref.value.key
 optional = secret_key_ref.value.optional
 }
 }

 dynamic "field_ref" {
 for_each = value_from.value.field_ref != null ? [value_from.value.field_ref]: []
 content {
 field_path = field_ref.value.field_path
 api_version = field_ref.value.api_version
 }
 }

 dynamic "resource_field_ref" {
 for_each = value_from.value.resource_field_ref != null ? [value_from.value.resource_field_ref]: []
 content {
 resource = resource_field_ref.value.resource
 container_name = resource_field_ref.value.container_name
 divisor = resource_field_ref.value.divisor
 }
 }
 }
 }
 }
 }

 dynamic "env_from" {
 for_each = init_container.value.env_from
 content {
 prefix = env_from.value.prefix

 dynamic "config_map_ref" {
 for_each = env_from.value.config_map_ref != null ? [env_from.value.config_map_ref]: []
 content {
 name = config_map_ref.value.name
 optional = config_map_ref.value.optional
 }
 }

 dynamic "secret_ref" {
 for_each = env_from.value.secret_ref != null ? [env_from.value.secret_ref]: []
 content {
 name = secret_ref.value.name
 optional = secret_ref.value.optional
 }
 }
 }
 }

 dynamic "port" {
 for_each = init_container.value.ports
 content {
 name = port.key
 container_port = port.value.container_port
 protocol = port.value.protocol
 host_port = port.value.host_port
 host_ip = port.value.host_ip
 }
 }

 dynamic "volume_mount" {
 for_each = init_container.value.volume_mounts
 content {
 name = volume_mount.value.name
 mount_path = volume_mount.key
 sub_path = volume_mount.value.sub_path
 sub_path_expr = volume_mount.value.sub_path_expr
 read_only = volume_mount.value.read_only
 mount_propagation = volume_mount.value.mount_propagation
 }
 }

 dynamic "volume_device" {
 for_each = init_container.value.volume_devices
 content {
 name = volume_device.value.name
 device_path = volume_device.key
 }
 }

 dynamic "liveness_probe" {
 for_each = init_container.value.liveness_probe != null ? [init_container.value.liveness_probe]: []
 content {
 initial_delay_seconds = liveness_probe.value.initial_delay_seconds
 period_seconds = liveness_probe.value.period_seconds
 timeout_seconds = liveness_probe.value.timeout_seconds
 success_threshold = liveness_probe.value.success_threshold
 failure_threshold = liveness_probe.value.failure_threshold

 dynamic "exec" {
 for_each = liveness_probe.value.exec != null ? [liveness_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = liveness_probe.value.http_get != null ? [liveness_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = liveness_probe.value.tcp_socket != null ? [liveness_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = liveness_probe.value.grpc != null ? [liveness_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "readiness_probe" {
 for_each = init_container.value.readiness_probe != null ? [init_container.value.readiness_probe]: []
 content {
 initial_delay_seconds = readiness_probe.value.initial_delay_seconds
 period_seconds = readiness_probe.value.period_seconds
 timeout_seconds = readiness_probe.value.timeout_seconds
 success_threshold = readiness_probe.value.success_threshold
 failure_threshold = readiness_probe.value.failure_threshold

 dynamic "exec" {
 for_each = readiness_probe.value.exec != null ? [readiness_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = readiness_probe.value.http_get != null ? [readiness_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = readiness_probe.value.tcp_socket != null ? [readiness_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = readiness_probe.value.grpc != null ? [readiness_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "startup_probe" {
 for_each = init_container.value.startup_probe != null ? [init_container.value.startup_probe]: []
 content {
 initial_delay_seconds = startup_probe.value.initial_delay_seconds
 period_seconds = startup_probe.value.period_seconds
 timeout_seconds = startup_probe.value.timeout_seconds
 success_threshold = startup_probe.value.success_threshold
 failure_threshold = startup_probe.value.failure_threshold

 dynamic "exec" {
 for_each = startup_probe.value.exec != null ? [startup_probe.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = startup_probe.value.http_get != null ? [startup_probe.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = startup_probe.value.tcp_socket != null ? [startup_probe.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }

 dynamic "grpc" {
 for_each = startup_probe.value.grpc != null ? [startup_probe.value.grpc]: []
 content {
 port = grpc.value.port
 service = grpc.value.service
 }
 }
 }
 }

 dynamic "lifecycle" {
 for_each = init_container.value.lifecycle != null ? [init_container.value.lifecycle]: []
 content {
 dynamic "post_start" {
 for_each = lifecycle.value.post_start != null ? [lifecycle.value.post_start]: []
 content {
 dynamic "exec" {
 for_each = post_start.value.exec != null ? [post_start.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = post_start.value.http_get != null ? [post_start.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = post_start.value.tcp_socket != null ? [post_start.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }
 }
 }

 dynamic "pre_stop" {
 for_each = lifecycle.value.pre_stop != null ? [lifecycle.value.pre_stop]: []
 content {
 dynamic "exec" {
 for_each = pre_stop.value.exec != null ? [pre_stop.value.exec]: []
 content {
 command = exec.value.command
 }
 }

 dynamic "http_get" {
 for_each = pre_stop.value.http_get != null ? [pre_stop.value.http_get]: []
 content {
 path = http_get.value.path
 port = http_get.value.port
 host = http_get.value.host
 scheme = http_get.value.scheme

 dynamic "http_header" {
 for_each = http_get.value.http_headers
 content {
 name = http_header.key
 value = http_header.value
 }
 }
 }
 }

 dynamic "tcp_socket" {
 for_each = pre_stop.value.tcp_socket != null ? [pre_stop.value.tcp_socket]: []
 content {
 port = tcp_socket.value.port
 }
 }
 }
 }
 }
 }
 }
 }

 # -----------------------------------------------------------------------------------------
 # volumes — for_each map keyed by volume name.
 # -----------------------------------------------------------------------------------------
 dynamic "volume" {
 for_each = var.volumes
 content {
 name = volume.key

 dynamic "config_map" {
 for_each = volume.value.config_map != null ? [volume.value.config_map]: []
 content {
 name = config_map.value.name
 optional = config_map.value.optional
 default_mode = config_map.value.default_mode

 dynamic "items" {
 for_each = config_map.value.items
 content {
 key = items.key
 path = coalesce(items.value.path, items.key)
 mode = items.value.mode
 }
 }
 }
 }

 dynamic "secret" {
 for_each = volume.value.secret != null ? [volume.value.secret]: []
 content {
 secret_name = secret.value.secret_name
 optional = secret.value.optional
 default_mode = secret.value.default_mode

 dynamic "items" {
 for_each = secret.value.items
 content {
 key = items.key
 path = coalesce(items.value.path, items.key)
 mode = items.value.mode
 }
 }
 }
 }

 dynamic "empty_dir" {
 for_each = volume.value.empty_dir != null ? [volume.value.empty_dir]: []
 content {
 medium = empty_dir.value.medium
 size_limit = empty_dir.value.size_limit
 }
 }

 dynamic "persistent_volume_claim" {
 for_each = volume.value.persistent_volume_claim != null ? [volume.value.persistent_volume_claim]: []
 content {
 claim_name = persistent_volume_claim.value.claim_name
 read_only = persistent_volume_claim.value.read_only
 }
 }

 dynamic "host_path" {
 for_each = volume.value.host_path != null ? [volume.value.host_path]: []
 content {
 path = host_path.value.path
 type = host_path.value.type
 }
 }
 }
 }
 }
 }
 }
 }
 }

 # var.timeouts always resolves to a real object (default {}); delete falls through to null when
 # unset, which the provider treats as "no override." CONFIRMED this resource's timeouts block has
 # no create/update pair (see variables.tf's timeouts description).
 timeouts {
 delete = var.timeouts.delete
 }
}
