#!/usr/bin/env bash
# Upload a project folder to a stage and plan or deploy it.
#
#   ci/dcm.sh plan   <folder> <dcm_project>               # PR check: dry run, nothing changes
#   ci/dcm.sh deploy <folder> <dcm_project> <owner_role> [post_deploy.sql]
#   ci/dcm.sh dbt    <folder>                             # redeploy PLATFORM.PIPELINE.RETAIL_DBT
#
# Plans upload to @PLATFORM.DCM.CI_PLANS/<run>/<name>, a stage nothing deploys
# from, and only plan. Deploys upload to @PLATFORM.DCM.SOURCES/_ci/<sha>/<name>, deploy from
# there, and only then replace the copy at @PLATFORM.DCM.SOURCES/<name> that
# the runbook's manual deploys use. Nothing scheduled reads the stage: the
# pipeline's GOVERN step redeploys RETAIL_GOVERN's last deployment.
#
# In GitHub Actions the CLI connects from SNOWFLAKE_* variables (`-x`, OIDC). Run
# by hand, set SNOW_CONNECTION to a named connection instead, so its cached
# sign-in is reused (and SNOWFLAKE_ROLE to the role to run as).
set -euo pipefail

conn=(-x)
if [[ -n "${SNOW_CONNECTION:-}" ]]; then conn=(-c "$SNOW_CONNECTION"); fi
mode=$1
folder=${2%/}
name=$(basename "$folder")
run=${GITHUB_RUN_ID:-local-$$}
sha=${GITHUB_SHA:-local}

# Every `snow` call signs in again, and a GitHub OIDC token is valid for minutes,
# so in Actions each call presents a freshly minted one. The mask goes to the
# step's own stdout (fd 3): callers redirect the call's output to files.
if [[ -z "${SNOW_CONNECTION:-}" && -n "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ]]; then
  exec 3>&1
  snow() {
    SNOWFLAKE_TOKEN=$(curl -sSf -H "Authorization: bearer ${ACTIONS_ID_TOKEN_REQUEST_TOKEN}" \
      "${ACTIONS_ID_TOKEN_REQUEST_URL}&audience=${SNOWFLAKE_AUDIENCE:-snowflakecomputing.com}" |
      python3 -c 'import json, sys; print(json.load(sys.stdin)["value"])')
    echo "::add-mask::${SNOWFLAKE_TOKEN}" >&3
    export SNOWFLAKE_TOKEN
    command snow "$@"
  }
fi

upload() {   # <stage path>: replace whatever is there with the folder's files
  snow sql "${conn[@]}" -q "REMOVE $1/" >/dev/null || true
  snow stage copy "$folder" "$1/" --recursive --no-auto-compress --overwrite "${conn[@]}" >/dev/null
}

changeset() {   # <json file>: one line per object, so a reviewer sees creates, alters and drops
  python3 - "$1" <<'PY'
import json, sys
out = json.load(open(sys.argv[1]))
rows = out[-1] if isinstance(out[-1], list) else [out[-1]]
raw = next(iter(rows[-1].values()))
plan = json.loads(raw) if isinstance(raw, str) else raw
changes = plan.get("changeset", [])
print(f"{len(changes)} change(s)")
for c in changes:
    print(f"  {c['type']:<7} {c['object_id'].get('domain', ''):<20} {c['object_id'].get('fqn', '')}")
drops = [c for c in changes if c["type"] == "DROP"]
if drops:
    print(f"::warning::{len(drops)} object(s) would be DROPPED")
PY
}

case "$mode" in
  plan)
    stage="@PLATFORM.DCM.CI_PLANS/${run}/${name}"
    trap 'snow sql "${conn[@]}" -q "REMOVE ${stage}/" >/dev/null 2>&1 || true' EXIT
    upload "$stage"
    snow sql "${conn[@]}" --format json -q "USE WAREHOUSE ADMIN_WH;
      EXECUTE DCM PROJECT $3 PLAN USING CONFIGURATION RETAIL_APJ_AWS FROM '${stage}'" > "/tmp/${name}_plan.json"
    changeset "/tmp/${name}_plan.json"
    ;;

  deploy)
    stage="@PLATFORM.DCM.SOURCES/_ci/${sha}/${name}"
    upload "$stage"
    snow sql "${conn[@]}" --format json -q "USE ROLE $4; USE WAREHOUSE ADMIN_WH;
      EXECUTE DCM PROJECT $3 DEPLOY AS \"ci ${sha:0:12} run ${run}-${GITHUB_RUN_ATTEMPT:-1}\"
      USING CONFIGURATION RETAIL_APJ_AWS FROM '${stage}'" > "/tmp/${name}_deploy.json"
    changeset "/tmp/${name}_deploy.json"
    if [[ -n "${5:-}" ]]; then
      snow sql "${conn[@]}" -f "$5"
    fi
    upload "@PLATFORM.DCM.SOURCES/${name}"
    snow sql "${conn[@]}" -q "REMOVE ${stage}/" >/dev/null || true
    ;;

  dbt)
    # Replaces the files of the live version only (dbt version, targets and
    # grants stay); the compile run checks the project before the next pipeline run.
    stage="@PLATFORM.DCM.SOURCES/_ci/${sha}/dbt_${name}"
    upload "$stage"
    snow sql "${conn[@]}" -q "USE ROLE CORE_DEPLOYER; ALTER DBT PROJECT PLATFORM.PIPELINE.RETAIL_DBT DEPLOY FROM '${stage}/'"
    snow sql "${conn[@]}" -q "USE ROLE CORE_DEPLOYER; USE WAREHOUSE TRANSFORM_WH;
      EXECUTE DBT PROJECT PLATFORM.PIPELINE.RETAIL_DBT ARGS = 'compile --target core'" >/dev/null
    upload "@PLATFORM.DCM.SOURCES/dbt/${name}"
    snow sql "${conn[@]}" -q "REMOVE ${stage}/" >/dev/null || true
    ;;

  *)
    echo "usage: ci/dcm.sh plan|deploy|dbt <folder> ..." >&2
    exit 2
    ;;
esac
