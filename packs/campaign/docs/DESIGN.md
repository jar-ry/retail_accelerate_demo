# Design notes

The app is a working tool for a campaign manager, so it is built for reading numbers quickly, not for show.

- **Palette.** Slate neutrals for the frame, one amber (`#d97706`) for this persona's navigation and primary actions. Warnings (a guardrail, an unverified figure, sample mode) are pale amber banners with an icon, so they read as notes, not buttons. Red and green only for direction (down, up).
- **Type.** Inter for text; a monospace face for KPI values so digits line up and changes are easy to compare.
- **Layout.** A fixed sidebar (a drawer below 768 px), one column of cards per page. KPI tiles first, then the comparison, then the detail. Wide tables scroll inside their own box on a phone, never the page.
- **AI answers.** Shown as a card first (headline, causal chain, what was tested, what to do), with the narrative below. Every answer carries its checks: figures verified or not, the confidence, and in sample mode a "Sample AI response" label. Progress is shown as the steps the agent actually took.
- **Motion.** Only what explains state: a spinner while a step runs, and the agent's steps appearing as they happen. No decorative animation.
- **Writing.** Plain words, short sentences, and the source and period next to every number ("POS, 28 days to 7 May 2026 vs the same days of 2025").
