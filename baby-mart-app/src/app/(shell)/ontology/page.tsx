import { redirect } from "next/navigation";

// The compare page moved to its own persona, Category Manager Agent (Agent
// Context). Old links and bookmarks land there.
export default function OntologyMoved() {
  redirect("/agent-context");
}
