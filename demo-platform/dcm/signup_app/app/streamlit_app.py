"""Sign-up page for the RETAIL_APJ_AWS demo platform.

Embedded in an external page for people who don't have a Snowflake login yet.
It can do exactly one thing: submit an access request through
PLATFORM.ADMIN.REQUEST_ACCESS, which validates the address and records it.
Everything else (the user, their sandbox, the emails) happens in the
provisioning task, only after the person proves they own the mailbox.
"""
import re

import streamlit as st

TEAMS = ["Account Executive", "Solution Engineer", "Partner team", "Specialist", "Other"]
EMAIL_RE = re.compile(r"^[a-z0-9._%+-]+@snowflake\.com$")

st.set_page_config(page_title="Baby Mart demo platform: sign up", page_icon=":material/storefront:")

st.title("Baby Mart demo platform")
st.caption("SFSEAPAC-RETAIL_APJ_AWS: a shared Snowflake demo estate for APJ account teams.")

st.markdown(
    "Get your own sandbox on the Baby Mart retail estate: a medallion pipeline built with DCM, "
    "dbt and Tasks, governed gold data products with semantic views, search and agents, and "
    "**your own database** to fork any of it into and change freely."
)

with st.container(border=True):
    st.subheader("How it works")
    st.markdown(
        "1. Request access with your **@snowflake.com** address.\n"
        "2. Snowflake emails you a link to **verify the address**.\n"
        "3. Once verified, you get a second email with a **one-time link to set your password** "
        "(valid 12 hours), and your sandbox database `SBX_<YOUR_NAME>` is ready."
    )

if "submitted" not in st.session_state:
    st.session_state.submitted = None

if st.session_state.submitted:
    result = st.session_state.submitted
    (st.success if result.get("ok") else st.warning)(result.get("message", ""))
    if st.button("Submit another request"):
        st.session_state.submitted = None
        st.rerun()
    st.stop()

with st.form("signup", border=True):
    email = st.text_input("Snowflake email address", placeholder="first.last@snowflake.com")
    full_name = st.text_input("Full name", max_chars=100)
    team = st.selectbox("Team", TEAMS, index=None, placeholder="Choose your team")
    agreed = st.checkbox(
        "I'll use this account for Snowflake demos only. Idle sandboxes are reminded after "
        "30 days and removed after 45."
    )
    submitted = st.form_submit_button("Request access", type="primary")

if submitted:
    email_clean = (email or "").strip().lower()
    if not EMAIL_RE.match(email_clean):
        st.error("Use your @snowflake.com email address.")
    elif not (full_name or "").strip():
        st.error("Enter your name.")
    elif team is None:
        st.error("Choose your team.")
    elif not agreed:
        st.error("Tick the box to confirm demo-only use.")
    else:
        with st.spinner("Submitting your request..."):
            try:
                session = st.connection("snowflake").session()
                raw = session.call("PLATFORM.ADMIN.REQUEST_ACCESS", email_clean, full_name.strip(), team)
                import json
                result = json.loads(raw) if isinstance(raw, str) else dict(raw)
            except Exception:  # never show internals to an anonymous viewer
                result = {"ok": False, "message": "Something went wrong. Please try again in a few minutes."}
        st.session_state.submitted = result
        st.rerun()
