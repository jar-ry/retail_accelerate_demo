# Design notes

The app is a working tool for showing what context does to an agent's answer, so it is built for comparing, not for show.

- **Palette.** Slate neutrals for the frame, one indigo (`#4f46e5`) for this persona's navigation, and one colour per layer of context (slate, blue, violet) used the same way on every screen. Green and red only for the reference check (matches, differs), amber for sample mode and anything that needs a second look.
- **Type.** Inter for text; a monospace face for SQL, formulas and object names.
- **Layout.** A fixed sidebar (a drawer below 768 px). The compare page puts the three layers side by side on a wide screen and stacks them on a narrow one, each column in the same order: the check, the answer, how the agent read the question, the context it pulled in, the SQL it ran.
- **The explorer.** One tab per layer, showing what that layer hands the agent exactly as the agent's tool returns it, so a wrong answer can be traced to what was, or wasn't, there.
- **Motion.** Only what explains state: a spinner while an agent runs, and its tools appearing as it calls them. No decorative animation.
- **Writing.** Plain words, short sentences, and the period next to every number ("FY2026, to 7 May").
