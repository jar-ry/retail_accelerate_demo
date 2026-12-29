// Sign-up page for the Baby Mart demo platform (SFSEAPAC-RETAIL_APJ_AWS).
//
// Static, on GitHub Pages: nothing leaves this page. It checks the details with
// the same rules as PLATFORM.ADMIN.REQUEST_ACCESS, then prepares an email to the
// platform owner that the visitor sends from their own mailbox; the owner
// onboards them with PLATFORM.ADMIN.ONBOARD_USER.
const OWNER = "jarry.chen@snowflake.com";
const TEAMS = ["Account Executive", "Solution Engineer", "Partner team", "Specialist", "Other"];
const EMAIL_RE = /^[a-z0-9._%+-]+@snowflake\.com$/;
const NAME_RE = /^[A-Za-z][A-Za-z .'-]{0,99}$/;

const form = document.getElementById("signup");
const done = document.getElementById("done");
const error = document.getElementById("error");

function problem({ email, name, team, agreed }) {
  if (!EMAIL_RE.test(email) || email.length > 120) return "Use your @snowflake.com email address.";
  if (!NAME_RE.test(name)) return "Enter your name using letters, spaces, hyphens or apostrophes.";
  if (!TEAMS.includes(team)) return "Choose your team.";
  if (!agreed) return "Tick the box to confirm demo-only use.";
  return "";
}

form.addEventListener("submit", (event) => {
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
  form.hidden = true;
  done.hidden = false;
  document.getElementById("mailto").focus();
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
