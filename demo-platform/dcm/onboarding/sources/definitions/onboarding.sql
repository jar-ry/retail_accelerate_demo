-- =============================================================================
-- Self-service onboarding.
--
--   Sign-up form (GitHub Pages) -> sign-up API (Vercel, apps/signup-api) -> REQUEST_ACCESS:
--       validate the @snowflake.com address, rate-limit, deduplicate, record PENDING.
--       (PLATFORM.SIGNUP.SIGNUP_APP calls the same procedure, for testing in Snowsight.)
--   PROVISION task (every 10 min, serverless) -> PROVISION_PENDING:
--       PENDING            create the user (no password) and start email
--                          verification: Snowflake emails the person a link.
--                          With AUTO_APPROVE = FALSE, only once an admin has
--                          called APPROVE_REQUEST (or ONBOARD_USER).
--       VERIFICATION_SENT  once IS_EMAIL_VERIFIED: create SBX_<USER> role and
--                          database, a one-time password link (12 h), and send
--                          the welcome email. Only the mailbox owner gets in.
--   LIFECYCLE task (daily) -> RUN_LIFECYCLE: idle 30 days -> reminder, 45 days
--       -> offboard; expire unverified requests; email the owner a digest.
-- =============================================================================

DEFINE SCHEMA PLATFORM.ADMIN
    WITH MANAGED ACCESS
    COMMENT = 'Account-team onboarding: sign-up app, access requests, provisioning and lifecycle.';

DEFINE TABLE PLATFORM.ADMIN.ACCESS_REQUEST (
    REQUEST_ID           VARCHAR DEFAULT UUID_STRING(),
    EMAIL                VARCHAR NOT NULL,
    FULL_NAME            VARCHAR,
    TEAM                 VARCHAR,
    SOURCE               VARCHAR COMMENT 'SIGNUP_APP or ADMIN.',
    REQUESTED_AT         TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
    STATUS               VARCHAR COMMENT 'PENDING, VERIFICATION_SENT, ACTIVE, REJECTED, EXPIRED, OFFBOARDED or FAILED.',
    USER_NAME            VARCHAR,
    ROLE_NAME            VARCHAR,
    DATABASE_NAME        VARCHAR,
    VERIFICATION_SENT_AT TIMESTAMP_LTZ,
    ACTIVATED_AT         TIMESTAMP_LTZ,
    OFFBOARDED_AT        TIMESTAMP_LTZ,
    LAST_ERROR           VARCHAR,
    UPDATED_AT           TIMESTAMP_LTZ,
    APPROVED_BY          VARCHAR COMMENT 'Admin who approved the request (needed while AUTO_APPROVE is FALSE).'
)
COMMENT = 'One row per access request from the sign-up app or an admin.';

DEFINE TABLE PLATFORM.ADMIN.PROVISION_LOG (
    LOGGED_AT  TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
    REQUEST_ID VARCHAR,
    USER_NAME  VARCHAR,
    STEP       VARCHAR,
    STATUS     VARCHAR,
    DETAIL     VARCHAR
)
COMMENT = 'Every provisioning, reminder and offboarding step.';

DEFINE TABLE PLATFORM.ADMIN.SIGNUP_SETTING (
    SETTING     VARCHAR NOT NULL,
    VALUE       VARCHAR,
    DESCRIPTION VARCHAR
)
COMMENT = 'Switches for onboarding: SIGNUPS_OPEN (kill switch), AUTO_APPROVE, limits and lifecycle days.';

DEFINE TABLE PLATFORM.ADMIN.USER_LIFECYCLE (
    USER_NAME        VARCHAR NOT NULL,
    LAST_REMINDED_AT TIMESTAMP_LTZ
)
COMMENT = 'When each sandbox user was last reminded about inactivity.';

-- ---- REQUEST_ACCESS: the only thing the sign-up app can call --------------------
DEFINE PROCEDURE PLATFORM.ADMIN.REQUEST_ACCESS(EMAIL VARCHAR, FULL_NAME VARCHAR, TEAM VARCHAR)
RETURNS VARIANT
LANGUAGE SQL
COMMENT = 'Records an access request after checking the address is @snowflake.com, sign-ups are open, the rate limit and duplicates.'
EXECUTE AS OWNER
AS
$$
DECLARE
    clean_email VARCHAR DEFAULT LOWER(TRIM(EMAIL));
    clean_name VARCHAR DEFAULT TRIM(FULL_NAME);
    open_flag VARCHAR;
    auto_flag VARCHAR;
    max_per_hour NUMBER;
    recent NUMBER;
    existing VARCHAR;
BEGIN
    MERGE INTO PLATFORM.ADMIN.SIGNUP_SETTING t USING (
        SELECT * FROM VALUES
          ('SIGNUPS_OPEN', 'TRUE', 'Kill switch: FALSE stops new requests from the sign-up app.'),
          ('AUTO_APPROVE', 'TRUE', 'TRUE provisions verified requests automatically; FALSE waits for APPROVE_REQUEST.'),
          ('MAX_REQUESTS_PER_HOUR', '30', 'Requests accepted from the sign-up app per hour, across everyone.'),
          ('VERIFICATION_EXPIRY_DAYS', '7', 'Days a request waits for email verification before it expires.'),
          ('IDLE_REMINDER_DAYS', '30', 'Days without a login before the reminder email.'),
          ('IDLE_OFFBOARD_DAYS', '45', 'Days without a login before the user is disabled and the sandbox dropped.')
        AS v(SETTING, VALUE, DESCRIPTION)) s ON t.SETTING = s.SETTING
    WHEN NOT MATCHED THEN INSERT (SETTING, VALUE, DESCRIPTION) VALUES (s.SETTING, s.VALUE, s.DESCRIPTION);

    SELECT VALUE INTO :open_flag FROM PLATFORM.ADMIN.SIGNUP_SETTING WHERE SETTING = 'SIGNUPS_OPEN';
    IF (UPPER(open_flag) <> 'TRUE') THEN
        RETURN OBJECT_CONSTRUCT('ok', FALSE, 'message', 'Sign-ups are paused at the moment. Please try again later.');
    END IF;
    IF (NOT REGEXP_LIKE(clean_email, '^[a-z0-9._%+-]+@snowflake[.]com$') OR LENGTH(clean_email) > 120) THEN
        RETURN OBJECT_CONSTRUCT('ok', FALSE, 'message', 'Use your @snowflake.com email address.');
    END IF;
    IF (clean_name IS NULL OR NOT REGEXP_LIKE(clean_name, '^[A-Za-z][A-Za-z .''-]{0,99}$')) THEN
        RETURN OBJECT_CONSTRUCT('ok', FALSE, 'message', 'Enter your name using letters, spaces, hyphens or apostrophes.');
    END IF;
    IF (TEAM IS NULL OR TEAM NOT IN ('Account Executive', 'Solution Engineer', 'Partner team', 'Specialist', 'Other')) THEN
        RETURN OBJECT_CONSTRUCT('ok', FALSE, 'message', 'Choose your team.');
    END IF;

    SELECT MAX(STATUS) INTO :existing FROM PLATFORM.ADMIN.ACCESS_REQUEST
     WHERE EMAIL = :clean_email AND STATUS IN ('PENDING', 'VERIFICATION_SENT', 'ACTIVE');
    IF (existing = 'ACTIVE') THEN
        RETURN OBJECT_CONSTRUCT('ok', TRUE, 'message', 'You already have access. Sign in with ' || clean_email || '; if you lost your password, ask the platform owner for a new link.');
    ELSEIF (existing IS NOT NULL) THEN
        RETURN OBJECT_CONSTRUCT('ok', TRUE, 'message', 'Your request is already in. Check ' || clean_email || ' for the verification email from Snowflake.');
    END IF;

    SELECT TRY_TO_NUMBER(VALUE) INTO :max_per_hour FROM PLATFORM.ADMIN.SIGNUP_SETTING WHERE SETTING = 'MAX_REQUESTS_PER_HOUR';
    SELECT COUNT(*) INTO :recent FROM PLATFORM.ADMIN.ACCESS_REQUEST
     WHERE SOURCE = 'SIGNUP_APP' AND REQUESTED_AT > DATEADD('hour', -1, CURRENT_TIMESTAMP());
    IF (recent >= COALESCE(max_per_hour, 30)) THEN
        RETURN OBJECT_CONSTRUCT('ok', FALSE, 'message', 'A lot of people are signing up right now. Please try again in an hour.');
    END IF;

    INSERT INTO PLATFORM.ADMIN.ACCESS_REQUEST (EMAIL, FULL_NAME, TEAM, SOURCE, STATUS, UPDATED_AT)
        VALUES (:clean_email, :clean_name, :TEAM, 'SIGNUP_APP', 'PENDING', CURRENT_TIMESTAMP());
    SELECT VALUE INTO :auto_flag FROM PLATFORM.ADMIN.SIGNUP_SETTING WHERE SETTING = 'AUTO_APPROVE';
    IF (UPPER(auto_flag) <> 'TRUE') THEN
        RETURN OBJECT_CONSTRUCT('ok', TRUE, 'message',
            'Thanks! Your request is waiting for the platform owner to approve it. Once approved, Snowflake will email ' ||
            clean_email || ' a link to verify your address; after you verify it, a second email brings your password link and sandbox details.');
    END IF;
    RETURN OBJECT_CONSTRUCT('ok', TRUE, 'message',
        'Thanks! Within about 10 minutes Snowflake will email ' || clean_email ||
        ' a link to verify your address. After you verify it, a second email brings your password link and sandbox details.');
END;
$$;

-- ---- PROVISION_PENDING: users, verification, sandboxes, welcome emails ---------
DEFINE PROCEDURE PLATFORM.ADMIN.PROVISION_PENDING()
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'Moves access requests forward: creates the user and starts email verification, then once verified creates the sandbox and sends the password link.'
EXECUTE AS OWNER
AS
$$
import re

ACCOUNT_URL = "https://sfseapac-retail_apj_aws.snowflakecomputing.com"
EMAIL_INT = "PLATFORM_EMAIL_INT"
SANDBOX_WH = "{{ sandbox_wh }}"
COMMENT_MARK = "Self-service sign-up"


def lit(s):
    return "'" + str(s).replace("\\", "\\\\").replace("'", "''") + "'"


def log(session, request_id, user, step, status, detail=""):
    session.sql("INSERT INTO PLATFORM.ADMIN.PROVISION_LOG (REQUEST_ID, USER_NAME, STEP, STATUS, DETAIL) SELECT ?, ?, ?, ?, ?",
                params=[request_id, user, step, status, str(detail)[:2000]]).collect()


def setting(session, name, default):
    rows = session.sql("SELECT VALUE FROM PLATFORM.ADMIN.SIGNUP_SETTING WHERE SETTING = ?", params=[name]).collect()
    return rows[0][0] if rows else default


def user_exists(session, name):
    return bool(session.sql(f"SHOW USERS LIKE {lit(name)}").collect())


def user_name_for(session, email):
    base = re.sub(r"[^A-Z0-9]+", "_", email.split("@")[0].upper()).strip("_") or "USER"
    if base[0].isdigit():
        base = "U_" + base
    name, n = base, 2
    while user_exists(session, name):
        rows = session.sql(f"SHOW USERS LIKE {lit(name)}").collect()
        if rows and (rows[0]["email"] or "").lower() == email:
            return name          # this person's user, from an earlier attempt
        name, n = f"{base}_{n}", n + 1
    return name


def described(session, user):
    return {r["property"]: r["value"] for r in session.sql(f'DESCRIBE USER "{user}"').collect()}


def send(session, to, subject, body):
    session.sql(f"CALL SYSTEM$SEND_EMAIL({lit(EMAIL_INT)}, ?, ?, ?)", params=[to, subject, body]).collect()


def welcome_body(name, user, role, db, link):
    first = name.split(" ")[0] if name else "there"
    return f"""Hi {first},

Your sandbox on the Baby Mart demo platform (SFSEAPAC-RETAIL_APJ_AWS) is ready.

1. Set your password (this link works once and expires in 12 hours):
   {link}
2. Sign in at {ACCOUNT_URL}
   User: {user}   (you'll be asked to set up MFA)

What you have:
- Your own database {db}, owned by your role {role}. Change anything in it.
- Read access to the core estate: RETAIL_BRONZE, RETAIL_SILVER and RETAIL_GOLD (personal data is masked).
- Shared scratch space: create a schema in TMP (idle schemas are dropped after 7 days).
- Warehouse {SANDBOX_WH}.

Fork the gold data products into your sandbox (tables are zero-copy; semantic views, search and agents are rebuilt on your copies):
   CALL PLATFORM.TOOLS.FORK_GOLD(['SALES'], NULL, FALSE);   -- one domain
   CALL PLATFORM.TOOLS.FORK_GOLD(['ALL'], NULL, FALSE);     -- every domain + ENTERPRISE
   CALL PLATFORM.TOOLS.FORK_ALL(NULL);                      -- bronze + silver + gold, to change the dbt models

Agents to try: RETAIL_GOLD.ENTERPRISE.ENTERPRISE_AGENT, RETAIL_GOLD.SUPPLY.SUPPLY_AGENT, RETAIL_GOLD.VOICE.VOICE_AGENT.

Sandboxes with no sign-in for 30 days get a reminder; at 45 days the user is disabled, the sandbox dropped, and your ontology domains deleted.

Baby Mart demo platform
"""


def start_verification(session, r):
    email, name = r["EMAIL"], r["FULL_NAME"] or ""
    user = user_name_for(session, email)
    first, _, last = name.partition(" ")
    if not user_exists(session, user):
        # SHOW USERS only lists users this role owns, so a name another role
        # owns surfaces here as "already exists": try the next suffix.
        base = user
        for n in range(2, 8):
            try:
                session.sql(f"""CREATE USER "{user}"
                    TYPE = PERSON
                    LOGIN_NAME = {lit(email)}
                    EMAIL = {lit(email)}
                    DISPLAY_NAME = {lit(name or user)}
                    FIRST_NAME = {lit(first)}
                    LAST_NAME = {lit(last)}
                    DEFAULT_ROLE = "SBX_{user}"
                    DEFAULT_WAREHOUSE = {SANDBOX_WH}
                    DEFAULT_NAMESPACE = {lit('SBX_' + user + '.PUBLIC')}
                    COMMENT = {lit(COMMENT_MARK + ': ' + (r['TEAM'] or '') + ', request ' + r['REQUEST_ID'])}""").collect()
                break
            except Exception as e:
                if "already exists" not in str(e):
                    raise
                user = f"{base}_{n}"
        log(session, r["REQUEST_ID"], user, "CREATE_USER", "OK")
    role = db = f"SBX_{user}"
    session.sql(f"SELECT SYSTEM$START_USER_EMAIL_VERIFICATION({lit(user)})").collect()
    log(session, r["REQUEST_ID"], user, "START_EMAIL_VERIFICATION", "OK", email)
    session.sql("""UPDATE PLATFORM.ADMIN.ACCESS_REQUEST
                   SET STATUS = 'VERIFICATION_SENT', USER_NAME = ?, ROLE_NAME = ?, DATABASE_NAME = ?,
                       VERIFICATION_SENT_AT = CURRENT_TIMESTAMP(), UPDATED_AT = CURRENT_TIMESTAMP(), LAST_ERROR = NULL
                   WHERE REQUEST_ID = ?""", params=[user, role, db, r["REQUEST_ID"]]).collect()


def activate(session, r):
    user, role, db, email = r["USER_NAME"], r["ROLE_NAME"], r["DATABASE_NAME"], r["EMAIL"]
    session.sql(f'CREATE ROLE IF NOT EXISTS "{role}" COMMENT = {lit("Sandbox role of " + email)}').collect()
    session.sql(f'GRANT ROLE DEMO_USER TO ROLE "{role}"').collect()
    session.sql(f'GRANT ROLE "{role}" TO ROLE PROVISIONER').collect()      # admins can see and clean up sandboxes
    session.sql(f'GRANT ROLE "{role}" TO USER "{user}"').collect()
    session.sql(f'CREATE DATABASE IF NOT EXISTS "{db}" DATA_RETENTION_TIME_IN_DAYS = 1 '
                f'COMMENT = {lit("Sandbox of " + email + ": fork the core here and change anything.")}').collect()
    session.sql(f'ALTER DATABASE "{db}" SET TAG PLATFORM.GOVERNANCE.DATA_DOMAIN = \'sandbox\', '
                f"PLATFORM.GOVERNANCE.COST_CENTER = 'sandbox', PLATFORM.GOVERNANCE.DATA_OWNER = {lit(email)}").collect()
    session.sql(f'GRANT OWNERSHIP ON SCHEMA "{db}".PUBLIC TO ROLE "{role}" COPY CURRENT GRANTS').collect()
    session.sql(f'GRANT OWNERSHIP ON DATABASE "{db}" TO ROLE "{role}" COPY CURRENT GRANTS').collect()
    log(session, r["REQUEST_ID"], user, "CREATE_SANDBOX", "OK", db)
    rows = session.sql(f'ALTER USER "{user}" RESET PASSWORD').collect()
    text = " ".join(str(v) for row in rows for v in row)
    match = re.search(r"https://\S+", text)
    if not match:
        raise Exception("RESET PASSWORD did not return a link")
    send(session, email, "Your Baby Mart demo sandbox is ready", welcome_body(r["FULL_NAME"], user, role, db, match.group(0)))
    log(session, r["REQUEST_ID"], user, "WELCOME_EMAIL", "OK", email)
    session.sql("""UPDATE PLATFORM.ADMIN.ACCESS_REQUEST SET STATUS = 'ACTIVE', ACTIVATED_AT = CURRENT_TIMESTAMP(),
                   UPDATED_AT = CURRENT_TIMESTAMP(), LAST_ERROR = NULL WHERE REQUEST_ID = ?""", params=[r["REQUEST_ID"]]).collect()


def run(session):
    done = {"verification_started": 0, "activated": 0, "waiting_for_verification": 0, "errors": 0}
    auto = setting(session, "AUTO_APPROVE", "TRUE").upper() == "TRUE"
    rows = session.sql("""SELECT * FROM PLATFORM.ADMIN.ACCESS_REQUEST
                          WHERE STATUS IN ('PENDING', 'VERIFICATION_SENT') ORDER BY REQUESTED_AT""").collect()
    for r in rows:
        try:
            if r["STATUS"] == "PENDING":
                if not auto and r["SOURCE"] != "ADMIN" and not r["APPROVED_BY"]:
                    continue
                start_verification(session, r)
                done["verification_started"] += 1
            elif described(session, r["USER_NAME"]).get("IS_EMAIL_VERIFIED", "false").lower() == "true":
                activate(session, r)
                done["activated"] += 1
            else:
                done["waiting_for_verification"] += 1
        except Exception as e:
            done["errors"] += 1
            log(session, r["REQUEST_ID"], r["USER_NAME"], "PROVISION", "ERROR", e)
            session.sql("UPDATE PLATFORM.ADMIN.ACCESS_REQUEST SET LAST_ERROR = ?, UPDATED_AT = CURRENT_TIMESTAMP() WHERE REQUEST_ID = ?",
                        params=[str(e)[:1000], r["REQUEST_ID"]]).collect()
    return done
$$;

-- ---- Admin entry points -------------------------------------------------------
DEFINE PROCEDURE PLATFORM.ADMIN.ONBOARD_USER(EMAIL VARCHAR, FULL_NAME VARCHAR, TEAM VARCHAR)
RETURNS VARIANT
LANGUAGE SQL
COMMENT = 'Admin: onboard a @snowflake.com user now (skips the sign-up app and its rate limit; still needs email verification).'
EXECUTE AS OWNER
AS
$$
DECLARE
    clean_email VARCHAR DEFAULT LOWER(TRIM(EMAIL));
    open_requests NUMBER;
    result VARIANT;
    request VARIANT;
BEGIN
    IF (NOT REGEXP_LIKE(clean_email, '^[a-z0-9._%+-]+@snowflake[.]com$')) THEN
        RETURN OBJECT_CONSTRUCT('ok', FALSE, 'message', 'Only @snowflake.com addresses can be onboarded.');
    END IF;
    SELECT COUNT(*) INTO :open_requests FROM PLATFORM.ADMIN.ACCESS_REQUEST
     WHERE EMAIL = :clean_email AND STATUS IN ('PENDING', 'VERIFICATION_SENT', 'ACTIVE');
    IF (open_requests = 0) THEN
        INSERT INTO PLATFORM.ADMIN.ACCESS_REQUEST (EMAIL, FULL_NAME, TEAM, SOURCE, STATUS, UPDATED_AT)
            VALUES (:clean_email, TRIM(:FULL_NAME), COALESCE(:TEAM, 'Other'), 'ADMIN', 'PENDING', CURRENT_TIMESTAMP());
    ELSE
        -- They already asked through the app: onboarding them approves that request.
        UPDATE PLATFORM.ADMIN.ACCESS_REQUEST SET APPROVED_BY = CURRENT_USER(), UPDATED_AT = CURRENT_TIMESTAMP()
         WHERE EMAIL = :clean_email AND STATUS = 'PENDING' AND APPROVED_BY IS NULL;
    END IF;
    CALL PLATFORM.ADMIN.PROVISION_PENDING() INTO :result;
    SELECT OBJECT_CONSTRUCT(*) INTO :request FROM PLATFORM.ADMIN.ACCESS_REQUEST WHERE EMAIL = :clean_email
     QUALIFY ROW_NUMBER() OVER (ORDER BY REQUESTED_AT DESC) = 1;
    RETURN OBJECT_CONSTRUCT('ok', TRUE, 'provision', result, 'request', request);
END;
$$;

DEFINE PROCEDURE PLATFORM.ADMIN.APPROVE_REQUEST(EMAIL VARCHAR)
RETURNS VARIANT
LANGUAGE SQL
COMMENT = 'Admin: approve a pending sign-up request (needed while AUTO_APPROVE is FALSE), then provision it.'
EXECUTE AS OWNER
AS
$$
DECLARE
    clean_email VARCHAR DEFAULT LOWER(TRIM(EMAIL));
    approved NUMBER;
    result VARIANT;
BEGIN
    UPDATE PLATFORM.ADMIN.ACCESS_REQUEST SET APPROVED_BY = CURRENT_USER(), UPDATED_AT = CURRENT_TIMESTAMP()
     WHERE EMAIL = :clean_email AND STATUS = 'PENDING';
    approved := SQLROWCOUNT;
    IF (approved = 0) THEN
        RETURN OBJECT_CONSTRUCT('ok', FALSE, 'message', 'No pending request for ' || clean_email || '.');
    END IF;
    CALL PLATFORM.ADMIN.PROVISION_PENDING() INTO :result;
    RETURN OBJECT_CONSTRUCT('ok', TRUE, 'approved', approved, 'provision', result);
END;
$$;

-- Caller's rights: the ontology delete functions have side effects, which an
-- owner's-rights procedure may not call. Only PROVISIONER (its LIFECYCLE task)
-- and PLATFORM_ADMIN can run it, and both hold every SBX_<USER> role.
DEFINE PROCEDURE PLATFORM.ADMIN.OFFBOARD_USER(USER_NAME VARCHAR, REASON VARCHAR)
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'Disables a sandbox user, deletes the ontology domains their role owns (no UNDROP), and drops their SBX_<USER> database and role (UNDROP DATABASE works within its retention). Only for self-service users.'
EXECUTE AS CALLER
AS
$$
import json
import re

ROOT = "Business Ontology"   # the account's root container, never a user's to delete


def lit(s):
    return "'" + str(s).replace("\\", "\\\\").replace("'", "''") + "'"


def owned_domains(session, role):
    names = []
    for r in session.sql(f'SHOW GRANTS TO ROLE "{role}"').collect():
        if r["granted_on"] == "GLOSSARY_DOMAIN" and r["privilege"] == "OWNERSHIP":
            name = r["name"]
            if len(name) > 1 and name[0] == name[-1] == '"':
                name = name[1:-1].replace('""', '"')
            if name != ROOT:
                names.append(name)
    return sorted(names, key=len, reverse=True)   # subdomains first: the deletes aren't recursive


def delete_domain(session, name):
    # A domain can only be dropped once it is empty: representations and
    # relationships go before the nodes they hang off.
    selector = lit(json.dumps({"domainFilter": name}))
    for fn in ("DELETE_ALL_ONTOLOGY_ASSOCIATIONS", "DELETE_ALL_ONTOLOGY_RELATIONSHIPS",
               "DELETE_ALL_ONTOLOGY_ASSOCIATION_DRAFTS", "DELETE_ALL_ONTOLOGY_RELATIONSHIP_DRAFTS",
               "DELETE_ALL_ONTOLOGY_TERMS"):
        session.sql(f"SELECT SYSTEM${fn}({selector})").collect()
    session.sql('DROP ONTOLOGY DOMAIN IF EXISTS "' + name.replace('"', '""') + '"').collect()


def run(session, user_name, reason):
    user = (user_name or "").strip().upper()
    if not re.match(r"^[A-Z0-9_]+$", user):
        raise ValueError("USER_NAME must be the plain Snowflake user name, e.g. JANE_DOE")
    rows = session.sql(f"SHOW USERS LIKE '{user}'").collect()
    if not rows or not (rows[0]["comment"] or "").startswith("Self-service sign-up"):
        raise ValueError(f"{user} is not a self-service sandbox user; offboard it by hand.")
    email = rows[0]["email"]
    role = f"SBX_{user}"
    session.sql(f'ALTER USER "{user}" SET DISABLED = TRUE').collect()
    # Any domain left behind passes to PROVISIONER when the role is dropped.
    domains, failed = [], {}
    if session.sql(f"SHOW ROLES LIKE '{role}'").collect():
        for name in owned_domains(session, role):
            try:
                delete_domain(session, name)
                domains.append(name)
            except Exception as e:
                failed[name] = str(e)[:300]
    session.sql(f'DROP DATABASE IF EXISTS "{role}"').collect()
    session.sql(f'DROP ROLE IF EXISTS "{role}"').collect()
    detail = (reason or "") + (f"; ontology domains deleted: {', '.join(domains)}" if domains else "")
    if failed:
        detail += f"; ontology domains NOT deleted (now owned by PROVISIONER): {json.dumps(failed)}"
    session.sql("""INSERT INTO PLATFORM.ADMIN.PROVISION_LOG (USER_NAME, STEP, STATUS, DETAIL)
                   SELECT ?, 'OFFBOARD', ?, ?""", params=[user, "PARTIAL" if failed else "OK", detail[:2000]]).collect()
    session.sql("""UPDATE PLATFORM.ADMIN.ACCESS_REQUEST SET STATUS = 'OFFBOARDED', OFFBOARDED_AT = CURRENT_TIMESTAMP(),
                   UPDATED_AT = CURRENT_TIMESTAMP() WHERE USER_NAME = ? AND STATUS = 'ACTIVE'""", params=[user]).collect()
    return {"user": user, "email": email, "disabled": True,
            "dropped": [f"{role} (database)", f"{role} (role)"] + [f"{d} (ontology domain)" for d in domains],
            "not_dropped": failed,
            "undo": f"UNDROP DATABASE {role}; then re-run PLATFORM.ADMIN.ONBOARD_USER (ontology domains can't be restored)"}
$$;

-- ---- Lifecycle and digest -------------------------------------------------------
-- Caller's rights, so the OFFBOARD_USER calls inside it can delete domains
-- (a procedure nested in an owner's-rights one runs with its restrictions).
DEFINE PROCEDURE PLATFORM.ADMIN.RUN_LIFECYCLE()
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'Daily: remind sandbox users idle 30 days, offboard at 45, expire unverified requests, and email the owner a digest.'
EXECUTE AS CALLER
AS
$$
from datetime import datetime, timezone

OWNER_EMAIL = "{{ owner_email }}"


def setting(session, name, default):
    rows = session.sql("SELECT VALUE FROM PLATFORM.ADMIN.SIGNUP_SETTING WHERE SETTING = ?", params=[name]).collect()
    return int(rows[0][0]) if rows and rows[0][0] else default


def email(session, to, subject, body):
    try:
        session.sql("CALL SYSTEM$SEND_EMAIL('PLATFORM_EMAIL_INT', ?, ?, ?)", params=[to, subject, body]).collect()
        return True
    except Exception:
        return False


def run(session):
    remind_days = setting(session, "IDLE_REMINDER_DAYS", 30)
    offboard_days = setting(session, "IDLE_OFFBOARD_DAYS", 45)
    expiry_days = setting(session, "VERIFICATION_EXPIRY_DAYS", 7)
    now = datetime.now(timezone.utc)
    report = {"reminded": [], "offboarded": [], "expired": []}

    for u in session.sql("SHOW USERS").collect():
        d = u.as_dict()
        if not (d.get("comment") or "").startswith("Self-service sign-up") or str(d.get("disabled")).lower() == "true":
            continue
        last = d.get("last_success_login") or d.get("created_on")
        idle = (now - last.astimezone(timezone.utc)).days if last else 0
        name = d["name"]
        if idle >= offboard_days:
            session.sql("CALL PLATFORM.ADMIN.OFFBOARD_USER(?, ?)", params=[name, f"idle {idle} days"]).collect()
            report["offboarded"].append(name)
        elif idle >= remind_days:
            seen = session.sql("SELECT LAST_REMINDED_AT FROM PLATFORM.ADMIN.USER_LIFECYCLE WHERE USER_NAME = ?",
                               params=[name]).collect()
            if seen and seen[0][0] and (now - seen[0][0].astimezone(timezone.utc)).days < 7:
                continue
            body = (f"Your Baby Mart demo sandbox (user {name}, database SBX_{name}) hasn't been used for {idle} days.\n\n"
                    f"Sign in within {offboard_days - idle} days to keep it; after {offboard_days} days without a sign-in "
                    "the user is disabled, the sandbox database is dropped, and any ontology domains you created "
                    "are deleted for good (they can't be restored).\n\nBaby Mart demo platform")
            sent = email(session, d.get("email"), "Your Baby Mart demo sandbox will be removed soon", body)
            session.sql("""MERGE INTO PLATFORM.ADMIN.USER_LIFECYCLE t USING (SELECT ? AS U) s ON t.USER_NAME = s.U
                           WHEN MATCHED THEN UPDATE SET LAST_REMINDED_AT = CURRENT_TIMESTAMP()
                           WHEN NOT MATCHED THEN INSERT (USER_NAME, LAST_REMINDED_AT) VALUES (s.U, CURRENT_TIMESTAMP())""",
                        params=[name]).collect()
            session.sql("INSERT INTO PLATFORM.ADMIN.PROVISION_LOG (USER_NAME, STEP, STATUS, DETAIL) SELECT ?, 'IDLE_REMINDER', ?, ?",
                        params=[name, "OK" if sent else "EMAIL_FAILED", f"idle {idle} days"]).collect()
            report["reminded"].append(name)

    stale = session.sql(f"""SELECT REQUEST_ID, USER_NAME FROM PLATFORM.ADMIN.ACCESS_REQUEST
                            WHERE STATUS = 'VERIFICATION_SENT'
                              AND VERIFICATION_SENT_AT < DATEADD('day', -{expiry_days}, CURRENT_TIMESTAMP())""").collect()
    for r in stale:
        if r["USER_NAME"]:
            session.sql(f'DROP USER IF EXISTS "{r["USER_NAME"]}"').collect()
        session.sql("UPDATE PLATFORM.ADMIN.ACCESS_REQUEST SET STATUS = 'EXPIRED', UPDATED_AT = CURRENT_TIMESTAMP() WHERE REQUEST_ID = ?",
                    params=[r["REQUEST_ID"]]).collect()
        report["expired"].append(r["USER_NAME"])

    # COUNT_IF over no rows is NULL, so the digest reads 0 rather than None.
    counts = session.sql("""SELECT
          COALESCE(COUNT_IF(REQUESTED_AT > DATEADD('day', -1, CURRENT_TIMESTAMP())), 0) AS NEW_24H,
          COALESCE(COUNT_IF(ACTIVATED_AT > DATEADD('day', -1, CURRENT_TIMESTAMP())), 0) AS ACTIVATED_24H,
          COALESCE(COUNT_IF(STATUS = 'VERIFICATION_SENT'), 0) AS WAITING,
          COALESCE(COUNT_IF(STATUS = 'ACTIVE'), 0) AS ACTIVE_USERS,
          COALESCE(COUNT_IF(LAST_ERROR IS NOT NULL AND STATUS IN ('PENDING', 'VERIFICATION_SENT')), 0) AS ERRORS
        FROM PLATFORM.ADMIN.ACCESS_REQUEST""").collect()[0].as_dict()
    runs = session.sql("""SELECT LISTAGG(TO_VARCHAR(BUSINESS_DATE) || ' ' || STATUS, ', ') WITHIN GROUP (ORDER BY STARTED_AT DESC)
                          FROM (SELECT * FROM PLATFORM.OPS.PIPELINE_RUN ORDER BY STARTED_AT DESC LIMIT 3)""").collect()[0][0]
    body = (f"Baby Mart demo platform, daily digest\n\n"
            f"Sign-ups: {counts['NEW_24H']} new and {counts['ACTIVATED_24H']} activated in the last 24 hours; "
            f"{counts['WAITING']} waiting for email verification; {counts['ACTIVE_USERS']} active sandbox users; "
            f"{counts['ERRORS']} requests with errors.\n"
            f"Reminded: {', '.join(report['reminded']) or 'none'}. Offboarded: {', '.join(report['offboarded']) or 'none'}. "
            f"Expired: {', '.join(x or '?' for x in report['expired']) or 'none'}.\n"
            f"Last pipeline runs: {runs or 'none yet'}.\n")
    report["digest_emailed"] = email(session, OWNER_EMAIL, "[RETAIL_APJ_AWS] Daily platform digest", body)
    return report
$$;

-- ---- Tasks (serverless: they run for seconds, a few times an hour) --------------
DEFINE TASK PLATFORM.ADMIN.PROVISION
    USER_TASK_MANAGED_INITIAL_WAREHOUSE_SIZE = 'XSMALL'
    SCHEDULE = '10 MINUTE'
    COMMENT = 'Moves access requests forward every 10 minutes.'
    STARTED
AS
    CALL PLATFORM.ADMIN.PROVISION_PENDING();

DEFINE TASK PLATFORM.ADMIN.LIFECYCLE
    USER_TASK_MANAGED_INITIAL_WAREHOUSE_SIZE = 'XSMALL'
    SCHEDULE = 'USING CRON 0 6 * * * {{ timezone }}'
    COMMENT = 'Daily: idle reminders, offboarding, expired requests, owner digest.'
    STARTED
AS
    CALL PLATFORM.ADMIN.RUN_LIFECYCLE();

-- ---- What the sign-up app may call ---------------------------------------------
-- The app itself is the SIGNUP_APP project (PLATFORM.SIGNUP), owned by
-- SIGNUP_APP_ROLE. That role can only submit a request.
GRANT USAGE ON SCHEMA PLATFORM.ADMIN TO ROLE SIGNUP_APP_ROLE;
GRANT USAGE ON PROCEDURE PLATFORM.ADMIN.REQUEST_ACCESS(VARCHAR, VARCHAR, VARCHAR) TO ROLE SIGNUP_APP_ROLE;

-- The sign-up API behind the GitHub Pages form (apps/signup-api; role and
-- user in bootstrap/10_signup_api.sql) can do the same and nothing else.
GRANT USAGE ON SCHEMA PLATFORM.ADMIN TO ROLE SIGNUP_API_ROLE;
GRANT USAGE ON PROCEDURE PLATFORM.ADMIN.REQUEST_ACCESS(VARCHAR, VARCHAR, VARCHAR) TO ROLE SIGNUP_API_ROLE;
