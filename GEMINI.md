# Instructions for Antigravity / Gemini Agents

Before inspecting or changing this workspace, read **`AGENTS.md`** and **`UPDATE_GUIDE.md`** in full and follow them. They are the source of truth for project facts, invariants, validation, and release procedure.

- Preserve the current Flutter/Riverpod architecture and existing MoneySplitter behavior; do not guess at missing requirements.
- Keep changes scoped to the requested task. Do not change application ID, release signing identity, Firebase secrets, or unrelated project files.
- Maintain backward-compatible Firestore model parsing and integer-paise settlement calculations.
- Run the documented checks for code changes. Report exactly what was run and what passed; distinguish known baselines from newly verified results.
- Never claim Firestore rules were deployed or a release artifact was built unless you verified the deployment or artifact.
- Before publishing, follow `UPDATE_GUIDE.md`; an APK built with the current debug signing setup is not production-release-ready.

If work changes a project fact or release procedure, update the relevant source-of-truth document as part of the task.
