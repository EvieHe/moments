#!/usr/bin/env bash
# Staging-only dispatcher for a pre-registered TAT command, not arbitrary shell.
set -euo pipefail
sha="${1:?commit}"
[[ "$sha" =~ ^[a-f0-9]{40}$ && "${MOMENTS_MODE:-}" == staging ]]
: "${TAT_STAGE_COMMAND:?}" "${TAT_STAGE_INSTANCE:?}" "${TAT_STAGE_REGION:?}"
command -v tccli >/dev/null
command -v jq >/dev/null
args=$(jq -nc --arg sha "$sha" '{sha:$sha}')
targets=$(jq -nc --arg id "$TAT_STAGE_INSTANCE" '[$id]')
id=$(tccli tat InvokeCommand --region "$TAT_STAGE_REGION" --CommandId "$TAT_STAGE_COMMAND" --InstanceIds "$targets" --Parameters "$args" | jq -er '.InvocationId // .Response.InvocationId')
for i in {1..60}; do
  q=$(jq -nc --arg id "$id" '[{Name:"invocation-id",Values:[$id]}]')
  state=$(tccli tat DescribeInvocations --region "$TAT_STAGE_REGION" --Filters "$q" | jq -r '(.InvocationSet // .Response.InvocationSet)[0].InvocationStatus')
  case "$state" in SUCCESS) exit 0;; FAILED|TIMEOUT|CANCELLED|GENERAL_FAILED) exit 1;; esac
  sleep 3
done
exit 2
