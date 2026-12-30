// Sign-up page for the Baby Mart demo platform (SFSEAPAC-RETAIL_APJ_AWS).
//
// Static, on GitHub Pages. It checks the details with the same rules as
// PLATFORM.ADMIN.REQUEST_ACCESS, then posts them to the sign-up API
// (demo-platform/apps/signup-api, a Vercel function that calls REQUEST_ACCESS);
// the provisioning task does the rest. Without API_URL, or if the API can't be
// reached, it prepares an email to the platform owner instead, who onboards
// the person with PLATFORM.ADMIN.ONBOARD_USER.
//
// Changing API_URL? Change connect-src in index.html's Content-Security-Policy too.
const API_URL = "";
const OWNER = "jarry.chen@snowflake.com";
const TEAMS = ["Account Executive", "Solution Engineer", "Partner team", "Specialist", "Other"];
const EMAIL_RE = /^[a-z0-9._%+-]+@snowflake\.com$/;
const NAME_RE = /^[A-Za-z][A-Za-z .'-]{0,99}$/;

const form = document.getElementById("signup");
const submit = form.querySelector("button[type=submit]");
const done = document.getElementById("done");
const sent = document.getElementById("sent");
const error = document.getElementById("error");

if (API_URL) {
  submit.textContent = "Request access";
  document.getElementById("step1").textContent = "Request access with your @snowflake.com address.";
  document.getElementById("step2").textContent = "Within about 10 minutes, Snowflake emails you a link to verify the address.";
}

function problem({ email, name, team, agreed }) {
  if (!EMAIL_RE.test(email) || email.length > 120) return "Use your @snowflake.com email address.";
  if (!NAME_RE.test(name)) return "Enter your name using letters, spaces, hyphens or apostrophes.";
  if (!TEAMS.includes(team)) return "Choose your team.";
  if (!agreed) return "Tick the box to confirm demo-only use.";
  return "";
}

// Resolves to the API's {ok, message}, or null when the API can't be used.
async function requestAccess({ email, name, team }) {
  try {
    const res = await fetch(API_URL, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, name, team }),
      cache: "no-store",
      credentials: "omit",
      signal: AbortSignal.timeout(30_000),
    });
    const result = await res.json();
    if (typeof result?.message !== "string" || res.status >= 500) return null;
    return { ok: result.ok === true, message: result.message };
  } catch {
    return null;
  }
}

function showEmail(request) {
  const subject = `Baby Mart demo platform: access for ${request.name}`;
  const body = [
    "Hi Jarry,",
    "",
    "Please give me a sandbox on the Baby Mart demo platform (SFSEAPAC-RETAIL_APJ_AWS).",
    "",
    `Email: ${request.email}`,
    `Name: ${request.name}`,
    `Team: ${request.team}`,
    "",
    "I'll use this account for Snowflake demos only.",
  ].join("\r\n");

  document.getElementById("mailto").href =
    `mailto:${OWNER}?subject=${encodeURIComponent(subject)}&body=${encodeURIComponent(body)}`;
  document.getElementById("from").textContent = request.email;
  document.getElementById("summary").textContent = `Subject: ${subject}\n\n${body.replace(/\r\n/g, "\n")}`;
  document.getElementById("fallback").hidden = !API_URL;
  form.hidden = true;
  done.hidden = false;
  document.getElementById("mailto").focus();
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  const data = new FormData(form);
  const request = {
    email: String(data.get("email") || "").trim().toLowerCase(),
    name: String(data.get("name") || "").trim().replace(/\s+/g, " "),
    team: String(data.get("team") || ""),
    agreed: data.get("agreed") === "on",
  };
  error.textContent = problem(request);
  if (error.textContent) return;
  if (!API_URL) return showEmail(request);

  submit.disabled = true;
  submit.textContent = "Requesting access...";
  const result = await requestAccess(request);
  submit.disabled = false;
  submit.textContent = "Request access";
  if (!result) return showEmail(request);
  if (!result.ok) {
    error.textContent = result.message;
    return;
  }
  document.getElementById("message").textContent = result.message;
  form.hidden = true;
  sent.hidden = false;
  document.getElementById("sent-title").focus();
});

document.getElementById("copy").addEventListener("click", async (event) => {
  try {
    await navigator.clipboard.writeText(document.getElementById("summary").textContent);
    event.target.textContent = "Copied";
  } catch {
    event.target.textContent = "Select the text above and copy it";
  }
});

document.getElementById("edit").addEventListener("click", () => {
  done.hidden = true;
  form.hidden = false;
  document.getElementById("copy").textContent = "Copy the text";
  document.getElementById("email").focus();
});
