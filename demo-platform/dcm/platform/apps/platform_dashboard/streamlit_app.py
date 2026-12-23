"""Operations dashboard for the RETAIL_APJ_AWS demo platform (owner only)."""
import streamlit as st
from snowflake.snowpark.context import get_active_session

st.set_page_config(page_title="Demo platform: operations", layout="wide")
session = get_active_session()


@st.cache_data(ttl=300)
def query(sql):
    return session.sql(sql).to_pandas()


st.title("Demo platform: operations")
st.caption("SFSEAPAC-RETAIL_APJ_AWS. Pipeline, data quality, cost and sandboxes. Cached for 5 minutes.")

runs = query("""SELECT RUN_GROUP_ID, STARTED_AT, FINISHED_AT, STATUS, BUSINESS_DATE, FAILED_TASKS,
                       EXPECTATIONS_CHECKED, BLOCKING_FAILURES, WARNINGS
                FROM PLATFORM.OPS.PIPELINE_HEALTH ORDER BY STARTED_AT DESC""")
sandboxes = query("""SELECT COALESCE(COUNT_IF(STATUS = 'ACTIVE'), 0) AS ACTIVE,
                            COALESCE(COUNT_IF(STATUS = 'VERIFICATION_SENT'), 0) AS WAITING,
                            COALESCE(COUNT_IF(REQUESTED_AT > DATEADD('day', -7, CURRENT_TIMESTAMP())), 0) AS NEW_7D
                     FROM PLATFORM.ADMIN.ACCESS_REQUEST""")
credits = query("""SELECT COALESCE(SUM(CREDITS_USED), 0) AS C FROM PLATFORM.OPS.COST_BY_WAREHOUSE_DAILY
                   WHERE USAGE_DATE >= DATEADD('day', -7, CURRENT_DATE())""")

c1, c2, c3, c4 = st.columns(4)
last = runs.iloc[0] if len(runs) else None
c1.metric("Last pipeline run", "none yet" if last is None else str(last["STATUS"]),
          None if last is None else f"business date {last['BUSINESS_DATE']}")
c2.metric("Runs green (last 30)", "-" if not len(runs) else f"{(runs['STATUS'] == 'SUCCEEDED').mean() * 100:.0f}%")
c3.metric("Active sandboxes", int(sandboxes["ACTIVE"][0]), f"{int(sandboxes['WAITING'][0])} waiting to verify")
c4.metric("Warehouse credits, 7 days", f"{float(credits['C'][0]):.1f}")

tab_pipe, tab_dq, tab_cost, tab_users = st.tabs(["Pipeline", "Data quality", "Cost", "Sandboxes"])

with tab_pipe:
    st.subheader("Recent runs")
    st.dataframe(runs, hide_index=True, use_container_width=True)
    st.caption("Retry a failed run after fixing the cause: EXECUTE TASK GRAPH PLATFORM.PIPELINE.DRIP_GRAPH RETRY LAST")

with tab_dq:
    summary = query("SELECT * FROM PLATFORM.QUALITY.DQ_LAYER_SUMMARY ORDER BY LAYER, TABLE_SCHEMA")
    st.subheader("Pass rate by layer (latest scheduled checks)")
    st.dataframe(summary, hide_index=True, use_container_width=True)
    st.subheader("Violated expectations in the last 10 gate runs")
    violated = query("""SELECT CHECKED_AT, STAGE, TABLE_FQN, EXPECTATION_NAME, VALUE::VARCHAR AS VALUE, BLOCKING
                        FROM PLATFORM.OPS.DQ_RESULT
                        WHERE VIOLATED AND RUN_GROUP_ID IN (SELECT RUN_GROUP_ID FROM PLATFORM.OPS.DQ_RESULT
                                                           GROUP BY 1 ORDER BY MAX(CHECKED_AT) DESC LIMIT 10)
                        ORDER BY CHECKED_AT DESC""")
    st.dataframe(violated, hide_index=True, use_container_width=True)
    issues = query("SELECT ISSUE, ENABLED, DESCRIPTION, CHANGED_BY, CHANGED_AT FROM PLATFORM.PIPELINE.PLANTED_ISSUE ORDER BY ISSUE")
    st.subheader("Planted issues (demo switches)")
    st.dataframe(issues, hide_index=True, use_container_width=True)
    st.caption("CALL PLATFORM.PIPELINE.SET_PLANTED_ISSUE('UNKNOWN_STORE', TRUE);  then  CALL PLATFORM.PIPELINE.CLEAR_PLANTED_DATA();")

with tab_cost:
    by_wh = query("""SELECT USAGE_DATE, WAREHOUSE_NAME, CREDITS_USED FROM PLATFORM.OPS.COST_BY_WAREHOUSE_DAILY
                     WHERE USAGE_DATE >= DATEADD('day', -30, CURRENT_DATE()) ORDER BY USAGE_DATE""")
    st.subheader("Warehouse credits, last 30 days")
    if len(by_wh):
        st.bar_chart(by_wh, x="USAGE_DATE", y="CREDITS_USED", color="WAREHOUSE_NAME")
    else:
        st.info("No metering rows yet (ACCOUNT_USAGE lags up to 3 hours).")
    by_service = query("""SELECT SERVICE_TYPE, ROUND(SUM(CREDITS_BILLED), 2) AS CREDITS_BILLED
                          FROM PLATFORM.OPS.COST_BY_SERVICE_DAILY
                          WHERE USAGE_DATE >= DATEADD('day', -30, CURRENT_DATE())
                          GROUP BY 1 ORDER BY 2 DESC""")
    st.subheader("Credits by service, last 30 days")
    st.dataframe(by_service, hide_index=True, use_container_width=True)
    monitors = query("SHOW RESOURCE MONITORS")
    if len(monitors):
        st.subheader("Resource monitors")
        cols = [c for c in monitors.columns if c.strip('"').lower() in
                ("name", "credit_quota", "used_credits", "remaining_credits", "frequency")]
        st.dataframe(monitors[cols], hide_index=True, use_container_width=True)

with tab_users:
    st.subheader("Access requests")
    requests = query("""SELECT EMAIL, FULL_NAME, TEAM, STATUS, USER_NAME, REQUESTED_AT, ACTIVATED_AT, LAST_ERROR
                        FROM PLATFORM.ADMIN.ACCESS_REQUEST ORDER BY REQUESTED_AT DESC LIMIT 200""")
    st.dataframe(requests, hide_index=True, use_container_width=True)
    forks = query("""SELECT FORKED_AT, USER_NAME, TARGET_DATABASE, SCOPE,
                            ARRAY_SIZE(DETAILS:tables) AS TABLES, ARRAY_SIZE(DETAILS:agents) AS AGENTS
                     FROM PLATFORM.OPS.FORK_LOG ORDER BY FORKED_AT DESC LIMIT 100""")
    st.subheader("Forks into sandboxes")
    st.dataframe(forks, hide_index=True, use_container_width=True)
    st.caption("Onboard by hand: CALL PLATFORM.ADMIN.ONBOARD_USER('first.last@snowflake.com', 'First Last', 'Solution Engineer');")
